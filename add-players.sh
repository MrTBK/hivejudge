#!/usr/bin/env bash
# ==============================================================================
# Provision 30 Player Accounts (player1 .. player30)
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
echo -e "${BOLD}${BLUE}       DOMjudge - Provision 30 Player Accounts        ${NC}"
echo -e "${BOLD}${BLUE}======================================================${NC}"

if [ ! -f "${SCRIPT_DIR}/.env" ]; then
  echo -e "${RED}[✗] .env file not found in ${SCRIPT_DIR}.${NC}"
  exit 1
fi

source "${SCRIPT_DIR}/.env"

DB_CONTAINER="dj-mariadb"
if [ "$(docker inspect -f '{{.State.Status}}' dj-standby-mariadb 2>/dev/null)" = "running" ]; then
  DB_CONTAINER="dj-standby-mariadb"
fi
DOMSERVER_CONTAINER="dj-domserver"
if [ "$(docker inspect -f '{{.State.Status}}' dj-standby-domserver 2>/dev/null)" = "running" ]; then
  DOMSERVER_CONTAINER="dj-standby-domserver"
fi

echo -e "${BLUE}[1/2]${NC} Inserting 30 teams and player accounts into MariaDB (${DB_CONTAINER})..."
if [ -n "${MYSQL_ROOT_PASSWORD:-}" ]; then
  docker exec -i "${DB_CONTAINER}" mariadb -uroot -p"${MYSQL_ROOT_PASSWORD}" domjudge < "${SCRIPT_DIR}/add-players.sql"
else
  docker exec -i "${DB_CONTAINER}" mariadb -udomjudge -p"${MYSQL_PASSWORD}" domjudge < "${SCRIPT_DIR}/add-players.sql"
fi

echo -e "${GREEN}[✓] 30 teams & player accounts provisioned in database.${NC}"

echo -e "${BLUE}[2/2]${NC} Clearing cache in domserver (${DOMSERVER_CONTAINER})..."
docker exec -i "${DOMSERVER_CONTAINER}" /opt/domjudge/domserver/webapp/bin/console cache:clear >/dev/null 2>&1 || true

echo -e "${GREEN}${BOLD}[✓] Successfully added player1 through player30 (password = username)!${NC}"
