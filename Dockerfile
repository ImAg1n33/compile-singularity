FROM debian:bookworm-slim

ARG GODOT_VERSION=4.2.2-stable

RUN apt-get update && apt-get install -y --no-install-recommends \
        python3 \
        ca-certificates \
        curl \
        unzip \
        libfontconfig1 \
    && rm -rf /var/lib/apt/lists/*

# Official Godot 4.2.2-stable Linux x86_64 headless-capable binary (max 1 retry)
RUN curl -fSL --retry 1 --retry-delay 3 \
        "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip" \
        -o /tmp/godot.zip \
    && unzip -q /tmp/godot.zip -d /tmp/godot_extract \
    && mv "/tmp/godot_extract/Godot_v${GODOT_VERSION}_linux.x86_64" /usr/local/bin/godot \
    && chmod +x /usr/local/bin/godot \
    && rm -rf /tmp/godot.zip /tmp/godot_extract \
    && /usr/local/bin/godot --version

WORKDIR /workspace

# Copy only clean project directories and files (no .godot/, build/, test_outputs/, .git/)
COPY project.godot default_bus_layout.tres gdd_v1_0.md ./
COPY assets ./assets
COPY autoload ./autoload
COPY resources ./resources
COPY scenes ./scenes
COPY tests ./tests
COPY tools ./tools

ENV GODOT_BIN=/usr/local/bin/godot

# --import-first scans stdout/stderr instead of failing on exit code 1 (known Godot 4.2.2 quirk)
CMD ["python3", "tools/run_tests.py", "--import-first", "--category", "gate", "--out", "/tmp/test_outputs"]
