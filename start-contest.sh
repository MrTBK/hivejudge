#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}"

# shellcheck source=judges.sh
source "${SCRIPT_DIR}/judges.sh"

GREEN='\033[0;32m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BOLD='\033[1m'
NC='\033[0m'

echo -e "${CYAN}${BOLD}======================================================${NC}"
echo -e "${CYAN}${BOLD}       DOMjudge Local Orchestrator - Bootstrap        ${NC}"
echo -e "${CYAN}${BOLD}======================================================${NC}"

# Detect Active Network Interface & IP (prioritizes Ethernet, then Wi-Fi, then default route)
IFACE_TYPE="Ethernet"
ACTIVE_IFACE=$(ip -br -4 addr show up 2>/dev/null | awk '$1 ~ /^(eth|enp|eno|enx|ens)/ {print $1; exit}' || true)

if [ -z "${ACTIVE_IFACE}" ]; then
  IFACE_TYPE="Wi-Fi"
  ACTIVE_IFACE=$(ip -br -4 addr show up 2>/dev/null | awk '$1 ~ /^(wl|wlan)/ {print $1; exit}' || true)
fi

ACTIVE_IP=""
if [ -n "${ACTIVE_IFACE}" ]; then
  ACTIVE_IP=$(ip -br -4 addr show dev "${ACTIVE_IFACE}" 2>/dev/null | awk '{print $3}' | cut -d/ -f1 || true)
fi

# Fallback to general LAN IP if interface is not found or has no IP assigned
if [ -z "${ACTIVE_IP}" ]; then
  ACTIVE_IP=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}' | head -n1 || true)
  IFACE_TYPE="LAN"
fi
if [ -z "${ACTIVE_IP}" ] || [[ "${ACTIVE_IP}" =~ ^10\.20[01]\. ]]; then
  ACTIVE_IP=$(ip -4 -o addr show scope global 2>/dev/null | awk '{print $2, $4}' | grep -vE '^(docker|br-|veth)' | awk '{print $2}' | cut -d/ -f1 | grep -vE '^(172\.|127\.)' | head -n1 || true)
fi
if [ -z "${ACTIVE_IP}" ]; then
  ACTIVE_IP="127.0.0.1"
  IFACE_TYPE="Localhost"
fi
LAN_IP="${ACTIVE_IP}"

echo -e "${BLUE}[1/5]${NC} Starting MariaDB and DOMserver containers..."
docker compose up -d mariadb domserver

echo -e "${BLUE}[2/5]${NC} Waiting for DOMserver initialization and database setup..."
MAX_WAIT=180
ELAPSED=0
SPINNER='|/-\'
SPIN_IDX=0

while [ ${ELAPSED} -lt ${MAX_WAIT} ]; do
  ADMIN_READY=false
  REST_READY=false
  NGINX_READY=false

  if docker compose exec -T domserver test -s /opt/domjudge/domserver/etc/initial_admin_password.secret 2>/dev/null; then
    ADMIN_READY=true
  fi
  if docker compose exec -T domserver test -s /opt/domjudge/domserver/etc/restapi.secret 2>/dev/null; then
    REST_READY=true
  fi
  if docker compose exec -T domserver supervisorctl status 2>/dev/null | grep -q "nginx.*RUNNING"; then
    NGINX_READY=true
  fi

  HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:8080/ 2>/dev/null || echo "000")

  if [ "${ADMIN_READY}" = "true" ] && [ "${REST_READY}" = "true" ] && [ "${NGINX_READY}" = "true" ] && { [ "${HTTP_CODE}" = "200" ] || [ "${HTTP_CODE}" = "302" ]; }; then
    echo -e "\n${GREEN}[✓] DOMserver and database successfully initialized!${NC}"
    break
  fi

  printf "\r${YELLOW}      [%c] Waiting for initial credentials and web server... (%ds / %ds)${NC}" \
    "${SPINNER:$SPIN_IDX:1}" "${ELAPSED}" "${MAX_WAIT}"
  SPIN_IDX=$(( (SPIN_IDX + 1) % 4 ))
  sleep 3
  ELAPSED=$((ELAPSED + 3))
done

if [ ${ELAPSED} -ge ${MAX_WAIT} ]; then
  echo -e "\n${RED}[✗] Timed out waiting for DOMserver initialization.${NC}"
  echo -e "${YELLOW}Check container logs with: docker compose logs domserver${NC}"
  exit 1
fi

echo -e "${BLUE}[3/5]${NC} Tuning PHP-FPM, Nginx, and Contest Languages..."
# Apply upload limits and memory settings in domserver
docker compose exec -T domserver bash -c '
sed -i "s|php_admin_value\[upload_max_filesize\] = .*|php_admin_value[upload_max_filesize] = 512M|" /opt/domjudge/domserver/etc/domjudge-fpm.conf
sed -i "s|php_admin_value\[post_max_size\] = .*|php_admin_value[post_max_size] = 512M|" /opt/domjudge/domserver/etc/domjudge-fpm.conf
sed -i "s|php_admin_value\[max_file_uploads\] = .*|php_admin_value[max_file_uploads] = 500|" /opt/domjudge/domserver/etc/domjudge-fpm.conf
sed -i "s|php_admin_value\[memory_limit\] = .*|php_admin_value[memory_limit] = 1024M|" /opt/domjudge/domserver/etc/domjudge-fpm.conf
sed -i "s|pm.max_children = .*|pm.max_children = 100|" /opt/domjudge/domserver/etc/domjudge-fpm.conf
sed -i "s|client_max_body_size .*|client_max_body_size 512M;|" /etc/nginx/snippets/domjudge-inner

supervisorctl restart php >/dev/null
supervisorctl restart nginx >/dev/null
'

if [ -f "${SCRIPT_DIR}/custom-templates/DOMjudgelogo.svg" ]; then
  docker compose cp "${SCRIPT_DIR}/custom-templates/DOMjudgelogo.svg" domserver:/opt/domjudge/domserver/webapp/public/images/DOMjudgelogo.svg 2>/dev/null || true
  docker compose cp "${SCRIPT_DIR}/custom-templates/hive-logo.png" domserver:/opt/domjudge/domserver/webapp/public/images/hive-logo.png 2>/dev/null || true
  docker compose cp "${SCRIPT_DIR}/custom-templates/hive-logo-white.png" domserver:/opt/domjudge/domserver/webapp/public/images/hive-logo-white.png 2>/dev/null || true
  docker compose cp "${SCRIPT_DIR}/custom-templates/favicon.svg" domserver:/opt/domjudge/domserver/webapp/public/images/favicon.svg 2>/dev/null || true
  docker compose cp "${SCRIPT_DIR}/custom-templates/favicon-32x32.png" domserver:/opt/domjudge/domserver/webapp/public/images/favicon-32x32.png 2>/dev/null || true
  docker compose cp "${SCRIPT_DIR}/custom-templates/favicon-16x16.png" domserver:/opt/domjudge/domserver/webapp/public/images/favicon-16x16.png 2>/dev/null || true
  docker compose cp "${SCRIPT_DIR}/custom-templates/favicon.ico" domserver:/opt/domjudge/domserver/webapp/public/favicon.ico 2>/dev/null || true
  docker compose cp "${SCRIPT_DIR}/custom-templates/apple-touch-icon.png" domserver:/opt/domjudge/domserver/webapp/public/apple-touch-icon.png 2>/dev/null || true
  docker compose cp "${SCRIPT_DIR}/custom-templates/hive-theme.css" domserver:/opt/domjudge/domserver/webapp/public/css/custom/hive-theme.css 2>/dev/null || true
  docker compose exec -T domserver chown -R www-data:www-data /opt/domjudge/domserver/webapp/public/images/ /opt/domjudge/domserver/webapp/public/css/custom/ /opt/domjudge/domserver/webapp/public/favicon.ico /opt/domjudge/domserver/webapp/public/apple-touch-icon.png 2>/dev/null || true
  docker compose exec -T domserver /opt/domjudge/domserver/webapp/bin/console cache:clear >/dev/null 2>&1 || true
fi

# Ensure required languages are enabled and Go is registered
source "${SCRIPT_DIR}/.env"
docker compose exec -T mariadb mariadb -udomjudge -p"${MYSQL_PASSWORD}" domjudge >/dev/null 2>&1 << 'EOF' || true
START TRANSACTION;
INSERT INTO immutable_executable (userid, hash) 
SELECT 1, MD5('go-compile-v1') 
WHERE NOT EXISTS (SELECT 1 FROM executable WHERE execid = 'go');

SET @imm_id = (SELECT immutable_execid FROM immutable_executable WHERE hash = MD5('go-compile-v1') LIMIT 1);

INSERT INTO executable (execid, description, type, immutable_execid)
SELECT 'go', 'go', 'compile', @imm_id
WHERE NOT EXISTS (SELECT 1 FROM executable WHERE execid = 'go');

INSERT INTO executable_file (immutable_execid, filename, ranknumber, file_content, hash, is_executable)
SELECT @imm_id, 'build', 1, '#!/bin/sh\n# nothing to compile\n', MD5('#!/bin/sh\n# nothing to compile\n'), 1
WHERE NOT EXISTS (SELECT 1 FROM executable_file WHERE immutable_execid = @imm_id AND filename = 'build');

INSERT INTO executable_file (immutable_execid, filename, ranknumber, file_content, hash, is_executable)
SELECT @imm_id, 'run', 2, '#!/bin/sh\nDEST="$1" ; shift\nMEMLIMIT="$1" ; shift\nMAINSOURCE="$1"\nexport GOCACHE=/tmp/gocache\nexport GOPATH=/tmp/gopath\nmkdir -p /tmp/gocache /tmp/gopath\ngo build -o "$DEST" "$@"\nEXITCODE=$?\nrm -rf /tmp/gocache /tmp/gopath\nexit $EXITCODE\n', MD5('go_run_script_v1'), 1
WHERE NOT EXISTS (SELECT 1 FROM executable_file WHERE immutable_execid = @imm_id AND filename = 'run');

INSERT INTO language (langid, externalid, name, extensions, require_entry_point, entry_point_description, allow_submit, allow_judge, time_factor, compile_script, filter_compiler_files, compiler_version_command, runner_version_command)
SELECT 'go', 'go', 'Go', '["go"]', 0, NULL, 1, 1, 1, 'go', 1, 'go version', NULL
WHERE NOT EXISTS (SELECT 1 FROM language WHERE langid = 'go');

UPDATE language SET allow_submit = 1 WHERE langid IN ('cpp', 'c', 'java', 'py3', 'rs', 'kt', 'js', 'csharp', 'go');

-- Ensure spectator user exists
INSERT INTO user (username, name, email, enabled)
SELECT 'spectator', 'Spectator', NULL, 1
WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'spectator');

-- Ensure spectator has api_reader role (roleid = 6) and no jury role (roleid = 2) to keep scoreboard frozen
DELETE FROM userrole WHERE userid = (SELECT userid FROM user WHERE username = 'spectator') AND roleid = 2;
INSERT INTO userrole (userid, roleid)
SELECT u.userid, 6 FROM user u WHERE u.username = 'spectator'
AND NOT EXISTS (SELECT 1 FROM userrole ur WHERE ur.userid = u.userid AND ur.roleid = 6);

-- Ensure all teams have externalid populated for DOMjudge API serialization
UPDATE team SET externalid = name WHERE externalid IS NULL OR externalid = '';

COMMIT;
EOF
echo -e "${GREEN}[✓] Limits set to 512M and languages (C, C++, Java, PyPy3, Rust, Kotlin, JS, C#, Go) enabled.${NC}"

echo -e "${BLUE}[4/5]${NC} Extracting secrets and updating configuration..."
RESTAPI_FILE="/opt/domjudge/domserver/etc/restapi.secret"

source "${SCRIPT_DIR}/.env"
DOMJUDGE_ADMIN_PASSWORD="${DOMJUDGE_ADMIN_PASSWORD:-admin1234}"
ADMIN_PW="${DOMJUDGE_ADMIN_PASSWORD}"

# The judgehost password must stay STABLE across runs.
# restapi.secret lives in the domserver container's writable layer, so recreating the
# container regenerates it. If we adopted that new value every time, PC 2's .env copy
# would go stale instantly and its remote judges would get HTTP 401.
# So .env is the source of truth; restapi.secret only seeds it the first time.
JUDGE_PW="${JUDGEDAEMON_PASSWORD:-}"
if [ -z "${JUDGE_PW}" ]; then
  JUDGE_PW=$(docker compose exec -T domserver awk '$3=="judgehost" {print $4}' "${RESTAPI_FILE}" 2>/dev/null | tr -d '\r\n')
fi
if [ -z "${JUDGE_PW}" ]; then
  JUDGE_PW=$(docker compose exec -T domserver grep -v '^#' "${RESTAPI_FILE}" 2>/dev/null | awk '{print $4}' | tr -d '\r\n')
fi

if [ -z "${JUDGE_PW}" ]; then
  echo -e "${RED}[✗] Failed to extract judgehost password from ${RESTAPI_FILE}.${NC}"
  exit 1
fi

# Sync passwords into DOMjudge database
docker compose exec -T domserver /opt/domjudge/domserver/webapp/bin/console domjudge:reset-user-password admin "${DOMJUDGE_ADMIN_PASSWORD}" >/dev/null 2>&1 || true
docker compose exec -T domserver /opt/domjudge/domserver/webapp/bin/console domjudge:reset-user-password judgehost "${JUDGE_PW}" >/dev/null 2>&1 || true
docker compose exec -T domserver /opt/domjudge/domserver/webapp/bin/console domjudge:reset-user-password spectator "spectator" >/dev/null 2>&1 || true

# Rewrite via awk, not sed: the password may contain '|' or '&', which sed would mangle.
if ! grep -qxF "JUDGEDAEMON_PASSWORD=${JUDGE_PW}" "${SCRIPT_DIR}/.env"; then
  JUDGE_PW="${JUDGE_PW}" awk '
    /^JUDGEDAEMON_PASSWORD=/ { print "JUDGEDAEMON_PASSWORD=" ENVIRON["JUDGE_PW"]; found=1; next }
    { print }
    END { if (!found) print "JUDGEDAEMON_PASSWORD=" ENVIRON["JUDGE_PW"] }
  ' "${SCRIPT_DIR}/.env" > "${SCRIPT_DIR}/.env.new" && mv "${SCRIPT_DIR}/.env.new" "${SCRIPT_DIR}/.env"
fi
echo -e "${GREEN}[✓] Synchronized DOMjudge credentials and updated .env.${NC}"

configure_judges "${SCRIPT_DIR}/.env"
echo -e "${BLUE}[5/5]${NC} Launching ${JUDGE_COUNT_ACTIVE} Judgehost container(s) (pinned to core(s) ${JUDGE_CORES_LABEL} of $(nproc))..."
# shellcheck disable=SC2086
docker compose up -d ${JUDGE_SERVICES}

# Start automated live backup daemon in background if not already running
mkdir -p "${SCRIPT_DIR}/backups"
if ! pgrep -f "auto-backup.sh" >/dev/null 2>&1; then
  nohup "${SCRIPT_DIR}/auto-backup.sh" > "${SCRIPT_DIR}/backups/backup_daemon.log" 2>&1 &
  echo -e "${GREEN}[✓] Live disaster recovery backup daemon started (PID: $!).${NC}"
else
  echo -e "${GREEN}[✓] Live backup daemon is already active.${NC}"
fi

echo -e "${YELLOW}      Awaiting ${JUDGE_COUNT_ACTIVE} judgehost(s) to register with DOMserver...${NC}"
API_JH_COUNT=0
for _ in {1..35}; do
  if [ -n "${ADMIN_PW}" ]; then
    API_JH_COUNT=$(curl -s -u "admin:${ADMIN_PW}" http://127.0.0.1:8080/api/v4/judgehosts 2>/dev/null | grep -o '"hostname":"judgehost-[^"]*"' | wc -l | tr -d '[:space:]' || echo "0")
    if [ "${API_JH_COUNT:-0}" -ge "${JUDGE_COUNT_ACTIVE}" ]; then
      break
    fi
  fi
  sleep 1
done

JH_RUNNING=$(judges_running_count)

# Publish mDNS domain beebattle.local pointing to LAN_IP
DOMAIN_NAME="${CONTEST_DOMAIN:-beebattle.local}"
if command -v avahi-publish-address >/dev/null 2>&1; then
  pkill -f "avahi-publish-address.*${DOMAIN_NAME}" 2>/dev/null || true
  nohup avahi-publish-address -R "${DOMAIN_NAME}" "${LAN_IP}" </dev/null >/dev/null 2>&1 &
fi

echo ""
echo -e "${GREEN}${BOLD}╔══════════════════════════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}${BOLD}║              DOMJUDGE CLUSTER IS LIVE                                ║${NC}"
echo -e "${GREEN}${BOLD}╠══════════════════════════════════════════════════════════════════════╣${NC}"
printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-22s${NC} : ${CYAN}%-43s${NC} ${GREEN}${BOLD}║${NC}\n" "Network Interface"      "${ACTIVE_IFACE:-None} (${IFACE_TYPE})"
printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-22s${NC} : ${CYAN}%-43s${NC} ${GREEN}${BOLD}║${NC}\n" "Contest IP Address"     "${LAN_IP}"
printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-22s${NC} : ${YELLOW}${BOLD}%-43s${NC} ${GREEN}${BOLD}║${NC}\n" "TEAM ACCESS URL"        "http://${DOMAIN_NAME}"
printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-22s${NC} : ${CYAN}%-43s${NC} ${GREEN}${BOLD}║${NC}\n" "Direct IP Fallback"    "http://${LAN_IP}"
printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-22s${NC} : ${CYAN}%-43s${NC} ${GREEN}${BOLD}║${NC}\n" "Public Arena"           "http://${DOMAIN_NAME}/public"
printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-22s${NC} : ${CYAN}%-43s${NC} ${GREEN}${BOLD}║${NC}\n" "Team Portal"            "http://${DOMAIN_NAME}/team"
printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-22s${NC} : ${CYAN}%-43s${NC} ${GREEN}${BOLD}║${NC}\n" "Jury / Admin (Local)"   "http://localhost/jury"
echo -e "${GREEN}${BOLD}╠══════════════════════════════════════════════════════════════════════╣${NC}"
printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-22s${NC} : ${BOLD}%-43s${NC} ${GREEN}${BOLD}║${NC}\n" "Admin Username"         "admin"
printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-22s${NC} : ${YELLOW}%-43s${NC} ${GREEN}${BOLD}║${NC}\n" "Admin Password"         "${ADMIN_PW}"
printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-22s${NC} : ${BOLD}%-43s${NC} ${GREEN}${BOLD}║${NC}\n" "Default Team User"       "demo"
printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-22s${NC} : ${YELLOW}%-43s${NC} ${GREEN}${BOLD}║${NC}\n" "Default Team Password"   "demo"
echo -e "${GREEN}${BOLD}╠══════════════════════════════════════════════════════════════════════╣${NC}"
printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-22s${NC} : ${CYAN}%-43s${NC} ${GREEN}${BOLD}║${NC}\n" "Judgehost containers"   "${JH_RUNNING} / ${JUDGE_COUNT_ACTIVE} running (cores ${JUDGE_CORES_LABEL})"
printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-22s${NC} : ${GREEN}%-43s${NC} ${GREEN}${BOLD}║${NC}\n" "Active in DOMjudge"     "${API_JH_COUNT} daemon(s) registered"
echo -e "${GREEN}${BOLD}╠══════════════════════════════════════════════════════════════════════╣${NC}"
printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-22s${NC} : %-43s ${GREEN}${BOLD}║${NC}\n" "Languages Enabled"     "C, C++, Java, PyPy3, Rust, Go..."
printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-22s${NC} : %-43s ${GREEN}${BOLD}║${NC}\n" "Max Upload / Post Size" "512M (Nginx + PHP-FPM)"
printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-22s${NC} : %-43s ${GREEN}${BOLD}║${NC}\n" "Stop without data loss" "./stop-contest.sh"
printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-22s${NC} : %-43s ${GREEN}${BOLD}║${NC}\n" "Wipe all contest data"  "./nuke-everything.sh"
printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-22s${NC} : %-43s ${GREEN}${BOLD}║${NC}\n" "Polygon converter"     "./.venv/bin/p2d"
echo -e "${GREEN}${BOLD}╠══════════════════════════════════════════════════════════════════════╣${NC}"
if [ "${IFACE_TYPE}" = "Ethernet" ]; then
  echo -e "${GREEN}${BOLD}║                 ETHERNET CONTEST CHECKLIST & PRE-FLIGHT              ║${NC}"
  echo -e "${GREEN}${BOLD}╠══════════════════════════════════════════════════════════════════════╣${NC}"
  printf "${GREEN}${BOLD}║${NC}  ${YELLOW}%-67s${NC} ${GREEN}${BOLD}║${NC}\n" "[*] 1. Switch / Router: All team PCs must be wired to the same LAN"
  printf "${GREEN}${BOLD}║${NC}  ${NC}%-67s${NC} ${GREEN}${BOLD}║${NC}\n" "       (Ensure DHCP or static subnet matching ${LAN_IP})"
  printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-67s${NC} ${GREEN}${BOLD}║${NC}\n" "[*] 2. Contest URL: http://${DOMAIN_NAME} (or http://${LAN_IP})"
  printf "${GREEN}${BOLD}║${NC}  ${NC}%-67s${NC} ${GREEN}${BOLD}║${NC}\n" "[*] 3. Host Firewall: Port 80 & 8080 must accept incoming TCP packets"
else
  echo -e "${GREEN}${BOLD}║                  WI-FI CONTEST CHECKLIST & PRE-FLIGHT                ║${NC}"
  echo -e "${GREEN}${BOLD}╠══════════════════════════════════════════════════════════════════════╣${NC}"
  printf "${GREEN}${BOLD}║${NC}  ${YELLOW}%-67s${NC} ${GREEN}${BOLD}║${NC}\n" "[!] 1. AP / Client Isolation: MUST be DISABLED on the router"
  printf "${GREEN}${BOLD}║${NC}  ${NC}%-67s${NC} ${GREEN}${BOLD}║${NC}\n" "       (Allows team laptops to communicate with host IP)"
  printf "${GREEN}${BOLD}║${NC}  ${NC}%-67s${NC} ${GREEN}${BOLD}║${NC}\n" "[*] 2. Same Network: Teams must connect to this Wi-Fi network"
  printf "${GREEN}${BOLD}║${NC}  ${BOLD}%-67s${NC} ${GREEN}${BOLD}║${NC}\n" "[*] 3. Contest URL: http://${DOMAIN_NAME} (or http://${LAN_IP})"
  printf "${GREEN}${BOLD}║${NC}  ${NC}%-67s${NC} ${GREEN}${BOLD}║${NC}\n" "[*] 4. Host Firewall: Port 80 & 8080 must accept incoming TCP packets"
fi
echo -e "${GREEN}${BOLD}╚══════════════════════════════════════════════════════════════════════╝${NC}"

if command -v qrencode >/dev/null 2>&1; then
  echo ""
  echo -e "${BOLD}${CYAN}  Contestant QR Code (Scan to open http://${DOMAIN_NAME}):${NC}"
  qrencode -t UTF8 "http://${DOMAIN_NAME}" 2>/dev/null || true
fi
echo ""
