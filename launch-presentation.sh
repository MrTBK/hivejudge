#!/usr/bin/env bash
# ==============================================================================
# Launch the DOMjudge Scoreboard Ceremony presentation.
#
# By default this syncs the most recently FINISHED contest straight out of
# DOMjudge and then serves the resolver, so the same command works for any
# contest without editing anything.
#
# It only ever issues read-only GET requests against the DOMjudge API. It does
# not touch the database, the contest setup, docker-compose, or any of the
# start-contest scripts.
# ==============================================================================
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/.env" 2>/dev/null || true

GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BOLD='\033[1m'
NC='\033[0m'

PORT="${PRESENTATION_PORT:-3000}"
CONTEST=""
TOP="${PRESENTATION_TOP:-0}"
DO_SYNC=1
OPEN_BROWSER=1
SYNC_ARGS=()

usage() {
  cat <<EOF
Usage: ./launch-presentation.sh [CONTEST_ID] [options]

  CONTEST_ID        Contest id or shortname. Omitted => the most recently
                    finished contest in DOMjudge is picked automatically.

Options:
  --top N           Show only the top N teams (default: all).
  --port N          Port to serve on (default: ${PORT}).
  --no-sync         Keep the existing contest-data.json, do not re-fetch.
  --demo            Ignore DOMjudge and show the built-in sample board.
  --no-browser      Do not open a browser window.
  --list            List the contests DOMjudge knows about, then exit.
  --freeze-minutes N  Treat the last N minutes as the frozen reveal window.
  --penalty N       Penalty minutes per rejected try (default: from contest).
  -h, --help        Show this help.

Examples:
  ./launch-presentation.sh                 # whatever contest just ended
  ./launch-presentation.sh finals --top 12 # a specific contest, top 12 only
  ./launch-presentation.sh --list
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --top)            TOP="$2"; shift 2 ;;
    --port)           PORT="$2"; shift 2 ;;
    --no-sync)        DO_SYNC=0; shift ;;
    --demo)           DO_SYNC=0; DEMO=1; shift ;;
    --no-browser)     OPEN_BROWSER=0; shift ;;
    --list)           DO_LIST=1; shift ;;
    --freeze-minutes) SYNC_ARGS+=(--freeze-minutes "$2"); shift 2 ;;
    --penalty)        SYNC_ARGS+=(--penalty "$2"); shift 2 ;;
    -h|--help)        usage; exit 0 ;;
    -*)               echo -e "${RED}Unknown option: $1${NC}" >&2; usage; exit 2 ;;
    *)                CONTEST="$1"; shift ;;
  esac
done

DOMJUDGE_URL="${DOMJUDGE_URL:-http://localhost:8080}"
DOMJUDGE_USER="${DOMJUDGE_ADMIN_USER:-admin}"
DOMJUDGE_PASS="${DOMJUDGE_ADMIN_PASSWORD:-admin1234}"
DATA_FILE="${SCRIPT_DIR}/presentation/contest-data.json"

export DOMJUDGE_URL DOMJUDGE_USER
export DOMJUDGE_PASS

if [[ -n "${DO_LIST:-}" ]]; then
  exec python3 "${SCRIPT_DIR}/sync-contest.py" --list
fi

echo -e "${CYAN}${BOLD}======================================================${NC}"
echo -e "${CYAN}${BOLD}   DOMjudge Scoreboard Ceremony - Presenter Screen    ${NC}"
echo -e "${CYAN}${BOLD}======================================================${NC}"

# ------------------------------------------------------------------------------
# 1. Pull the real standings (unless told not to)
# ------------------------------------------------------------------------------
if [[ -n "${DEMO:-}" ]]; then
  rm -f "${DATA_FILE}"
  echo -e "${YELLOW}[!] Demo mode: showing the built-in sample board.${NC}"
elif [[ ${DO_SYNC} -eq 1 ]]; then
  echo -e "${CYAN}[*] Syncing standings from ${DOMJUDGE_URL} (read-only)...${NC}"
  if [[ -n "${TOP}" && "${TOP}" != "0" ]]; then
    SYNC_ARGS+=(--top "${TOP}")
  fi
  SYNC_CMD=(python3 "${SCRIPT_DIR}/sync-contest.py")
  [[ -n "${CONTEST}" ]] && SYNC_CMD+=("${CONTEST}")
  [[ ${#SYNC_ARGS[@]} -gt 0 ]] && SYNC_CMD+=("${SYNC_ARGS[@]}")
  if "${SYNC_CMD[@]}"; then
    echo -e "${GREEN}[✓] Standings synced.${NC}"
  else
    echo ""
    echo -e "${RED}[x] Could not sync from DOMjudge.${NC}"
    if [[ -f "${DATA_FILE}" ]]; then
      echo -e "${YELLOW}[!] Falling back to the previous export already on disk:${NC}"
      echo -e "    ${DATA_FILE}"
      echo -e "${YELLOW}    Those standings may be out of date.${NC}"
    else
      echo -e "${YELLOW}[!] No previous export found, so the presentation will show"
      echo -e "    the built-in SAMPLE board (clearly marked on screen).${NC}"
      echo -e "    Start DOMjudge, then re-run, or use --list to see contests."
    fi
    echo ""
  fi
else
  if [[ -f "${DATA_FILE}" ]]; then
    echo -e "${CYAN}[*] --no-sync: reusing ${DATA_FILE}${NC}"
  else
    echo -e "${YELLOW}[!] --no-sync but no export exists; showing the sample board.${NC}"
  fi
fi

# ------------------------------------------------------------------------------
# 2. Serve presentation/
# ------------------------------------------------------------------------------
URL="http://localhost:${PORT}"

serving_our_dir() {
  # Confirm the listener on $PORT is ours, so we never silently show whatever
  # unrelated server happens to hold the port.
  curl -fsS --max-time 2 "${URL}/index.html" 2>/dev/null \
    | grep -q 'id="scoreboard-tbody"'
}

if lsof -Pi :"${PORT}" -sTCP:LISTEN -t >/dev/null 2>&1; then
  if serving_our_dir; then
    echo -e "${YELLOW}[!] Reusing the presentation server already on port ${PORT}.${NC}"
  else
    echo -e "${RED}[x] Port ${PORT} is taken by something else.${NC}"
    echo -e "    Pick another with: ./launch-presentation.sh --port 3100"
    exit 1
  fi
else
  nohup python3 -m http.server "${PORT}" --directory "${SCRIPT_DIR}/presentation" \
    >/dev/null 2>&1 &
  SERVER_PID=$!
  sleep 1
  if ! kill -0 "${SERVER_PID}" 2>/dev/null; then
    echo -e "${RED}[x] The web server failed to start on port ${PORT}.${NC}"
    exit 1
  fi
  echo -e "${GREEN}[✓] Presentation server started on port ${PORT} (PID ${SERVER_PID}).${NC}"
fi

# ------------------------------------------------------------------------------
# 3. Report what is actually on screen
# ------------------------------------------------------------------------------
if [[ -f "${DATA_FILE}" ]]; then
  python3 - "${DATA_FILE}" <<'PY' || true
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
except Exception:
    sys.exit(0)
meta = d.get("meta") or {}
print("")
print(f"  Contest  : {d.get('contestTitle', '?')}  (id {d.get('contestId', '?')})")
print(f"  Teams    : {meta.get('teamCount', len(d.get('teams', [])))}")
print(f"  Problems : {len(d.get('problems', []))}")
print(f"  Reveals  : {meta.get('pendingCount', '?')} hidden submission(s)")
print(f"  Penalty  : {d.get('penaltyTime', '?')}m per rejected try")
if meta.get("generatedAt"):
    print(f"  Synced   : {meta['generatedAt']}")
for w in meta.get("warnings") or []:
    print(f"  [!] {w}")
PY
fi

echo ""
echo -e "${GREEN}[✓] Presentation ready at: ${BOLD}${URL}${NC}"
echo ""
echo -e "${BOLD}Presenter Controls:${NC}"
echo -e "  - ${CYAN}[Space] / [Right Arrow] / Click${NC} : Next beat (spotlight, then reveal)"
echo -e "  - ${CYAN}[A]${NC}  Toggle Auto-Play"
echo -e "  - ${CYAN}[M]${NC}  Toggle audio"
echo -e "  - ${CYAN}[F]${NC}  Toggle fullscreen"
echo -e "  - ${CYAN}[R]${NC}  Reset to the frozen board (re-reads the synced data)"
echo ""
echo -e "${BOLD}Re-sync without restarting:${NC} run ./sync-contest.sh, then press ${CYAN}[R]${NC}."
echo ""

if [[ ${OPEN_BROWSER} -eq 1 ]]; then
  if command -v xdg-open >/dev/null 2>&1; then
    xdg-open "${URL}" >/dev/null 2>&1 &
  elif command -v sensible-browser >/dev/null 2>&1; then
    sensible-browser "${URL}" >/dev/null 2>&1 &
  fi
  echo -e "${GREEN}${BOLD}Opened in browser. Enjoy the ceremony.${NC}"
fi
