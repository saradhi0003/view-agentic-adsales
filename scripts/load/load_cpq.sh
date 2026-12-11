#!/usr/bin/env bash
# Idempotent load for the legacy CPQ org. Example:
#   ./scripts/load/load_cpq.sh --target-org view-cpq
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
exec python3 "$ROOT/scripts/load/map_and_load.py" load --org cpq "$@"
