# AGENTS.md — ypricemagic-server

Multi-chain ERC-20 token price API backed by [ypricemagic](https://github.com/BobTheBuidler/ypricemagic). One container per chain, routed through Traefik.

## Environment Setup

```bash
cp env.example .env
# Edit .env with ETHERSCAN_TOKEN
uv sync --extra dev
```

## Running

```bash
docker compose up --build
```

API available at `http://localhost:8000`. Interactive UI at `/`.

## Development Commands

```bash
# Run configured tests and coverage
uv run pytest

# Lint
uv run ruff check .

# Format
uv run ruff format .

# Type check
uv run mypy

# Check unused dependencies
uv run deptry .

# Install pre-commit hooks
uv run pre-commit install
```

> **Note on pkg_resources**: The venv requires `setuptools<82` for brownie compatibility. The dev dependencies include this. If you see `ModuleNotFoundError: No module named 'pkg_resources'`, run `uv sync --extra dev`.

## Project Layout

```
src/
  server.py      # FastAPI app, lifespan, price/health/batch/bucket endpoints
  cache.py       # diskcache-backed price cache (keyed by token:block)
  params.py      # Input validation (token address, block number, timestamps)
  logger.py      # structlog configuration with secret redaction
  tests/         # pytest tests (test_server, test_params, test_cache, test_logger, test_static)
frontend/        # Svelte 5 + Vite browser UI (separate Docker image)
scripts/         # validate_prices.py, export_openapi.py, update_tokenlist.py, test_rpc_fallback.py
traefik-proxy/   # Shared Traefik reverse proxy config
.github/
  workflows/     # CI (tests+lint), deployment, PR review
```

## API Endpoints

All endpoints are chain-scoped via path prefix (`/{chain}/...`), routed by Traefik.

- `GET /{chain}/price?token=<address>&block=<block>` — single token USD price (optional: `to`, `amount`, `timestamp`, `ignore_pools`)
- `GET /{chain}/prices?tokens=<addr1>,<addr2>&block=<block>` — batch USD pricing
- `GET /{chain}/check_bucket?token=<address>` — token pricing bucket classification
- `GET /health` — aggregate health (proxied to ethereum backend)
- `GET /{chain}/health` — per-chain health
- `GET /` — browser UI (served by frontend container)

## Supported Chains

`ethereum` (1) is active in production. `base` (8453) implementation support remains,
but its production service is temporarily disabled to avoid paid RPC usage. Keep
the Base cache volumes for later reactivation.

## Development architecture

```
client → traefik-proxy:8000 → frontend:8080
                             → ypm-ethereum:8001 → rpc-ethereum:8544
                             → ypm-base:8001 (paused)
```

Each chain container: brownie network connect → dank_mids patch → uvicorn FastAPI server.

Production runs one Ethereum API replica and one frontend replica in steady state.
Kubernetes keeps the old pod ready during a rolling update until the replacement
passes readiness. Each API pod uses a private disk-backed `emptyDir` for its caches.
A container restart in the same pod retains them. A replacement pod rebuilds them.
The frontend uses private Tailscale ingress. The API's `RPC_URL` points to the shared
query Service. The private infrastructure controller owns Helm releases and the
retained Compose files, local volumes, and backups for recovery. Follow its recovery
procedure before starting a legacy writer.

## Git Workflow

- **Never commit directly to main.** Always create a feature branch, push it, and open a PR.
- Branch naming: `<type>/<short-description>` (e.g. `fix/release-please-config`, `feat/new-endpoint`, `chore/update-deps`).

## Code Conventions

- Python 3.12, managed by [uv](https://github.com/astral-sh/uv)
- **Linting**: `ruff check` with pyflakes, bugbear, pep8-naming, complexity ≤10
- **Types**: mypy strict — all public functions must have type annotations
- **Error handling**: never silently swallow exceptions that affect correctness; cache failures are non-fatal (log warning, continue)

## Environment Variables

| Variable | Required | Description |
|----------|----------|-------------|
| `ETHERSCAN_TOKEN` | yes | Etherscan API key (used for all explorer APIs) |
| `PORT` | no | External port for Traefik proxy (default: 8000) |
| `CACHE_DIR` | no | Path for diskcache storage (default: /data/cache) |
| `CHAIN_NAME` | container | Set per-container by deployment configuration |
| `CHAIN_ID` | container | Set per-container by deployment configuration |
| `RPC_URL` | yes | Ethereum RPC endpoint used to register the Brownie network |

Set `RPC_URL` explicitly. Local Compose uses `http://rpc-ethereum:8544` with
backend policy in `rpc/ethereum.toml`. Production Kubernetes supplies the shared
query Service URL.

## Source-build dependencies

- **Pre-release transitive build deps**: `prerelease = "allow"`, `UV_PRERELEASE=allow`, and `--prerelease=allow` do NOT propagate into PEP 517 build isolation environments. If a git/source dependency has pre-release transitive build deps (e.g., ypricemagic's build-system.requires pulls eth-brownie which needs cchecksum==0.3.7.dev0), you must use `build-constraint-dependencies` in `[tool.uv]` to pin them. `extra-build-dependencies` alone is NOT sufficient.
- **Git deps need git in Docker**: If any dependency uses a git source (e.g., `ypricemagic @ git+https://...`), the Dockerfile must install `git` via apt-get.
- When changing a wheel dependency to a Git/source dependency, validate its isolated build requirements as well as its runtime dependencies.

## CI/CD

- **CI** (`ci.yml`): runs on all PRs — ruff lint, ruff format check, mypy, pytest with coverage
- **Python CI cache** (`warm-python-ci-cache.yml`): seeds locked source builds on main after
  dependency or cache setup changes. Run it on main if the seed expires. PR validation
  restores compatible entries and still checks the exact locked dependencies.
- **Deployment** (`cd.yml`): builds and publishes images and queues production deployment on a merge to `main`. Deployments and Sentry use the build commit; no versioned GitHub release is required.
- **PR review** (`pr-review.yml`): Trivy security scan + CodeQL analysis on every PR
- **ypricemagic upstream updates** (`update-ypricemagic.yml`): daily, check the SKI fork
  `master` commit, resolve the exact Git pin with uv, and open a CI-validated dependency PR
  using the existing SKI GitHub App. It never merges or deploys. A failed resolve needs
  dependency reconciliation before a PR can be opened. Run manually with publication unchecked
  for a read-only dry run.
