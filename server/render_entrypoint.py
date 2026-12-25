#!/usr/bin/env python3
"""Render HTTP health endpoint and transparent WebSocket tunnel for OxenWar."""
from __future__ import annotations

import asyncio
import json
import os
import signal
import subprocess
import sys
import time

PUBLIC_PORT = int(os.environ.get("PORT", "10000"))
BACKEND_HOST = "127.0.0.1"
BACKEND_PORT = int(os.environ.get("OXENWAR_PORT", "8081"))
GAME_PATH = os.environ.get("OXENWAR_GAME_PATH", "/game")
STATUS_FILE = os.environ.get("OXENWAR_STATUS_FILE", "/tmp/oxenwar_status.json")
STATUS_MAX_AGE_SECONDS = 30.0
# A redeploy sends SIGTERM and Render kills the container 30 s later. The game server gets this many seconds to
# warn its players (it quits earlier when nobody is connected), then it is stopped.
DRAIN_FILE = os.environ.get("OXENWAR_DRAIN_FILE", "/tmp/oxenwar_drain")
DRAIN_SECONDS = 10.0
DRAIN_EXTRA_SECONDS = 3.0
GAME_COMMAND = [
    "godot",
    "--headless",
    "--path",
    GAME_PATH,
    "--",
    "--server",
]


_last_reject_log = 0.0
# False while the game server is still starting: /health then answers 503.
_backend_ready = True


def _is_complete_upgrade(header: bytes) -> tuple[bool, list[str]]:
    """True only for a complete RFC 6455 client handshake; also returns the lower-case header names seen.

    Godot's WebSocket listener logs an error for every upgrade that lacks a required header, so anything
    incomplete is answered here and never forwarded.
    """
    lines = header.decode("latin-1", errors="replace").split("\r\n")
    request = lines[0].split(" ")
    headers: dict[str, str] = {}
    for line in lines[1:]:
        if ":" in line:
            name, value = line.split(":", 1)
            headers[name.strip().lower()] = value.strip().lower()
    ok = (
        len(request) == 3
        and request[0] == "GET"
        and request[2].startswith("HTTP/1.1")
        and headers.get("upgrade") == "websocket"
        and "upgrade" in headers.get("connection", "")
        and bool(headers.get("host"))
        and bool(headers.get("sec-websocket-key"))
        and headers.get("sec-websocket-version") == "13"
    )
    return ok, sorted(headers)


def _log_rejected_upgrade(header_names: list[str]) -> None:
    # Rate limited, and only header NAMES are logged (never values, paths, tickets or cookies).
    global _last_reject_log
    now = time.monotonic()
    if now - _last_reject_log >= 60.0:
        _last_reject_log = now
        print("proxy: rejected incomplete WebSocket upgrade, headers=" + ",".join(header_names), flush=True)


def _status_body() -> bytes:
    """GET /status: what the game server wrote (players, rooms, protocol) or a 'starting' stub.

    The Godot server rewrites the file every 5 s. A file older than STATUS_MAX_AGE_SECONDS means the game
    process is stuck, so the endpoint says "stale" instead of repeating old numbers. No room codes or names.
    """
    try:
        age = time.time() - os.path.getmtime(STATUS_FILE)
        with open(STATUS_FILE, "r", encoding="utf-8") as handle:
            data = json.loads(handle.read())
        if not isinstance(data, dict):
            raise ValueError("status is not an object")
        data["age_seconds"] = round(age, 1)
        if age > STATUS_MAX_AGE_SECONDS:
            data["status"] = "stale"
    except (OSError, ValueError):
        data = {"status": "starting", "service": "oxenwar"}
    return (json.dumps(data, separators=(",", ":")) + "\n").encode("utf-8")


async def _copy_stream(source: asyncio.StreamReader, destination: asyncio.StreamWriter) -> None:
    try:
        while True:
            chunk = await source.read(65536)
            if not chunk:
                break
            destination.write(chunk)
            await destination.drain()
    except (ConnectionError, asyncio.CancelledError):
        pass
    finally:
        try:
            destination.close()
        except Exception:
            pass


async def _handle_client(
    reader: asyncio.StreamReader, writer: asyncio.StreamWriter
) -> None:
    backend_writer: asyncio.StreamWriter | None = None
    try:
        header = await asyncio.wait_for(reader.readuntil(b"\r\n\r\n"), timeout=10)
        request_line = header.split(b"\r\n", 1)[0].decode("latin-1", errors="replace")
        if request_line.startswith("GET /status "):
            body = _status_body()
            writer.write(
                b"HTTP/1.1 200 OK\r\n"
                b"Content-Type: application/json\r\n"
                b"Cache-Control: no-store\r\n"
                b"Access-Control-Allow-Origin: *\r\n"
                + f"Content-Length: {len(body)}\r\n".encode("ascii")
                + b"Connection: close\r\n\r\n"
                + body
            )
            await writer.drain()
            return
        if request_line.startswith("GET /health "):
            status = b"200 OK" if _backend_ready else b"503 Service Unavailable"
            state = b"ok" if _backend_ready else b"starting"
            body = b'{"status":"' + state + b'","service":"oxenwar"}\n'
            writer.write(
                b"HTTP/1.1 " + status + b"\r\n"
                b"Content-Type: application/json\r\n"
                b"Cache-Control: no-store\r\n"
                + f"Content-Length: {len(body)}\r\n".encode("ascii")
                + b"Connection: close\r\n\r\n"
                + body
            )
            await writer.drain()
            return

        # Plain HTTP probes (load balancer checks, bots, browsers) never reach Godot: its WebSocket listener logs
        # an error for every request that is not a proper upgrade. Only real WebSocket upgrades are tunnelled.
        if b"upgrade: websocket" not in header.lower():
            method = request_line.split(" ", 1)[0]
            if method in ("GET", "HEAD"):
                body = b'{"status":"ok","service":"oxenwar"}\n'
                writer.write(
                    b"HTTP/1.1 200 OK\r\n"
                    b"Content-Type: application/json\r\n"
                    b"Cache-Control: no-store\r\n"
                    + f"Content-Length: {len(body)}\r\n".encode("ascii")
                    + b"Connection: close\r\n\r\n"
                    + (b"" if method == "HEAD" else body)
                )
            else:
                writer.write(b"HTTP/1.1 405 Method Not Allowed\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
            await writer.drain()
            return

        complete, header_names = _is_complete_upgrade(header)
        if not complete:
            _log_rejected_upgrade(header_names)
            writer.write(b"HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
            await writer.drain()
            return

        try:
            backend_reader, backend_writer = await asyncio.wait_for(
                asyncio.open_connection(BACKEND_HOST, BACKEND_PORT), timeout=3.0
            )
        except (OSError, asyncio.TimeoutError):
            writer.write(
                b"HTTP/1.1 503 Service Unavailable\r\n"
                b"Content-Length: 0\r\nConnection: close\r\n\r\n"
            )
            await writer.drain()
            return
        backend_writer.write(header)
        await backend_writer.drain()
        await asyncio.gather(
            _copy_stream(reader, backend_writer),
            _copy_stream(backend_reader, writer),
        )
    except (asyncio.IncompleteReadError, asyncio.LimitOverrunError, asyncio.TimeoutError, ConnectionError):
        # Do not log request headers, tickets, cookies or other client data.
        pass
    finally:
        if backend_writer is not None:
            backend_writer.close()
            try:
                await backend_writer.wait_closed()
            except (ConnectionError, asyncio.CancelledError):
                pass
        writer.close()
        try:
            await writer.wait_closed()
        except (ConnectionError, asyncio.CancelledError):
            pass


async def _wait_for_backend(process: subprocess.Popen[bytes]) -> None:
    loop = asyncio.get_running_loop()
    deadline = loop.time() + 30.0
    while loop.time() < deadline:
        if process.poll() is not None:
            raise RuntimeError("Godot dedicated server exited before becoming ready.")
        try:
            reader, writer = await asyncio.wait_for(
                asyncio.open_connection(BACKEND_HOST, BACKEND_PORT), timeout=1.0
            )
            writer.close()
            await writer.wait_closed()
            return
        except (OSError, asyncio.TimeoutError):
            await asyncio.sleep(0.25)
    raise RuntimeError("Godot dedicated server did not open its WebSocket port in time.")


def _backend_environment() -> dict[str, str]:
    """Environment of the Godot process: its listener is private, only this proxy talks to it."""
    env = dict(os.environ)
    env.setdefault("OXENWAR_BIND", BACKEND_HOST)
    env["OXENWAR_DRAIN_FILE"] = DRAIN_FILE
    env["OXENWAR_STATUS_FILE"] = STATUS_FILE
    return env


async def _drain_backend(process: subprocess.Popen[bytes]) -> None:
    """Planned stop: ask the game server to warn its players and quit, and wait for it (bounded)."""
    try:
        with open(DRAIN_FILE, "w", encoding="ascii") as handle:
            handle.write(f"{DRAIN_SECONDS:g}")
    except OSError:
        return
    loop = asyncio.get_running_loop()
    deadline = loop.time() + DRAIN_SECONDS + DRAIN_EXTRA_SECONDS
    while process.poll() is None and loop.time() < deadline:
        await asyncio.sleep(0.25)


def _forget_drain_request() -> None:
    try:
        os.unlink(DRAIN_FILE)
    except FileNotFoundError:
        pass
    except OSError:
        pass


async def _run() -> int:
    global _backend_ready
    _forget_drain_request()  # a restarted container keeps /tmp: an old request would drain the new server at once
    # Open the public port before the game starts, so that the hosting platform's port scan finds this proxy
    # and not the private game port (probes on that port fill the log with WebSocket errors).
    _backend_ready = False
    server = await asyncio.start_server(_handle_client, "0.0.0.0", PUBLIC_PORT)
    process = subprocess.Popen(GAME_COMMAND, env=_backend_environment())
    try:
        await _wait_for_backend(process)
        _backend_ready = True
        stop_event = asyncio.Event()
        loop = asyncio.get_running_loop()
        for sig in (signal.SIGTERM, signal.SIGINT):
            try:
                loop.add_signal_handler(sig, stop_event.set)
            except NotImplementedError:
                pass

        serve_task = asyncio.create_task(server.serve_forever())
        stop_task = asyncio.create_task(stop_event.wait())
        process_task = asyncio.create_task(asyncio.to_thread(process.wait))
        done, pending = await asyncio.wait(
            {serve_task, stop_task, process_task},
            return_when=asyncio.FIRST_COMPLETED,
        )
        if stop_task in done and process.poll() is None:
            await _drain_backend(process)
            _forget_drain_request()  # the request was for this process only
        server.close()
        try:
            # Python 3.12 waits here for open tunnels; they end with the game server, so do not wait for ever.
            await asyncio.wait_for(server.wait_closed(), timeout=2.0)
        except asyncio.TimeoutError:
            pass
        for task in pending:
            task.cancel()
        await asyncio.gather(*pending, return_exceptions=True)
        if process.poll() is None:
            process.terminate()
            try:
                await asyncio.wait_for(asyncio.to_thread(process.wait), timeout=20)
            except asyncio.TimeoutError:
                process.kill()
                await asyncio.to_thread(process.wait)
        return process.returncode or 0
    finally:
        if process.poll() is None:
            process.terminate()
            try:
                await asyncio.wait_for(asyncio.to_thread(process.wait), timeout=10)
            except asyncio.TimeoutError:
                process.kill()
                await asyncio.to_thread(process.wait)


if __name__ == "__main__":
    try:
        raise SystemExit(asyncio.run(_run()))
    except Exception as exc:
        # Keep startup diagnostics concise and avoid dumping environment/secrets.
        print(f"OxenWar Render entrypoint failed: {type(exc).__name__}", file=sys.stderr)
        raise SystemExit(1)
