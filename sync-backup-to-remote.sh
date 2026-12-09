#!/usr/bin/env bash
# ==============================================================================
# Continuously push the contest backup from PC 1 to the Secondary PC (Standby
# Node) over SSH/rsync.
#
# auto-backup.sh keeps two files it overwrites in place - the live dump and the
# safety copy (domjudge_live.prev.sql.gz) - so this mirrors those, nothing more:
# PC 2 ends up with the same pair, not a new file every minute.
#
#   SYNC_PREV=0   send only the live dump, leave the safety copy on PC 1
# Usage: ./sync-backup-to-remote.sh user@PC2_IP:/path/to/pc2-standby-and-judges/backups/
#
# Needs: sshd running on PC 2, rsync on both PCs, and an SSH key (no password
# prompt in the loop):   ssh-keygen -t ed25519 ; ssh-copy-id user@PC2_IP
# No SSH possible?  Use ./serve-backups.sh here + pull-backups.sh on PC 2 instead.
# ==============================================================================
set -uo pipefail

REMOTE_TARGET="${1:-}"

if [ -z "$REMOTE_TARGET" ]; then
    echo "Usage: $0 <user@pc2_ip:/path/to/destination_folder>"
    echo "Example: $0 tbk@192.168.1.20:~/domjudge-pc2/backups/"
    exit 1
fi

LOCAL_BACKUP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/backups"
REMOTE_HOST="${REMOTE_TARGET%%:*}"
SSH_CMD="ssh -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new"

# The safety copy goes along by default: it is about 1 MB and it is what saves
# PC 2 if the live dump turns out to be damaged. SYNC_PREV=0 keeps it local.
PREV_FILTER=()
if [ "${SYNC_PREV:-1}" = "0" ]; then
    # Only excluded from sending: a copy already on PC 2 is left alone, since an
    # older safety copy there is still better than none.
    PREV_FILTER=(--exclude='*.prev.*')
fi

command -v rsync >/dev/null || { echo "rsync is not installed (sudo apt install rsync)"; exit 1; }

echo "Checking SSH to ${REMOTE_HOST}..."
if ! $SSH_CMD "$REMOTE_HOST" true; then
    echo "[x] Cannot SSH to ${REMOTE_HOST} without a password."
    echo "    - sshd must run on PC 2:   sudo apt install openssh-server && sudo systemctl enable --now ssh"
    echo "    - install a key from PC 1: ssh-keygen -t ed25519 ; ssh-copy-id ${REMOTE_HOST}"
    echo "    - timeout = wrong IP / firewall (ufw allow 22/tcp) / different network."
    echo "    Or skip SSH: ./serve-backups.sh on PC 1 and pc2-standby-and-judges/pull-backups.sh on PC 2."
    exit 1
fi

if [ "${SYNC_PREV:-1}" = "0" ]; then
    echo "Safety copy (*.prev.*) stays on PC 1 (SYNC_PREV=0)."
else
    echo "Sending the live dump and its safety copy (SYNC_PREV=0 to send only the live one)."
fi
echo "Mirroring $LOCAL_BACKUP_DIR to $REMOTE_TARGET every 60 seconds..."
while true; do
    # --delete so PC 2 holds the same single file and nothing else: without it
    # every older snapshot ever sent would pile up there and fill the disk.
    # Guarded: if the local folder has no backup, skip rather than wipe PC 2.
    COUNT=$(ls -1 "$LOCAL_BACKUP_DIR"/domjudge_live*.sql.gz "$LOCAL_BACKUP_DIR"/domjudge_live*.sql 2>/dev/null | wc -l)
    if [ "${COUNT:-0}" -eq 0 ]; then
        echo "[$(date +'%H:%M:%S')] No backup in ${LOCAL_BACKUP_DIR} yet; not syncing (is auto-backup.sh running?)."
    elif OUT=$(rsync -az --delete --exclude='.*.part' --exclude='*.part' --exclude='*.log' \
                     "${PREV_FILTER[@]}" \
                     -e "$SSH_CMD" "$LOCAL_BACKUP_DIR/" "$REMOTE_TARGET" 2>&1); then
        echo "[$(date +'%H:%M:%S')] Synced ${COUNT} backup file(s) to secondary PC."
    else
        echo "[$(date +'%H:%M:%S')] WARNING: Sync failed: ${OUT}"
    fi
    sleep 60
done
