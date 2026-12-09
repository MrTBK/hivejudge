#!/usr/bin/env bash
# ==============================================================================
# 1-Click Automated Setup for PC 2 (12-Thread Core i7 Optimized: 8 Judges)
# ==============================================================================
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BOLD='\033[1m'
NC='\033[0m'

echo -e "${CYAN}${BOLD}======================================================${NC}"
echo -e "${CYAN}${BOLD}       DOMjudge PC 2 Automated Setup (8 Judges)       ${NC}"
echo -e "${CYAN}${BOLD}======================================================${NC}"

if [ -z "${1:-}" ]; then
    echo -e "${RED}[✗] Missing PC 1 IP address.${NC}"
    echo -e "${YELLOW}Usage:   ./setup-pc2.sh <PC1_IP>${NC}"
    echo -e "${YELLOW}Example: ./setup-pc2.sh 192.168.1.50${NC}"
    exit 1
fi

PC1_IP="$1"

# 1. Update .env with PC1 IP
echo -e "\n${CYAN}[1/4] Configuring PC 1 IP (${PC1_IP})...${NC}"
if [ ! -f "${SCRIPT_DIR}/pc2-standby-and-judges/.env" ]; then
    cp "${SCRIPT_DIR}/pc2-standby-and-judges/.env.example" "${SCRIPT_DIR}/pc2-standby-and-judges/.env"
fi
sed -i "s/^MAIN_SERVER_IP=.*/MAIN_SERVER_IP=${PC1_IP}/" "${SCRIPT_DIR}/pc2-standby-and-judges/.env"
echo -e "${GREEN}[✓] Updated pc2-standby-and-judges/.env${NC}"

# 2. Test Network Reachability to PC 1
echo -e "\n${CYAN}[2/4] Testing connectivity to Main DOMserver (${PC1_IP}:8080)...${NC}"
if curl -s --connect-timeout 4 "http://${PC1_IP}:8080/" >/dev/null 2>&1 || curl -s --connect-timeout 4 "http://${PC1_IP}:8080/api/v4/judgehosts" >/dev/null 2>&1; then
    echo -e "${GREEN}[✓] Connection successful! PC 1 is reachable.${NC}"
else
    echo -e "${YELLOW}[!] Warning: Cannot reach http://${PC1_IP}:8080/ yet.${NC}"
    echo -e "${YELLOW}    Ensure PC 1 has DOMjudge running (./start-contest.sh) and firewall allows port 8080.${NC}"
fi

# 3. Check / Build Compiler Image
echo -e "\n${CYAN}[3/4] Checking custom judgehost image (domjudge/judgehost:9.0.1-custom)...${NC}"
if docker image inspect domjudge/judgehost:9.0.1-custom >/dev/null 2>&1; then
    echo -e "${GREEN}[✓] Compiler image already built!${NC}"
else
    echo -e "${YELLOW}[*] Building compiler image with C++, Python, Java, Rust, Kotlin...${NC}"
    docker build -t domjudge/judgehost:9.0.1-custom -f "${SCRIPT_DIR}/Dockerfile.judgehost" "${SCRIPT_DIR}"
    echo -e "${GREEN}[✓] Compiler image built successfully!${NC}"
fi

# 4. Launch 8 Remote Judges
echo -e "\n${CYAN}[4/4] Starting 8 Parallel Remote Judges on this PC...${NC}"
cd "${SCRIPT_DIR}/pc2-standby-and-judges"
docker compose -f docker-compose.remote-judge.yml up -d

echo ""
echo -e "${GREEN}${BOLD}======================================================${NC}"
echo -e "${GREEN}${BOLD}   [✓] SUCCESS: 8 REMOTE JUDGEHOSTS ARE RUNNING!      ${NC}"
echo -e "${GREEN}${BOLD}======================================================${NC}"
echo -e "Check your Main PC's admin dashboard:"
echo -e "  👉 ${CYAN}http://${PC1_IP}:8080/jury/judgehosts${NC}"
echo -e "You will see ${BOLD}remote-judge-1 through 8${NC} all active in GREEN!"
