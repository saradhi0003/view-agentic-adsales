#!/usr/bin/env bash
# The Agentforce org gets no seed data. Data 360 unifies data from the CPQ and Revenue Cloud orgs.
#   ./scripts/load/load_agentforce.sh --target-org view-af
echo "Skipped: seed data is not loaded into the Agentforce org. Data 360 unifies it from the CPQ and Revenue Cloud orgs."
exit 0
