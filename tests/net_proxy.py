#!/usr/bin/env python3
"""UDP impairment proxy for the online tests: one-way delay, jitter (packets can overtake each other), random or
bursty loss and an optional blackout, in both directions.

Godot's ENet client talks to LISTEN; every client gets its own upstream socket to the real server, so the server
sees one peer per client exactly as without the proxy. Used by tests/run_netcond_test.sh (emulation on localhost,
not a measurement of a real mobile network).

  net_proxy.py --listen 2457 --server 127.0.0.1:2456 --delay-ms 40 --jitter-ms 15 --loss 0.01
               [--burst] [--blackout-start 8 --blackout-ms 2000] [--seed 1] [--stats stats.json]
"""
from __future__ import annotations

import argparse
import asyncio
import json
import random
import signal
import socket
import time


class Impairment:
    def __init__(self, args: argparse.Namespace) -> None:
        self.delay = args.delay_ms / 1000.0
        self.jitter = args.jitter_ms / 1000.0
        self.loss = args.loss
        self.burst = args.burst
        self.blackout_start = args.blackout_start
        self.blackout_len = args.blackout_ms / 1000.0
        self.rng = random.Random(args.seed)
        self.first_packet_at: float | None = None
        self._bad = {"up": False, "down": False}
        self.stats = {d: {"seen": 0, "forwarded": 0, "dropped": 0, "blackout_dropped": 0, "delay_sum": 0.0, "reordered": 0}
                      for d in ("up", "down")}
        self._last_due = {"up": 0.0, "down": 0.0}

    def _in_blackout(self, now: float) -> bool:
        if self.blackout_start < 0 or self.first_packet_at is None:
            return False
        elapsed = now - self.first_packet_at
        return self.blackout_start <= elapsed < self.blackout_start + self.blackout_len

    def _lost(self, direction: str) -> bool:
        if self.loss <= 0.0:
            return False
        if not self.burst:
            return self.rng.random() < self.loss
        # Gilbert model: a loss starts a burst that ends with probability 0.5 per packet. The entry probability
        # is chosen so that the long-run loss rate is about `loss`.
        if self._bad[direction]:
            if self.rng.random() < 0.5:
                self._bad[direction] = False
            return True
        if self.rng.random() < self.loss * 0.5 / max(1e-9, 1.0 - self.loss):
            self._bad[direction] = True
            return True
        return False

    def plan(self, direction: str) -> float | None:
        """Seconds to hold this packet, or None when it is dropped."""
        now = time.monotonic()
        if self.first_packet_at is None:
            self.first_packet_at = now
        stats = self.stats[direction]
        stats["seen"] += 1
        if self._in_blackout(now):
            stats["blackout_dropped"] += 1
            return None
        if self._lost(direction):
            stats["dropped"] += 1
            return None
        hold = max(0.0, self.delay + self.rng.uniform(-self.jitter, self.jitter))
        due = now + hold
        if due < self._last_due[direction]:
            stats["reordered"] += 1
        self._last_due[direction] = max(self._last_due[direction], due)
        stats["forwarded"] += 1
        stats["delay_sum"] += hold
        return hold

    def summary(self) -> dict:
        out = {}
        for direction, stats in self.stats.items():
            forwarded = max(1, stats["forwarded"])
            out[direction] = {
                "seen": stats["seen"], "forwarded": stats["forwarded"], "dropped": stats["dropped"],
                "blackout_dropped": stats["blackout_dropped"], "reordered": stats["reordered"],
                "mean_delay_ms": round(stats["delay_sum"] / forwarded * 1000.0, 1),
                "loss_percent": round(100.0 * (stats["dropped"] + stats["blackout_dropped"]) / max(1, stats["seen"]), 2),
            }
        return out


async def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--listen", type=int, required=True, help="UDP port the clients connect to (127.0.0.1)")
    parser.add_argument("--server", default="127.0.0.1:2456", help="host:port of the real server")
    parser.add_argument("--delay-ms", type=float, default=0.0, help="one-way delay (RTT is twice this)")
    parser.add_argument("--jitter-ms", type=float, default=0.0, help="uniform +/- jitter around the delay")
    parser.add_argument("--loss", type=float, default=0.0, help="loss probability per packet and direction")
    parser.add_argument("--burst", action="store_true", help="losses come in bursts instead of independently")
    parser.add_argument("--blackout-start", type=float, default=-1.0, help="seconds after the first packet")
    parser.add_argument("--blackout-ms", type=float, default=0.0, help="all packets are dropped for this long")
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--stats", default="", help="write the summary as JSON here on exit")
    args = parser.parse_args()

    host, _, port = args.server.rpartition(":")
    server_addr = (host or "127.0.0.1", int(port))
    impairment = Impairment(args)
    loop = asyncio.get_running_loop()

    front = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    front.bind(("127.0.0.1", args.listen))
    front.setblocking(False)
    upstreams: dict[tuple[str, int], socket.socket] = {}

    def to_server(upstream: socket.socket, data: bytes) -> None:
        try:
            upstream.send(data)
        except OSError:
            pass

    def to_client(client: tuple[str, int], data: bytes) -> None:
        try:
            front.sendto(data, client)
        except OSError:
            pass

    def on_upstream_readable(upstream: socket.socket, client: tuple[str, int]) -> None:
        for _ in range(64):
            try:
                data = upstream.recv(65535)
            except (BlockingIOError, ConnectionRefusedError):
                return
            hold = impairment.plan("down")
            if hold is not None:
                loop.call_later(hold, to_client, client, data)

    def on_front_readable() -> None:
        for _ in range(64):
            try:
                data, client = front.recvfrom(65535)
            except (BlockingIOError, ConnectionResetError):
                return
            upstream = upstreams.get(client)
            if upstream is None:
                upstream = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
                upstream.connect(server_addr)
                upstream.setblocking(False)
                upstreams[client] = upstream
                loop.add_reader(upstream.fileno(), on_upstream_readable, upstream, client)
            hold = impairment.plan("up")
            if hold is not None:
                loop.call_later(hold, to_server, upstream, data)

    loop.add_reader(front.fileno(), on_front_readable)
    stop = asyncio.Event()
    for sig in (signal.SIGINT, signal.SIGTERM):
        loop.add_signal_handler(sig, stop.set)
    print(f"NET_PROXY listening on 127.0.0.1:{args.listen} -> {args.server} delay={args.delay_ms}ms jitter={args.jitter_ms}ms "
          f"loss={args.loss * 100:.1f}% burst={args.burst} blackout={args.blackout_start}s+{args.blackout_ms}ms", flush=True)
    await stop.wait()
    summary = impairment.summary()
    print("NET_PROXY_STATS " + json.dumps(summary), flush=True)
    if args.stats:
        with open(args.stats, "w", encoding="utf-8") as handle:
            json.dump(summary, handle)
    loop.remove_reader(front.fileno())
    for upstream in upstreams.values():
        upstream.close()
    front.close()


if __name__ == "__main__":
    asyncio.run(main())
