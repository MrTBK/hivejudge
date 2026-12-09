#!/usr/bin/env bash
# ==============================================================================
# 1-Click Deployment to PC 2 over SSH
# Usage: ./deploy-to-pc2-ssh.sh <PC2_IP> [PC2_USERNAME]
# Example: ./deploy-to-pc2-ssh.sh 10.119.136.55 tbk
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BOLD='\033[1m'
NC='\033[0m'

PC2_IP="${1:-}"
PC2_USER="${2:-$(whoami)}"

if [ -z "$PC2_IP" ]; then
    echo -e "${RED}Usage: $0 <PC2_IP> [PC2_USERNAME]${NC}"
    echo -e "Example: $0 10.119.136.55 tbk"
    exit 1
fi

echo -e "${BLUE}${BOLD}======================================================${NC}"
echo -e "${BLUE}${BOLD}   Deploying DOMjudge Secondary Node to ${PC2_USER}@${PC2_IP}   ${NC}"
echo -e "${BLUE}${BOLD}======================================================${NC}"

# Detect Main PC IP
# (use the default-route source IP: 172.16-31.x is a valid LAN range, so it must not be filtered out)
MAIN_IP=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}' | head -n1)
MAIN_IP="${MAIN_IP:-127.0.0.1}"
JUDGE_PW=$(grep -E '^JUDGEDAEMON_PASSWORD=' "$SCRIPT_DIR/.env" | tail -n1 | cut -d= -f2-)

echo -e "${BLUE}[1/5]${NC} Testing SSH connection to ${PC2_USER}@${PC2_IP}..."
ssh -o ConnectTimeout=5 "${PC2_USER}@${PC2_IP}" "echo '[SSH OK] Connected to PC 2'"

echo -e "${BLUE}[2/5]${NC} Synchronizing scripts and configs..."
ssh "${PC2_USER}@${PC2_IP}" "mkdir -p ~/domjudge-pc2/backups"
rsync -avz "$SCRIPT_DIR/pc2-standby-and-judges/" "${PC2_USER}@${PC2_IP}:~/domjudge-pc2/"

# Set Main PC IP in remote .env
ssh "${PC2_USER}@${PC2_IP}" "sed -i 's|^MAIN_SERVER_IP=.*|MAIN_SERVER_IP=${MAIN_IP}|' ~/domjudge-pc2/.env"
# Keep PC 2's copy of the judgehost password in sync with PC 1's .env (the source of truth)
if [ -n "$JUDGE_PW" ]; then
    # awk, not sed: the password may contain '|' or '&', which sed would mangle.
    printf '%s\n' "$JUDGE_PW" | ssh "${PC2_USER}@${PC2_IP}" 'PW=$(cat); export PW; awk "/^JUDGEDAEMON_PASSWORD=/ { print \"JUDGEDAEMON_PASSWORD=\" ENVIRON[\"PW\"]; found=1; next } { print } END { if (!found) print \"JUDGEDAEMON_PASSWORD=\" ENVIRON[\"PW\"] }" ~/domjudge-pc2/.env > ~/domjudge-pc2/.env.new && mv ~/domjudge-pc2/.env.new ~/domjudge-pc2/.env'
    echo -e "${GREEN}[✓] Pushed current JUDGEDAEMON_PASSWORD to PC 2.${NC}"
fi

echo -e "${BLUE}[3/5]${NC} Checking if custom judgehost image exists on PC 2..."
REMOTE_HAS_IMG=$(ssh "${PC2_USER}@${PC2_IP}" "docker images -q domjudge/judgehost:9.0.1-custom 2>/dev/null" || true)

if [ -z "$REMOTE_HAS_IMG" ]; then
    echo -e "${YELLOW}Image not found on PC 2. Streaming domjudge/judgehost:9.0.1-custom over network...${NC}"
    docker save domjudge/judgehost:9.0.1-custom | ssh "${PC2_USER}@${PC2_IP}" "docker load"
    echo -e "${GREEN}[✓] Image transferred and loaded on PC 2!${NC}"
else
    echo -e "${GREEN}[✓] PC 2 already has domjudge/judgehost:9.0.1-custom!${NC}"
fi

echo -e "${BLUE}[4/5]${NC} Starting remote judges on PC 2..."
ssh "${PC2_USER}@${PC2_IP}" "cd ~/domjudge-pc2 && ./start-remote-judges.sh"

echo -e "${BLUE}[5/5]${NC} Sending initial database backup..."
LATEST_BACKUP=$(ls -t "$SCRIPT_DIR"/backups/*.sql.gz "$SCRIPT_DIR"/backups/*.sql 2>/dev/null | head -n1 || true)
if [ -n "$LATEST_BACKUP" ]; then
    rsync -avz "$LATEST_BACKUP" "${PC2_USER}@${PC2_IP}:~/domjudge-pc2/backups/"
    echo -e "${GREEN}[✓] Initial backup synced!${NC}"
fi

echo ""
echo -e "${GREEN}${BOLD}══════════════════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}${BOLD}   PC 2 IS FULLY CONFIGURED AS EXTRA JUDGE & STANDBY BACKUP!      ${NC}"
echo -e "${GREEN}${BOLD}══════════════════════════════════════════════════════════════════${NC}"
echo -e "To stream live backups continuously during the contest, run:"
echo -e "  ${YELLOW}./sync-backup-to-remote.sh ${PC2_USER}@${PC2_IP}:~/domjudge-pc2/backups/ &${NC}"
echo ""
