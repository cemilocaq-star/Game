FROM barichello/godot-ci:4.4.1

WORKDIR /game
RUN apt-get update \
    && apt-get install -y --no-install-recommends python3 \
    && rm -rf /var/lib/apt/lists/*
COPY . .
# Build the class-name cache and imported resources once, at image build time. Without this the headless
# server cannot resolve class_name types (ArcadePlayer, GraphicsManager, ...) and main.gd fails to parse.
# `--import` waits until the import is finished (a plain `--editor --quit` sometimes quit before it started,
# which left the GLB models unimported and main.gd uncompilable). The build retries and fails if any model
# is still missing from the import cache afterwards.
RUN for attempt in 1 2 3; do \
        godot --headless --import --path /game > /tmp/godot-import.log 2>&1 || true; \
        missing=0; \
        for model in $(find /game -path /game/.godot -prune -o -name '*.glb' -print); do \
            ls /game/.godot/imported/$(basename "$model")-* > /dev/null 2>&1 || missing=1; \
        done; \
        if [ "$missing" = 0 ] && [ -f /game/.godot/global_script_class_cache.cfg ]; then break; fi; \
        echo "Import attempt $attempt left models unimported; retrying"; \
    done \
    && tail -40 /tmp/godot-import.log \
    && [ "$missing" = 0 ] \
    && ! grep -E "SCRIPT ERROR: (Parse Error|Compile Error)|Failed to load script" /tmp/godot-import.log
ENV OXENWAR_PORT=8081
# 8081 is not listed: the Godot WebSocket listener is private (loopback) behind the proxy.
EXPOSE 2456/udp
EXPOSE 10000/tcp

# Render sends HTTP health checks to PORT; the proxy exposes /health and
# tunnels WebSocket multiplayer upgrades to the private Godot listener.
CMD ["python3", "/game/server/render_entrypoint.py"]
