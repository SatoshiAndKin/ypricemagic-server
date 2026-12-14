#!/usr/bin/env bash
set -euo pipefail

# The runner's system Python omits the headers for native wheels.
export UV_MANAGED_PYTHON=1
# ypricemagic's isolated build waits for the native Brownie wheel.
export UV_LOCK_TIMEOUT=1200
export PATH="$PWD/scripts/shallow-git:$PATH"

uv sync --locked --extra dev --no-install-project --no-install-package ypricemagic
uv sync --locked --extra dev
