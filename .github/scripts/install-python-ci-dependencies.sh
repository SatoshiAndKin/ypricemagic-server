#!/usr/bin/env bash
set -euo pipefail

# The runner's system Python omits the headers for native wheels.
export UV_MANAGED_PYTHON=1
# Native packages can share build dependencies in the uv cache.
export UV_LOCK_TIMEOUT=1200
export PATH="$PWD/scripts/shallow-git:$PATH"

# Match the image build order so Brownie can reuse the eth-event wheel.
uv sync --locked --extra dev --no-install-project --no-install-package ypricemagic --no-install-package eth-brownie
uv sync --locked --extra dev --no-install-project --no-install-package ypricemagic
uv sync --locked --extra dev
