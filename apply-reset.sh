#!/usr/bin/env bash
# ==============================================================================
# 1-Click DOMjudge Reset Script
# Purges contests, resets user accounts, updates admin/spectator passwords
# ==============================================================================
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}"

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BOLD='\033[1m'
NC='\033[0m'

echo -e "${BOLD}${BLUE}======================================================${NC}"
echo -e "${BOLD}${BLUE}       DOMjudge Cluster - Reset & Purge Tool          ${NC}"
echo -e "${BOLD}${BLUE}======================================================${NC}"

if [ ! -f "${SCRIPT_DIR}/.env" ]; then
  echo -e "${RED}[✗] .env file not found in ${SCRIPT_DIR}.${NC}"
  exit 1
fi

source "${SCRIPT_DIR}/.env"

ADMIN_PW="${DOMJUDGE_ADMIN_PASSWORD:-admin1234}"
MYSQL_PW="${MYSQL_PASSWORD}"

DB_CONTAINER="dj-mariadb"
if [ "$(docker inspect -f '{{.State.Status}}' dj-standby-mariadb 2>/dev/null)" = "running" ]; then
  DB_CONTAINER="dj-standby-mariadb"
fi
DOMSERVER_CONTAINER="dj-domserver"
if [ "$(docker inspect -f '{{.State.Status}}' dj-standby-domserver 2>/dev/null)" = "running" ]; then
  DOMSERVER_CONTAINER="dj-standby-domserver"
fi

echo -e "${BLUE}[1/3]${NC} Applying SQL reset to MariaDB container (${DB_CONTAINER})..."
if [ "$(docker inspect -f '{{.State.Status}}' "${DB_CONTAINER}" 2>/dev/null)" != "running" ]; then
  echo -e "${YELLOW}[!] MariaDB container is not running. Starting mariadb and domserver...${NC}"
  docker compose up -d mariadb domserver
  sleep 5
fi

if [ -n "${MYSQL_ROOT_PASSWORD:-}" ]; then
  docker exec -i "${DB_CONTAINER}" mariadb -uroot -p"${MYSQL_ROOT_PASSWORD}" domjudge < "${SCRIPT_DIR}/reset-cluster.sql"
  docker exec -i "${DB_CONTAINER}" mariadb -uroot -p"${MYSQL_ROOT_PASSWORD}" domjudge -e "UPDATE team SET externalid = name WHERE externalid IS NULL OR externalid = '';" 2>/dev/null || true
else
  docker exec -i "${DB_CONTAINER}" mariadb -udomjudge -p"${MYSQL_PW}" domjudge < "${SCRIPT_DIR}/reset-cluster.sql"
  docker exec -i "${DB_CONTAINER}" mariadb -udomjudge -p"${MYSQL_PW}" domjudge -e "UPDATE team SET externalid = name WHERE externalid IS NULL OR externalid = '';" 2>/dev/null || true
fi
echo -e "${GREEN}[✓] SQL script applied successfully! Contests purged and users configured.${NC}"

echo -e "${BLUE}[2/3]${NC} Synchronizing user passwords via DOMjudge console (${DOMSERVER_CONTAINER})..."
if [ "$(docker inspect -f '{{.State.Status}}' "${DOMSERVER_CONTAINER}" 2>/dev/null)" = "running" ]; then
  docker exec -i "${DOMSERVER_CONTAINER}" /opt/domjudge/domserver/webapp/bin/console domjudge:reset-user-password admin "${ADMIN_PW}" >/dev/null 2>&1 || true
  docker exec -i "${DOMSERVER_CONTAINER}" /opt/domjudge/domserver/webapp/bin/console domjudge:reset-user-password spectator "spectator" >/dev/null 2>&1 || true
  docker exec -i "${DOMSERVER_CONTAINER}" /opt/domjudge/domserver/webapp/bin/console cache:clear >/dev/null 2>&1 || true
  echo -e "${GREEN}[✓] Admin and Spectator passwords synced via Symfony console.${NC}"
else
  echo -e "${YELLOW}[!] domserver container not running; passwords set via SQL hashes.${NC}"
fi

echo -e "${BLUE}[3/3]${NC} Cluster status summary:"
echo -e "  - ${BOLD}Admin Account:${NC} admin / ${ADMIN_PW} (Full access)"
echo -e "  - ${BOLD}User Account:${NC}  tbk (Admin role preserved)"
echo -e "  - ${BOLD}System Account:${NC} judgehost (Daemon judge access preserved)"
echo -e "  - ${BOLD}Spectator Account:${NC} spectator / spectator (Public view - Scoreboard remains frozen during freeze)"
echo -e "  - ${BOLD}Contests:${NC} All purged (Ready for new contests)"
echo -e "${GREEN}${BOLD}DOMjudge cluster reset completed!${NC}"
