#!/usr/bin/env bash
# Idempotent load for the Agentforce org, including the delivery mirror.
#   ./scripts/load/load_agentforce.sh --target-org view-af
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
exec python3 "$ROOT/scripts/load/map_and_load.py" load --org agentforce "$@"
