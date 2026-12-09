#!/usr/bin/env bash
# ==============================================================================
# On PC 2: pull the DB backup from PC 1 every 60 s (no SSH needed).
# PC 1 must run ./serve-backups.sh. Uses MAIN_SERVER_IP from .env.
#
# PC 1 keeps two files it overwrites in place, so this keeps the same two here:
#   domjudge_live.sql.gz        the fresh dump
#   domjudge_live.prev.sql.gz   PC 1's safety copy, ~10 min older
# Each is re-downloaded only when PC 1's copy is newer (If-Modified-Since) and
# overwrites the local one, so nothing ever accumulates.
#
#   PULL_PREV=0                            take only the live dump
#   BACKUP_FILENAME=domjudge_live.sql.gz   must match PC 1
#   BACKUP_HTTP_PORT=8081
# ==============================================================================
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
# Remembered before sourcing .env, which assigns unconditionally: a value given
# on the command line (PULL_PREV=0 ./pull-backups.sh) must win over .env.
CLI_PORT="${BACKUP_HTTP_PORT:-}"
CLI_NAME="${BACKUP_FILENAME:-}"
CLI_PREV="${PULL_PREV:-}"

[ -f .env ] && source .env
PORT="${CLI_PORT:-${BACKUP_HTTP_PORT:-8081}}"
NAME="${CLI_NAME:-${BACKUP_FILENAME:-domjudge_live.sql.gz}}"
PREV_NAME="${NAME%%.*}.prev.${NAME#*.}"
WANT_PREV="${CLI_PREV:-${PULL_PREV:-1}}"
URL="http://${MAIN_SERVER_IP:?set MAIN_SERVER_IP in .env}:${PORT}"
mkdir -p backups

# A .gz that did not arrive whole must never replace a good backup.
# $1 = downloaded temp file, $2 = the name it will get (the temp file always ends
# in .part, so the extension has to be read from the final name, not from $1).
valid_download() {
    [ -s "$1" ] || return 1
    case "$2" in
        *.gz) gzip -t "$1" 2>/dev/null ;;
        *)    return 0 ;;
    esac
}

# Fetch one fixed-name file. Returns 1 only if PC 1 could not be reached or does
# not have that file, so the caller can fall back or warn.
fetch_one() {
    local name="$1" label="$2" dest tmp cond=()
    dest="backups/$name"
    tmp="backups/.$name.part"
    # -z asks for the file only if PC 1's copy is newer than ours,
    # -R stamps our copy with PC 1's time so the next comparison is right.
    [ -s "$dest" ] && cond=(-z "$dest")
    rm -f "$tmp"

    if ! curl -fs -R --connect-timeout 5 "${cond[@]}" -o "$tmp" "${URL}/${name}"; then
        rm -f "$tmp"
        return 1
    fi
    if [ ! -s "$tmp" ]; then
        rm -f "$tmp"                     # 304 Not Modified: nothing new
        echo "[$(date +%H:%M:%S)] Up to date ($label: $name)"
    elif valid_download "$tmp" "$name"; then
        mv -f "$tmp" "$dest"             # atomic: takeover never sees a half file
        echo "[$(date +%H:%M:%S)] Received $label: $name ($(du -h "$dest" | cut -f1))"
    else
        rm -f "$tmp"
        echo "[$(date +%H:%M:%S)] WARNING: incomplete download, keeping previous $name"
    fi
    return 0
}

# Fallback for a PC 1 still on the old timestamped naming, or for a dump copied
# in by hand: grab the newest listed snapshot instead.
pull_legacy() {
    local latest
    latest=$(curl -fs --connect-timeout 5 "${URL}/" \
             | grep -o 'domjudge_live_[0-9_]*\.sql\(\.gz\)\?' | sort -u | tail -n1 || true)
    [ -n "$latest" ] || return 1
    if [ -s "backups/$latest" ]; then
        echo "[$(date +%H:%M:%S)] Up to date ($latest)"
        return 0
    fi
    rm -f "backups/.$latest.part"
    if curl -fs -R --connect-timeout 5 -o "backups/.$latest.part" "${URL}/${latest}" \
       && valid_download "backups/.$latest.part" "$latest"; then
        mv -f "backups/.$latest.part" "backups/$latest"
        echo "[$(date +%H:%M:%S)] Downloaded $latest ($(du -h "backups/$latest" | cut -f1))"
    else
        rm -f "backups/.$latest.part"
        echo "[$(date +%H:%M:%S)] WARNING: download of $latest failed"
    fi
    return 0
}

if [ "$WANT_PREV" = "0" ]; then
    echo "Pulling ${NAME} from ${URL}/ into $(pwd)/backups every 60 s (live dump only, Ctrl+C to stop)"
else
    echo "Pulling ${NAME} + ${PREV_NAME} from ${URL}/ into $(pwd)/backups every 60 s (PULL_PREV=0 for the live dump only, Ctrl+C to stop)"
fi

while true; do
    if fetch_one "$NAME" "live"; then
        # The safety copy only appears after PC 1's second dump, and it is not
        # worth a warning: the live dump is what matters for a takeover.
        if [ "$WANT_PREV" != "0" ] && ! fetch_one "$PREV_NAME" "safety copy"; then
            echo "[$(date +%H:%M:%S)] Note: PC 1 has no ${PREV_NAME} yet."
        fi
    elif ! pull_legacy; then
        echo "[$(date +%H:%M:%S)] WARNING: cannot fetch ${URL}/${NAME} (is serve-backups.sh running on PC 1? firewall port ${PORT}?)"
    fi
    sleep 60
done
