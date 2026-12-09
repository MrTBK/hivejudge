#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
CYAN='\033[0;36m'
BOLD='\033[1m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${BLUE}${BOLD}======================================================${NC}"
echo -e "${BLUE}${BOLD}      DOMjudge Secondary PC - Start Remote Judges     ${NC}"
echo -e "${BLUE}${BOLD}======================================================${NC}"

if [ ! -f .env ]; then
    echo -e "${RED}[✗] Missing .env file in $SCRIPT_DIR${NC}"
    echo -e "${YELLOW}Run: cp .env.example .env and edit MAIN_SERVER_IP${NC}"
    exit 1
fi

source .env

echo -e "${BLUE}[1/3]${NC} Testing connectivity to Main DOMserver (${MAIN_SERVER_IP}:8080)..."
if curl -s --connect-timeout 4 "http://${MAIN_SERVER_IP}:8080/" >/dev/null 2>&1 || curl -s --connect-timeout 4 "http://${MAIN_SERVER_IP}:8080/api/v4/judgehosts" >/dev/null 2>&1; then
    echo -e "${GREEN}[✓] Main DOMserver is reachable!${NC}"
else
    echo -e "${RED}[✗] Cannot reach http://${MAIN_SERVER_IP}:8080/${NC}"
    echo -e "${YELLOW}Please verify:${NC}"
    echo -e "  1. Both PCs are on the same Wi-Fi / Ethernet."
    echo -e "  2. MAIN_SERVER_IP in .env is correct."
    echo -e "  3. Firewall on Main PC allows port 8080."
    read -rp "Continue anyway? (y/N): " choice
    if [[ ! "$choice" =~ ^[Yy]$ ]]; then
        exit 1
    fi
fi

# Reachability alone is not enough: the judgehost password changes every time PC 1 runs start-contest*.sh.
echo -e "${BLUE}      Checking judgehost credentials...${NC}"
AUTH_CODE=$(curl -s -o /dev/null -w '%{http_code}' --connect-timeout 5 \
    -u "judgehost:${JUDGEDAEMON_PASSWORD}" "http://${MAIN_SERVER_IP}:8080/api/v4/judgehosts" || echo "000")
if [ "$AUTH_CODE" = "401" ]; then
    echo -e "${RED}[✗] DOMserver rejected the judgehost password (HTTP ${AUTH_CODE}).${NC}"
    echo -e "${YELLOW}JUDGEDAEMON_PASSWORD in this .env is stale. Copy the current value from PC 1's .env${NC}"
    echo -e "${YELLOW}(or run ./deploy-to-pc2-ssh.sh on PC 1, which pushes it for you).${NC}"
    exit 1
elif [ "$AUTH_CODE" = "200" ]; then
    echo -e "${GREEN}[✓] Credentials accepted.${NC}"
else
    echo -e "${YELLOW}[!] Credential check returned HTTP ${AUTH_CODE}; continuing.${NC}"
fi

# Detect CPU cores on PC 2 to determine safe judgehost count
CPU_CORES=$(nproc 2>/dev/null || echo 4)
echo -e "${BLUE}[2/3]${NC} Detected ${CPU_CORES} CPU core(s) on this machine."

echo -e "${BLUE}[3/3]${NC} Starting Remote Judgehosts..."
docker compose -f docker-compose.remote-judge.yml up -d

echo -e "${YELLOW}      Waiting for judges to register with DOMserver...${NC}"
REGISTERED=0
for _ in {1..20}; do
    REGISTERED=$(curl -s --connect-timeout 3 -u "judgehost:${JUDGEDAEMON_PASSWORD}" \
        "http://${MAIN_SERVER_IP}:8080/api/v4/judgehosts" 2>/dev/null | grep -o '"hostname":"remote-judge-[^"]*"' | sort -u | wc -l | tr -d '[:space:]' || echo 0)
    [ "${REGISTERED:-0}" -ge 1 ] && break
    sleep 2
done
echo ""
if [ "${REGISTERED:-0}" -ge 1 ]; then
    echo -e "${GREEN}${BOLD}[✓] ${REGISTERED} remote judgehost(s) registered on DOMserver.${NC}"
else
    echo -e "${RED}${BOLD}[!] Containers started but no remote judge shows up on DOMserver yet.${NC}"
    echo -e "${YELLOW}Last log lines:${NC}"
    docker compose -f docker-compose.remote-judge.yml logs --tail=5 2>&1 | sed 's/^/    /'
fi
echo -e "Check logs anytime with:  ${CYAN}docker compose -f docker-compose.remote-judge.yml logs -f${NC}"
echo -e "Stop judges with:        ${CYAN}./stop-remote-judges.sh${NC}"
