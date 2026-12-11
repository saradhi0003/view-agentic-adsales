#!/usr/bin/env bash
# Delete rows this loader can recognize. Products stay unless --include-catalog.
#   ./scripts/load/reset.sh --org cpq --target-org view-cpq
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
exec python3 "$ROOT/scripts/load/map_and_load.py" reset "$@"
