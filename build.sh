#!/usr/bin/env bash
# Compiles src/main.ab into tofux, with a shebang that needs no termux-exec.
set -euo pipefail
cd "$(dirname "$0")"
amber build src/main.ab tofux
sed -i '1s|.*|#!/data/data/com.termux/files/usr/bin/bash|' tofux
chmod +x tofux
