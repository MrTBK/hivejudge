#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}"

# Domain published by the start scripts (CONTEST_DOMAIN in .env)
if [ -f .env ]; then source .env; fi
DOMAIN_NAME="${CONTEST_DOMAIN:-beebattle.local}"

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
BOLD='\033[1m'
NC='\033[0m'

echo -e "${YELLOW}${BOLD}Stopping DOMjudge local environment...${NC}"
pkill -f "auto-backup.sh" 2>/dev/null || true
pkill -f "sync-contest" 2>/dev/null || true
pkill -f "serve-backups.sh" 2>/dev/null || true
pkill -f "pull-backups.sh" 2>/dev/null || true
pkill -f "sync-backup-to-remote.sh" 2>/dev/null || true
pkill -f "avahi-publish-address.*${DOMAIN_NAME}" 2>/dev/null || true

# Stop main stack
docker compose stop 2>/dev/null || true

# Stop standby stack (from takeover)
if [ -f "pc2-standby-and-judges/docker-compose.standby.yml" ]; then
    docker compose -f pc2-standby-and-judges/docker-compose.standby.yml stop 2>/dev/null || true
fi

# Stop remote judge stack if present
if [ -f "pc2-standby-and-judges/docker-compose.remote-judge.yml" ]; then
    docker compose -f pc2-standby-and-judges/docker-compose.remote-judge.yml stop 2>/dev/null || true
fi

echo -e "${GREEN}[✓] DOMjudge containers stopped safely.${NC}"
echo -e "${BLUE}Contest data and submissions are preserved in named volume 'dj-db-data'.${NC}"
echo -e "Run ${BOLD}./start-contest.sh${NC} anytime to resume the contest."
