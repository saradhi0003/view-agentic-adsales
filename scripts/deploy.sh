#!/usr/bin/env bash
# Deploy the package directories that match the org.
#   ./scripts/deploy.sh cpq view-cpq
#   ./scripts/deploy.sh revenue view-rc
#   ./scripts/deploy.sh agentforce view-af
set -euo pipefail
KIND="${1:?usage: deploy.sh cpq|revenue|agentforce <org-alias>}"
TARGET="${2:?usage: deploy.sh cpq|revenue|agentforce <org-alias>}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
case "$KIND" in
  cpq) DIRS=(-d force-app/main -d force-app/cpq) ;;
  revenue)
    # The Revenue Cloud org has no Campaign or CampaignMember object.
    # Deploy a copy of force-app/main without the Campaign folders and permission-set entries.
    STAGE="$(mktemp -d)"
    trap 'rm -rf "$STAGE"' EXIT
    cp -r force-app/main "$STAGE/main"
    python3 scripts/strip_campaigns.py "$STAGE"
    DIRS=(-d "$STAGE/main") ;;
  agentforce) DIRS=(-d force-app/main -d force-app/agentforce) ;;
  *) echo "Unknown org kind: $KIND" >&2; exit 1 ;;
esac
exec sf project deploy start --target-org "$TARGET" "${DIRS[@]}"
