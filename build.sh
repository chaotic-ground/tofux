#!/usr/bin/env bash
# Compiles tofux.ab into the tofux script, with a shebang that works on
# Termux without termux-exec.
set -euo pipefail
cd "$(dirname "$0")"
amber build tofux.ab tofux
sed -i '1s|.*|#!/data/data/com.termux/files/usr/bin/bash|' tofux
chmod +x tofux
