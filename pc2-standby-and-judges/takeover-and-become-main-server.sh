#!/usr/bin/env bash
# ==============================================================================
# DISASTER RECOVERY: Promote PC 2 to Main Contest Server
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

echo -e "${RED}${BOLD}======================================================${NC}"
echo -e "${RED}${BOLD}   EMERGENCY FAILOVER: ACTIVATING STANDBY DOMSERVER   ${NC}"
echo -e "${RED}${BOLD}======================================================${NC}"

if [ ! -f .env ]; then
    echo -e "${RED}[✗] Missing .env file in $SCRIPT_DIR${NC}"
    echo -e "${YELLOW}Run: cp .env.example .env${NC}"
    exit 1
fi
source .env

# 1. Clear the way: the standby stack must own its names and port 8080.
echo -e "${BLUE}[1/6]${NC} Stopping remote judges and clearing conflicting containers..."

# 1a. Remote judge daemons point at the dead main server - they must go.
docker compose -f docker-compose.remote-judge.yml down 2>/dev/null || true
for i in 1 2 3 4 5 6 7 8; do
    docker rm -f "dj-remote-judge-${i}" >/dev/null 2>&1 || true
done

# 1b. The standby stack's own names (project dj-standby). Compose recreates its
#     own containers cleanly, but it refuses a name held by any other project or
#     by a hand-made "docker run" container - remove only those.
for name in dj-standby-mariadb dj-standby-domserver dj-standby-judgehost-1 dj-standby-judgehost-2 dj-standby-judgehost-3 dj-standby-judgehost-4; do
    [ -n "$(docker ps -aq --filter "name=^${name}$")" ] || continue
    owner=$(docker inspect -f '{{ index .Config.Labels "com.docker.compose.project" }}' "$name" 2>/dev/null || true)
    if [ "$owner" != "dj-standby" ]; then
        echo -e "${YELLOW}    - removing foreign container ${name} (project: ${owner:-none})${NC}"
        docker rm -f "$name" >/dev/null 2>&1 || true
    fi
done

# 1c. A copy of the MAIN stack may exist on this PC (names dj-mariadb,
#     dj-domserver, dj-judgehost-N). It no longer collides by name, but a running
#     dj-domserver holds port 8080 and would race the standby server. Stop it -
#     do NOT delete it, its data volume and config stay exactly as they are.
LEGACY_RUNNING=""
for name in dj-mariadb dj-domserver dj-judgehost-1 dj-judgehost-2 dj-judgehost-3 dj-judgehost-4 dj-judgehost-5 dj-judgehost-6 dj-judgehost-7 dj-judgehost-8; do
    if [ -n "$(docker ps -q --filter "name=^${name}$")" ]; then
        LEGACY_RUNNING="${LEGACY_RUNNING} ${name}"
    fi
done
if [ -n "${LEGACY_RUNNING// /}" ]; then
    echo -e "${YELLOW}    - stopping leftover main-stack containers:${LEGACY_RUNNING}${NC}"
    docker stop $LEGACY_RUNNING >/dev/null 2>&1 || true
fi

# 1d. Last resort: anything else still publishing 80 or 8080 stops the DOMserver from
#     binding it, and that failure would only surface after the DB import.
PORT_HOG=$(docker ps --filter "publish=8080" --filter "publish=80" --format '{{.Names}}' 2>/dev/null | tr '\n' ' ')
if [ -n "${PORT_HOG// /}" ]; then
    echo -e "${YELLOW}[!] Still publishing port 80/8080: ${PORT_HOG} - stopping.${NC}"
    docker stop $PORT_HOG >/dev/null 2>&1 || true
fi

# 2. Find the newest database backup that is actually readable.
# PC 1 keeps a live dump plus a safety copy (domjudge_live.prev.sql.gz, about ten
# minutes older), so if the newest file is truncated or not a valid gzip we fall
# back to the one behind it instead of failing the import halfway through.
mkdir -p "$SCRIPT_DIR/backups"
LATEST_BACKUP=""
while IFS= read -r CANDIDATE; do
    [ -s "$CANDIDATE" ] || continue
    if [[ "$CANDIDATE" == *.gz ]] && ! gzip -t "$CANDIDATE" 2>/dev/null; then
        echo -e "${YELLOW}[!] Skipping damaged snapshot: $(basename "$CANDIDATE")${NC}"
        continue
    fi
    LATEST_BACKUP="$CANDIDATE"
    break
done < <(ls -t "$SCRIPT_DIR"/backups/*.sql.gz "$SCRIPT_DIR"/backups/*.sql 2>/dev/null)

if [ -z "$LATEST_BACKUP" ]; then
    echo -e "${RED}[✗] No usable .sql / .sql.gz backup file found in $SCRIPT_DIR/backups!${NC}"
    echo "Please place your latest backup inside $SCRIPT_DIR/backups/ and run again."
    exit 1
fi

echo -e "${GREEN}[✓] Restoring from snapshot: ${BOLD}$(basename "$LATEST_BACKUP")${NC} ($(date -r "$LATEST_BACKUP" +'%Y-%m-%d %H:%M:%S'), $(du -h "$LATEST_BACKUP" | cut -f1))"

# 3. Start MariaDB
echo -e "${BLUE}[2/6]${NC} Starting MariaDB container on PC 2..."
docker compose -f docker-compose.standby.yml up -d mariadb

echo -e "${BLUE}[3/6]${NC} Waiting for MariaDB to be ready for import..."
# -h 127.0.0.1 forces a TCP connection on purpose: on a fresh volume the image's
# entrypoint first runs a temporary server with networking disabled, which a
# socket connection would happily talk to - and that server is killed mid-import.
# TCP only answers once the real server is up, so this cannot import into the
# throwaway instance.
DB_READY=0
for i in {1..90}; do
    if docker compose -f docker-compose.standby.yml exec -T mariadb \
        mariadb -h 127.0.0.1 -P 3306 -uroot -p"${MYSQL_ROOT_PASSWORD}" -e "SELECT 1;" >/dev/null 2>&1; then
        DB_READY=1
        break
    fi
    sleep 1
done

if [ "$DB_READY" -ne 1 ]; then
    echo -e "${RED}[✗] MariaDB did not become ready in 90s. Last container logs:${NC}"
    docker compose -f docker-compose.standby.yml logs --tail 30 mariadb || true
    exit 1
fi
echo -e "${GREEN}[✓] MariaDB is accepting connections.${NC}"

# 4. Import the database snapshot
echo -e "${BLUE}[4/6]${NC} Restoring database from snapshot..."
# Backups are gzip-compressed since the rotation change; plain .sql still works.
# The database only exists automatically on a brand-new volume; create it if a
# previous run left the volume behind without it.
docker compose -f docker-compose.standby.yml exec -T mariadb \
    mariadb -h 127.0.0.1 -uroot -p"${MYSQL_ROOT_PASSWORD}" \
    -e "CREATE DATABASE IF NOT EXISTS domjudge CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
        CREATE USER IF NOT EXISTS 'domjudge'@'%' IDENTIFIED BY '${MYSQL_PASSWORD}';
        GRANT ALL ON domjudge.* TO 'domjudge'@'%'; FLUSH PRIVILEGES;"

if [[ "$LATEST_BACKUP" == *.gz ]]; then
    gzip -dc "$LATEST_BACKUP" | docker compose -f docker-compose.standby.yml exec -T mariadb mariadb -h 127.0.0.1 -uroot -p"${MYSQL_ROOT_PASSWORD}" domjudge
else
    docker compose -f docker-compose.standby.yml exec -T mariadb mariadb -h 127.0.0.1 -uroot -p"${MYSQL_ROOT_PASSWORD}" domjudge < "$LATEST_BACKUP"
fi
docker compose -f docker-compose.standby.yml exec -T mariadb mariadb -h 127.0.0.1 -uroot -p"${MYSQL_ROOT_PASSWORD}" domjudge -e "UPDATE team SET externalid = name WHERE externalid IS NULL OR externalid = '';"
echo -e "${GREEN}[✓] Database restored successfully!${NC}"

# 5. Start DOMserver and wait for readiness
echo -e "${BLUE}[5/6]${NC} Starting DOMserver on PC 2..."
docker compose -f docker-compose.standby.yml up -d domserver

echo -e "${YELLOW}      Waiting for DOMserver to finish initializing...${NC}"
DOMSERVER_READY=0
for i in {1..60}; do
    HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:8080/ 2>/dev/null || echo "000")
    if [ "$HTTP_CODE" = "200" ] || [ "$HTTP_CODE" = "302" ]; then
        if docker compose -f docker-compose.standby.yml exec -T domserver supervisorctl status 2>/dev/null | grep -q "nginx.*RUNNING"; then
            DOMSERVER_READY=1
            break
        fi
    fi
    sleep 2
done

if [ "$DOMSERVER_READY" -ne 1 ]; then
    echo -e "${YELLOW}[!] Warning: DOMserver took longer than expected to report ready, proceeding...${NC}"
else
    echo -e "${GREEN}[✓] DOMserver is ready and accepting requests.${NC}"
fi

# 6. Apply PHP-FPM / Nginx contest tuning & Sync Passwords & Brand Assets
echo -e "${BLUE}[6/6]${NC} Tuning DOMserver limits and synchronizing credentials..."
docker compose -f docker-compose.standby.yml exec -T domserver bash -c '
sed -i "s|php_admin_value\[upload_max_filesize\] = .*|php_admin_value[upload_max_filesize] = 512M|" /opt/domjudge/domserver/etc/domjudge-fpm.conf
sed -i "s|php_admin_value\[post_max_size\] = .*|php_admin_value[post_max_size] = 512M|" /opt/domjudge/domserver/etc/domjudge-fpm.conf
sed -i "s|client_max_body_size .*|client_max_body_size 512M;|" /etc/nginx/snippets/domjudge-inner
supervisorctl restart php >/dev/null 2>&1 || true
supervisorctl restart nginx >/dev/null 2>&1 || true
' 2>/dev/null || true

# Copy branding assets if present
if [ -d "$SCRIPT_DIR/custom-templates" ]; then
    for asset in DOMjudgelogo.svg hive-logo.png hive-logo-white.png favicon.svg favicon-32x32.png favicon-16x16.png favicon.ico apple-touch-icon.png hive-theme.css; do
        if [ -f "$SCRIPT_DIR/custom-templates/$asset" ]; then
            if [[ "$asset" == *.css ]]; then
                docker compose -f docker-compose.standby.yml cp "$SCRIPT_DIR/custom-templates/$asset" domserver:/opt/domjudge/domserver/webapp/public/css/custom/ 2>/dev/null || true
            elif [[ "$asset" == favicon.* || "$asset" == apple-touch-icon.* ]]; then
                docker compose -f docker-compose.standby.yml cp "$SCRIPT_DIR/custom-templates/$asset" domserver:/opt/domjudge/domserver/webapp/public/ 2>/dev/null || true
            else
                docker compose -f docker-compose.standby.yml cp "$SCRIPT_DIR/custom-templates/$asset" domserver:/opt/domjudge/domserver/webapp/public/images/ 2>/dev/null || true
            fi
        fi
    done
    docker compose -f docker-compose.standby.yml exec -T domserver chown -R www-data:www-data /opt/domjudge/domserver/webapp/public/images/ /opt/domjudge/domserver/webapp/public/css/custom/ /opt/domjudge/domserver/webapp/public/favicon.ico /opt/domjudge/domserver/webapp/public/apple-touch-icon.png 2>/dev/null || true
fi

# Sync passwords into restored database
docker compose -f docker-compose.standby.yml exec -T domserver /opt/domjudge/domserver/webapp/bin/console domjudge:reset-user-password admin "${DOMJUDGE_ADMIN_PASSWORD}" >/dev/null 2>&1 || true
docker compose -f docker-compose.standby.yml exec -T domserver /opt/domjudge/domserver/webapp/bin/console domjudge:reset-user-password judgehost "${JUDGEDAEMON_PASSWORD}" >/dev/null 2>&1 || true
docker compose -f docker-compose.standby.yml exec -T domserver /opt/domjudge/domserver/webapp/bin/console domjudge:reset-user-password spectator "spectator" >/dev/null 2>&1 || true
docker compose -f docker-compose.standby.yml exec -T domserver /opt/domjudge/domserver/webapp/bin/console cache:clear >/dev/null 2>&1 || true

# Start local judgehosts
echo -e "${BLUE}      Starting local judgehosts on PC 2...${NC}"
docker compose -f docker-compose.standby.yml up -d judgehost-1 judgehost-2 judgehost-3 judgehost-4

# Detect active IP on PC 2 (prioritize default outbound route, filter docker bridges)
MY_IP=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}' | head -n1 || true)
if [ -z "${MY_IP}" ] || [[ "${MY_IP}" =~ ^10\.20[01]\. ]]; then
    MY_IP=$(ip -br -4 addr show up 2>/dev/null | awk '$1 ~ /^(wl|wlan|eth|en)/ {print $3}' | cut -d/ -f1 | head -n1 || true)
fi
MY_IP="${MY_IP:-localhost}"

# Broadcast beebattle.local pointing to PC 2 IP
DOMAIN_NAME="${CONTEST_DOMAIN:-beebattle.local}"
if command -v avahi-publish-address >/dev/null 2>&1; then
    pkill -f "avahi-publish-address.*${DOMAIN_NAME}" 2>/dev/null || true
    nohup avahi-publish-address -R "${DOMAIN_NAME}" "${MY_IP}" </dev/null >/dev/null 2>&1 &
fi

echo ""
echo -e "${GREEN}${BOLD}══════════════════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}${BOLD}       FAILOVER SUCCESSFUL! PC 2 IS NOW THE MAIN SERVER           ${NC}"
echo -e "${GREEN}${BOLD}══════════════════════════════════════════════════════════════════${NC}"
echo -e "  Contest URL for Teams : ${YELLOW}${BOLD}http://${DOMAIN_NAME}${NC}"
echo -e "  Direct IP Fallback    : ${CYAN}http://${MY_IP}${NC}"
echo -e "  Admin URL             : ${CYAN}http://${DOMAIN_NAME}/jury${NC}"
echo -e "  Admin Username        : admin"
echo -e "  Admin Password        : ${DOMJUDGE_ADMIN_PASSWORD}"
echo -e "${GREEN}${BOLD}══════════════════════════════════════════════════════════════════${NC}"
echo -e "Teams keep accessing http://${DOMAIN_NAME} without changing any URL!"
echo -e "Tip: Unplug PC 1 from the network switch so it does not conflict with mDNS."

if command -v qrencode >/dev/null 2>&1; then
    echo ""
    echo -e "${BOLD}${CYAN}  Contestant QR Code (Scan to open http://${DOMAIN_NAME}):${NC}"
    qrencode -t UTF8 "http://${DOMAIN_NAME}" 2>/dev/null || true
fi
