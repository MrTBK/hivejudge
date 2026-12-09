#!/usr/bin/env bash
# ==============================================================================
# Setup Demo Contest (2 Problems: Print TBK & Print 0 to 9)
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
echo -e "${BOLD}${BLUE}       DOMjudge - Setup Demo Contest (2 Problems)     ${NC}"
echo -e "${BOLD}${BLUE}======================================================${NC}"

if [ ! -f "${SCRIPT_DIR}/.env" ]; then
  echo -e "${RED}[✗] .env file not found in ${SCRIPT_DIR}.${NC}"
  exit 1
fi

source "${SCRIPT_DIR}/.env"

ADMIN_PW="${DOMJUDGE_ADMIN_PASSWORD:-admin1234}"
MYSQL_PW="${MYSQL_PASSWORD}"
DOMJUDGE_URL="http://127.0.0.1:8080"

DB_CONTAINER="dj-mariadb"
if [ "$(docker inspect -f '{{.State.Status}}' dj-standby-mariadb 2>/dev/null)" = "running" ]; then
  DB_CONTAINER="dj-standby-mariadb"
fi
DOMSERVER_CONTAINER="dj-domserver"
if [ "$(docker inspect -f '{{.State.Status}}' dj-standby-domserver 2>/dev/null)" = "running" ]; then
  DOMSERVER_CONTAINER="dj-standby-domserver"
fi

# 1. Ensure Containers are Running
if [ "$(docker inspect -f '{{.State.Status}}' "${DOMSERVER_CONTAINER}" 2>/dev/null)" != "running" ]; then
  echo -e "${YELLOW}[!] DOMserver container is not running. Starting cluster...${NC}"
  docker compose up -d mariadb domserver
  sleep 4
fi

# 2. Create Active Contest in MariaDB
echo -e "${BLUE}[1/3]${NC} Initializing Demo Contest in database..."
SQL="
START TRANSACTION;
INSERT INTO contest (
    externalid, name, shortname,
    activatetime, starttime, freezetime, endtime, unfreezetime, deactivatetime,
    activatetime_string, starttime_string, freezetime_string, endtime_string, unfreezetime_string, deactivatetime_string,
    enabled, starttime_enabled, process_balloons, public, open_to_all_teams, allow_submit
)
SELECT 'demo', 'Demo Contest', 'demo',
    UNIX_TIMESTAMP() - 60, UNIX_TIMESTAMP(), UNIX_TIMESTAMP() + 14400, UNIX_TIMESTAMP() + 18000, UNIX_TIMESTAMP() + 18000, UNIX_TIMESTAMP() + 86400,
    FROM_UNIXTIME(UNIX_TIMESTAMP() - 60, '%Y-%m-%d %H:%i:%s Africa/Tunis'),
    FROM_UNIXTIME(UNIX_TIMESTAMP(), '%Y-%m-%d %H:%i:%s Africa/Tunis'),
    FROM_UNIXTIME(UNIX_TIMESTAMP() + 14400, '%Y-%m-%d %H:%i:%s Africa/Tunis'),
    FROM_UNIXTIME(UNIX_TIMESTAMP() + 18000, '%Y-%m-%d %H:%i:%s Africa/Tunis'),
    FROM_UNIXTIME(UNIX_TIMESTAMP() + 18000, '%Y-%m-%d %H:%i:%s Africa/Tunis'),
    FROM_UNIXTIME(UNIX_TIMESTAMP() + 86400, '%Y-%m-%d %H:%i:%s Africa/Tunis'),
    1, 1, 1, 1, 1, 1
WHERE NOT EXISTS (SELECT 1 FROM contest WHERE externalid = 'demo' OR shortname = 'demo');

UPDATE contest SET enabled = 1, allow_submit = 1, open_to_all_teams = 1, public = 1,
  activatetime = UNIX_TIMESTAMP() - 60, starttime = UNIX_TIMESTAMP(),
  endtime = UNIX_TIMESTAMP() + 18000, freezetime = UNIX_TIMESTAMP() + 14400
WHERE externalid = 'demo';
COMMIT;
"

if [ -n "${MYSQL_ROOT_PASSWORD:-}" ]; then
  docker exec -i "${DB_CONTAINER}" mariadb -uroot -p"${MYSQL_ROOT_PASSWORD}" domjudge -e "${SQL}"
else
  docker exec -i "${DB_CONTAINER}" mariadb -udomjudge -p"${MYSQL_PW}" domjudge -e "${SQL}"
fi
echo -e "${GREEN}[✓] Demo Contest created and activated (Duration: 5h, Freeze: 4h).${NC}"

# 3. Build Problem ZIP Packages
echo -e "${BLUE}[2/3]${NC} Generating problem packages (Problem A: tbk, Problem B: 0 to 9)..."
python3 -c "
import os, zipfile

def make_zip(src_dir, zip_name):
    with zipfile.ZipFile(zip_name, 'w', zipfile.ZIP_DEFLATED) as z:
        for root, dirs, files in os.walk(src_dir):
            for file in files:
                full_path = os.path.join(root, file)
                rel_path = os.path.relpath(full_path, src_dir)
                z.write(full_path, rel_path)

# Problem A
os.makedirs('demo_problems/A/data/sample', exist_ok=True)
os.makedirs('demo_problems/A/data/secret', exist_ok=True)
os.makedirs('demo_problems/A/problem_statement', exist_ok=True)
os.makedirs('demo_problems/A/submissions/accepted', exist_ok=True)

with open('demo_problems/A/domjudge-problem.ini', 'w') as f:
    f.write('short-name = A\ntimelimit = 1.0\ncolor = #3B82F6\nexternalid = print-tbk\n')
with open('demo_problems/A/problem.yaml', 'w') as f:
    f.write('name: Print TBK\nlimits:\n  memory: 256\n')
with open('demo_problems/A/problem_statement/problem.html', 'w') as f:
    f.write('<h2>Problem A - Print TBK</h2><p>Write a program that prints <code>tbk</code> to standard output.</p><h3>Output</h3><p>Output <code>tbk</code> followed by a newline.</p>')
with open('demo_problems/A/data/sample/1.in', 'w') as f: f.write('')
with open('demo_problems/A/data/sample/1.ans', 'w') as f: f.write('tbk\n')
with open('demo_problems/A/data/secret/1.in', 'w') as f: f.write('')
with open('demo_problems/A/data/secret/1.ans', 'w') as f: f.write('tbk\n')
with open('demo_problems/A/submissions/accepted/sol.py', 'w') as f: f.write('print(\"tbk\")\n')
with open('demo_problems/A/submissions/accepted/sol.cpp', 'w') as f: f.write('#include <iostream>\nint main() { std::cout << \"tbk\\n\"; return 0; }\n')

# Problem B
os.makedirs('demo_problems/B/data/sample', exist_ok=True)
os.makedirs('demo_problems/B/data/secret', exist_ok=True)
os.makedirs('demo_problems/B/problem_statement', exist_ok=True)
os.makedirs('demo_problems/B/submissions/accepted', exist_ok=True)

with open('demo_problems/B/domjudge-problem.ini', 'w') as f:
    f.write('short-name = B\ntimelimit = 1.0\ncolor = #10B981\nexternalid = print-0-to-9\n')
with open('demo_problems/B/problem.yaml', 'w') as f:
    f.write('name: Print 0 to 9\nlimits:\n  memory: 256\n')
with open('demo_problems/B/problem_statement/problem.html', 'w') as f:
    f.write('<h2>Problem B - Print 0 to 9</h2><p>Write a program that prints numbers from 0 to 9 separated by a space.</p><h3>Output</h3><p>Output <code>0 1 2 3 4 5 6 7 8 9</code>.</p>')
with open('demo_problems/B/data/sample/1.in', 'w') as f: f.write('')
with open('demo_problems/B/data/sample/1.ans', 'w') as f: f.write('0 1 2 3 4 5 6 7 8 9\n')
with open('demo_problems/B/data/secret/1.in', 'w') as f: f.write('')
with open('demo_problems/B/data/secret/1.ans', 'w') as f: f.write('0 1 2 3 4 5 6 7 8 9\n')
with open('demo_problems/B/submissions/accepted/sol.py', 'w') as f: f.write('print(\" \".join(str(i) for i in range(10)))\n')
with open('demo_problems/B/submissions/accepted/sol.cpp', 'w') as f: f.write('#include <iostream>\nint main() { for(int i=0;i<10;++i) std::cout << i << (i==9?\"\\n\":\" \"); return 0; }\n')

make_zip('demo_problems/A', 'demo_problems/A.zip')
make_zip('demo_problems/B', 'demo_problems/B.zip')
"

# 4. Upload Problems to Contest via DOMjudge REST API
echo -e "${BLUE}[3/3]${NC} Uploading problem packages to DOMjudge..."
HTTP_A=$(curl -s -o /tmp/resp_a.json -w "%{http_code}" -u "admin:${ADMIN_PW}" \
  -F "zip=@demo_problems/A.zip" "${DOMJUDGE_URL}/api/v4/contests/demo/problems" || echo "000")

if [ "${HTTP_A}" = "200" ]; then
  echo -e "${GREEN}[✓] Problem A (Print TBK) successfully uploaded.${NC}"
else
  echo -e "${YELLOW}[!] Problem A upload returned HTTP ${HTTP_A}: $(cat /tmp/resp_a.json 2>/dev/null || true)${NC}"
fi

HTTP_B=$(curl -s -o /tmp/resp_b.json -w "%{http_code}" -u "admin:${ADMIN_PW}" \
  -F "zip=@demo_problems/B.zip" "${DOMJUDGE_URL}/api/v4/contests/demo/problems" || echo "000")

if [ "${HTTP_B}" = "200" ]; then
  echo -e "${GREEN}[✓] Problem B (Print 0 to 9) successfully uploaded.${NC}"
else
  echo -e "${YELLOW}[!] Problem B upload returned HTTP ${HTTP_B}: $(cat /tmp/resp_b.json 2>/dev/null || true)${NC}"
fi

docker exec -i "${DOMSERVER_CONTAINER}" /opt/domjudge/domserver/webapp/bin/console cache:clear >/dev/null 2>&1 || true

echo ""
echo -e "${GREEN}${BOLD}======================================================${NC}"
echo -e "${GREEN}${BOLD}           DEMO CONTEST IS READY & LIVE               ${NC}"
echo -e "${GREEN}${BOLD}======================================================${NC}"
echo -e "  Contest Name:  ${BOLD}Demo Contest${NC} (ID: demo)"
echo -e "  Public Link:   ${BOLD}${DOMJUDGE_URL}/public${NC}"
echo -e "  Jury Link:     ${BOLD}${DOMJUDGE_URL}/jury${NC}"
echo -e "  Problems:      ${BOLD}A (Print TBK)${NC} | ${BOLD}B (Print 0 to 9)${NC}"
echo -e "  Players:       ${BOLD}player1 .. player30${NC}"
echo ""
