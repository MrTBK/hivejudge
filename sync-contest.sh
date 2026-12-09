#!/usr/bin/env bash
# ==============================================================================
# Re-fetch real DOMjudge standings into the presentation.
#
# Run this any time to refresh presentation/contest-data.json, then press [R]
# in the already-open presentation to reload it. Read-only against DOMjudge.
#
#   ./sync-contest.sh                 # most recently finished contest
#   ./sync-contest.sh finals          # a specific contest
#   ./sync-contest.sh --list          # what contests exist?
#   ./sync-contest.sh finals --top 12 # only the top 12 teams
# ==============================================================================
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/.env" 2>/dev/null || true

DOMJUDGE_URL="${DOMJUDGE_URL:-http://localhost:8080}"
DOMJUDGE_USER="${DOMJUDGE_ADMIN_USER:-admin}"
DOMJUDGE_PASS="${DOMJUDGE_ADMIN_PASSWORD:-admin1234}"

echo "======================================================"
echo "   Syncing DOMjudge standings for the resolver        "
echo "======================================================"
echo "Server: ${DOMJUDGE_URL}"
echo "User:   ${DOMJUDGE_USER}"
echo ""

DOMJUDGE_URL="${DOMJUDGE_URL}" \
DOMJUDGE_USER="${DOMJUDGE_USER}" \
DOMJUDGE_PASS="${DOMJUDGE_PASS}" \
python3 "${SCRIPT_DIR}/sync-contest.py" "$@"

echo ""
echo "[✓] Synced. Press [R] in the presentation to reload the board."
