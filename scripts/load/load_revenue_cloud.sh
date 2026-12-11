#!/usr/bin/env bash
# Idempotent load for the Revenue Cloud org. Does not load SBQQ records.
#   ./scripts/load/load_revenue_cloud.sh --target-org view-rc
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
exec python3 "$ROOT/scripts/load/map_and_load.py" load --org revenue "$@"
