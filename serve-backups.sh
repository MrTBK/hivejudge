#!/usr/bin/env bash
# ==============================================================================
# SSH-free alternative: expose ./backups over HTTP so PC 2 can pull it
# (pc2-standby-and-judges/pull-backups.sh). Run on PC 1 during the contest.
# NOTE: dumps contain the whole DB (password hashes). Anyone on the LAN can read
# them while this runs; stop it with Ctrl+C when done. Allow the port if ufw is on:
#   sudo ufw allow 8081/tcp
# ==============================================================================
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
PORT="${BACKUP_HTTP_PORT:-8081}"
mkdir -p backups
echo "Serving $(pwd)/backups on http://0.0.0.0:${PORT}/  (Ctrl+C to stop)"
exec python3 -m http.server "${PORT}" --bind 0.0.0.0 --directory backups
