#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# Domain published by the start scripts (CONTEST_DOMAIN in .env)
if [ -f .env ]; then source .env; fi
DOMAIN_NAME="${CONTEST_DOMAIN:-beebattle.local}"

echo "Stopping remote judgehosts and failover services on PC 2..."
pkill -f "pull-backups.sh" 2>/dev/null || true
pkill -f "avahi-publish-address.*${DOMAIN_NAME}" 2>/dev/null || true
docker compose -f docker-compose.remote-judge.yml down 2>/dev/null || true
docker compose -f docker-compose.standby.yml down 2>/dev/null || true
echo "Remote judgehosts stopped."
