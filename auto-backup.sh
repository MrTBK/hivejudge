#!/usr/bin/env bash
# ==============================================================================
# Automated Live Database Backup Daemon for DOMjudge Contest Day
# Non-blocking single-transaction hot dumps, gzip-compressed.
#
# Two files, never more:
#   backups/domjudge_live.sql.gz        the fresh dump, rewritten every cycle
#   backups/domjudge_live.prev.sql.gz   the safety copy ("backup of the backup")
#
# The safety copy is the live file from an earlier cycle. It is refreshed at most
# every BACKUP_PREV_EVERY seconds instead of every cycle, otherwise at a 60s
# interval it would only ever be one minute behind the live dump and would
# protect against nothing. With one slot the depth of history it gives therefore
# swings between one interval (right after a refresh) and BACKUP_PREV_EVERY plus
# one interval (just before the next one) - about 1 to 11 minutes by default.
#
# Tunables (env or .env):
#   BACKUP_INTERVAL=60             seconds between dumps
#   BACKUP_PREV_EVERY=600          min seconds between safety-copy refreshes (0 = every cycle)
#   BACKUP_DIR=...                 where to write them
#   BACKUP_FILENAME=domjudge_live.sql.gz   name of the live snapshot
#
# A dump is written to a .part file, verified, and only then renamed over the
# live file. A crash or a failed dump therefore leaves both existing files
# untouched instead of replacing them with a truncated one.
# ==============================================================================
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# Remembered before sourcing .env, which assigns unconditionally: a value given
# on the command line (BACKUP_INTERVAL=30 ./auto-backup.sh) must win over .env.
CLI_DIR="${BACKUP_DIR:-}"
CLI_INTERVAL="${BACKUP_INTERVAL:-}"
CLI_NAME="${BACKUP_FILENAME:-}"
CLI_PREV_EVERY="${BACKUP_PREV_EVERY:-}"

if [ -f "$SCRIPT_DIR/.env" ]; then
    source "$SCRIPT_DIR/.env"
fi

BACKUP_DIR="${CLI_DIR:-${BACKUP_DIR:-$SCRIPT_DIR/backups}}"
ROOT_PWD="${MYSQL_ROOT_PASSWORD:-dj_root_sec_9971bc391f42}"
INTERVAL_SECONDS="${CLI_INTERVAL:-${BACKUP_INTERVAL:-60}}"
BACKUP_NAME="${CLI_NAME:-${BACKUP_FILENAME:-domjudge_live.sql.gz}}"
PREV_EVERY="${CLI_PREV_EVERY:-${BACKUP_PREV_EVERY:-600}}"

mkdir -p "$BACKUP_DIR"

# domjudge_live.sql.gz -> domjudge_live.prev.sql.gz (whatever BACKUP_FILENAME is)
PREV_NAME="${BACKUP_NAME%%.*}.prev.${BACKUP_NAME#*.}"
BACKUP_FILE="$BACKUP_DIR/$BACKUP_NAME"
PREV_FILE="$BACKUP_DIR/$PREV_NAME"
PART_FILE="${BACKUP_FILE}.part"
PREV_PART="${PREV_FILE}.part"

echo "=========================================================================="
echo "  DOMjudge Contest Live Backup Daemon Running"
echo "  Live snapshot  : $BACKUP_FILE"
echo "  Safety copy    : $PREV_FILE (refreshed at most every ${PREV_EVERY}s)"
echo "  Frequency      : every ${INTERVAL_SECONDS}s (non-blocking hot snapshots)"
echo "  Retention      : these two files only, overwritten in place"
echo "=========================================================================="

# Older versions wrote one timestamped file per dump. Point them out once; they
# are not deleted automatically because they may be the only copy of past data.
LEGACY_COUNT=$(ls -1 "$BACKUP_DIR"/domjudge_live_*.sql.gz "$BACKUP_DIR"/domjudge_live_*.sql 2>/dev/null | wc -l)
if [ "${LEGACY_COUNT:-0}" -gt 0 ]; then
    echo "  Note: ${LEGACY_COUNT} old timestamped snapshot(s) still in $BACKUP_DIR."
    echo "        They are no longer written to or rotated; delete them when you"
    echo "        no longer need them:  rm $BACKUP_DIR/domjudge_live_*.sql*"
    echo "=========================================================================="
fi

while true; do
    DB_CONTAINER=""
    if [ "$(docker inspect -f '{{.State.Status}}' dj-mariadb 2>/dev/null)" = "running" ]; then
        DB_CONTAINER="dj-mariadb"
    elif [ "$(docker inspect -f '{{.State.Status}}' dj-standby-mariadb 2>/dev/null)" = "running" ]; then
        DB_CONTAINER="dj-standby-mariadb"
    fi

    # pipefail matters: without it only gzip's status would be checked.
    if [ -n "$DB_CONTAINER" ] && docker exec -i "$DB_CONTAINER" mariadb-dump -uroot -p"$ROOT_PWD" \
           --single-transaction --quick domjudge 2>/dev/null | gzip -c > "$PART_FILE" \
       && [ -s "$PART_FILE" ] && gzip -t "$PART_FILE" 2>/dev/null; then

        # Age the current live file into the safety copy, but not on every cycle:
        # refreshing it each minute would leave it one minute behind the live
        # dump, which protects against nothing.
        PREV_NOTE=""
        if [ -s "$BACKUP_FILE" ]; then
            PREV_AGE=$(( $(date +%s) - $(stat -c %Y "$PREV_FILE" 2>/dev/null || echo 0) ))
            if [ "$PREV_AGE" -ge "$PREV_EVERY" ]; then
                # cp, not mv: the live file must never be missing, even briefly,
                # for a sync or an HTTP pull running at this instant.
                if cp -p "$BACKUP_FILE" "$PREV_PART" 2>/dev/null; then
                    mv -f "$PREV_PART" "$PREV_FILE"
                    PREV_NOTE=" | safety copy refreshed"
                else
                    rm -f "$PREV_PART"
                    PREV_NOTE=" | WARNING: safety copy not updated"
                fi
            fi
        fi

        mv -f "$PART_FILE" "$BACKUP_FILE"
        FILE_SIZE=$(du -h "$BACKUP_FILE" | cut -f1)
        echo "[$(date +"%H:%M:%S")] Backup OK: ${BACKUP_NAME} ($FILE_SIZE)${PREV_NOTE}"
    else
        rm -f "$PART_FILE"
        echo "[$(date +"%H:%M:%S")] WARNING: Backup failed! Check if mariadb container is running."
        [ -s "$BACKUP_FILE" ] && echo "           Kept: ${BACKUP_NAME}$([ -s "$PREV_FILE" ] && echo " and ${PREV_NAME}")"
    fi

    sleep "$INTERVAL_SECONDS"
done
