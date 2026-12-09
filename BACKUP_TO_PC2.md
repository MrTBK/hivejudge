# Sending backups from PC 1 to PC 2

PC 1 is the main server. PC 2 is the standby: if PC 1 dies, PC 2 imports the newest backup and becomes the server (`pc2-standby-and-judges/takeover-and-become-main-server.sh`).

There are **two backup files**, both overwritten in place, so neither PC ever
accumulates snapshots:

| File | What it is |
|---|---|
| `domjudge_live.sql.gz` | the fresh dump, rewritten every minute |
| `domjudge_live.prev.sql.gz` | the safety copy ("backup of the backup"), an earlier live dump |

The transfer sends both and overwrites PC 2's copies. PC 2 can decline the safety
copy (`PULL_PREV=0`), or PC 1 can keep it to itself (`SYNC_PREV=0`).

There are two ways to copy it. If SSH between the PCs is unreliable (timeouts), use **Option B**.

| | Option A: SSH + rsync | Option B: HTTP pull (no SSH) |
|---|---|---|
| Needs | sshd on PC 2, SSH key, rsync | Port 8081 open on PC 1 |
| PC 1 runs | `sync-backup-to-remote.sh` | `serve-backups.sh` |
| PC 2 runs | nothing | `pull-backups.sh` |

---

## Step 0: PC 1 (main): produce the backup

```bash
cd ~/prog/TBK/domjudge-local
./start-contest.sh              # or the -wifi / -ethernet variant, if not already running
./auto-backup.sh &              # refreshes backups/domjudge_live.sql.gz every minute
ls -l backups/                  # check both files appear, then that the live one's time moves
```

### Two files, overwritten

Dumps are gzip-compressed (about 42 MB becomes about 1 MB) and every cycle rewrites
the same two files, so `backups/` stays at about 2 MB for the whole contest instead
of growing.

| Setting | Default | Meaning |
|---|---|---|
| `BACKUP_INTERVAL` | `60` | Seconds between dumps. |
| `BACKUP_PREV_EVERY` | `600` | Minimum seconds between safety-copy refreshes. `0` refreshes it every cycle. |
| `BACKUP_FILENAME` | `domjudge_live.sql.gz` | Name of the live snapshot (keep it the same on both PCs). |

Change them in `.env` or on the command line:

```bash
BACKUP_INTERVAL=30 ./auto-backup.sh &         # dump every 30 seconds instead
```

Each dump is written to a `.part` file, checked with `gzip -t`, and renamed over the
live file only once complete. A crash or a failed dump therefore keeps both existing
files instead of replacing one with a truncated file.

**How far back the safety copy reaches.** It is refreshed at most every
`BACKUP_PREV_EVERY` seconds, so with one slot the history it gives swings between
one interval (right after a refresh) and about `BACKUP_PREV_EVERY` + one interval
just before the next one — roughly 1 to 11 minutes with the defaults. It covers
"I just broke something and the live dump has already been overwritten"; it is not
a guaranteed ten minutes. Before anything risky, take a copy by hand:

```bash
cp backups/domjudge_live.sql.gz ~/safe_before_change.sql.gz
```

## Step 1: PC 2: get the scripts and configure

Push the latest scripts from PC 1 first:

```bash
git add -A && git commit -m "backup sync" && git push origin test:main
```

Then on PC 2:

```bash
git clone https://github.com/MrTBK/domjudge-local.git     # or: git pull origin main
cd domjudge-local/pc2-standby-and-judges
cp .env.example .env
nano .env
```

In `.env` set:

- `MAIN_SERVER_IP=` the IP of PC 1 (run `hostname -I` on PC 1).
- `JUDGEDAEMON_PASSWORD=` the value from PC 1's `.env`. It changes every time PC 1 runs `start-contest*.sh`.

No git? Copy the folder by USB stick.

---

## Option B: HTTP pull (no SSH, recommended)

```bash
# PC 1:
sudo ufw allow 8081/tcp          # only if ufw is active
cd ~/prog/TBK/domjudge-local
./serve-backups.sh               # leave this terminal open

# PC 2 (another terminal):
cd ~/domjudge-local/pc2-standby-and-judges
./pull-backups.sh
```

PC 2 prints `Received live: domjudge_live.sql.gz` (and the safety copy), then
`Up to date` every minute until PC 1 writes a fresher dump. `PULL_PREV=0 ./pull-backups.sh`
takes only the live dump.

Test the link from PC 2 first:

```bash
curl http://<PC1_IP>:8081/       # should list the .sql.gz files
```

Notes:

- While `serve-backups.sh` runs, anyone on the network can download the dumps. They contain password hashes. Stop it with Ctrl+C when you are done.
- The port can be changed with `BACKUP_HTTP_PORT=...` on both PCs.
- `pull-backups.sh` asks for each file only when PC 1's copy is newer (`If-Modified-Since`), downloads to a temporary file, verifies the gzip, and only then renames it over its own copy. So PC 2 keeps the same two files and a half-copied dump is never used.
- The safety copy only appears after PC 1's second dump; until then PC 2 prints a one-line note and carries on with the live dump.

---

## Option A: SSH + rsync

```bash
# PC 2 (once):
sudo apt install openssh-server rsync
sudo systemctl enable --now ssh
sudo ufw allow 22/tcp            # only if ufw is active
mkdir -p ~/domjudge-local/pc2-standby-and-judges/backups

# PC 1 (once): create a key so no password is asked in the loop
ssh-keygen -t ed25519            # press Enter at each prompt
ssh-copy-id USER@PC2_IP          # asks PC 2's password one time

# PC 1: start the sync
cd ~/prog/TBK/domjudge-local
./sync-backup-to-remote.sh USER@PC2_IP:~/domjudge-local/pc2-standby-and-judges/backups/ &
```

Replace `USER` with PC 2's username. The path after the `:` must be where the repo is on PC 2.

The script checks SSH first and tells you what to fix. A timeout means a wrong IP, a firewall, or PCs on different networks.

It mirrors PC 1's folder with `--delete`, so PC 2 ends up with those two files and
nothing else. If `backups/` on PC 1 has no backup it skips the sync instead of wiping
PC 2. `SYNC_PREV=0 ./sync-backup-to-remote.sh ...` sends only the live dump and
leaves the safety copy on PC 1 (a copy already on PC 2 is left in place: an older
safety copy there is still better than none).

---

## Check that it works

On PC 2:

```bash
ls -l ~/domjudge-local/pc2-standby-and-judges/backups/
```

The live file should appear within about 2 minutes (the backup interval plus the sync
interval) and its timestamp should move forward from then on; the safety copy follows
and moves less often. The names never change, so **the timestamp is the only sign that
the transfer is still alive** — check the time, not the presence of the file.

## If PC 1 dies

On PC 2:

```bash
cd ~/domjudge-local/pc2-standby-and-judges
./takeover-and-become-main-server.sh
```

It stops the remote judges, starts MariaDB, imports the newest snapshot in `backups/`
that is **actually readable** — it tests each candidate with `gzip -t`, newest first, so
a truncated live dump falls back to the safety copy (and then to any older file) instead
of failing the import halfway through — then starts DOMserver and local judgehosts.

## Last resort: USB stick

Copy `backups/domjudge_live.sql.gz` (and, if you want the fallback, `domjudge_live.prev.sql.gz`)
from PC 1 into PC 2's `pc2-standby-and-judges/backups/`.
At about 1 MB per file it fits anywhere. The takeover script reads `.sql.gz` and plain
`.sql` alike, so older uncompressed backups still work.

## Reclaiming space from older snapshots

Earlier versions wrote one timestamped file per dump (`domjudge_live_20261117_123808.sql.gz`,
and before that plain 42 MB `.sql` files). They are no longer written or deleted
automatically; `auto-backup.sh` only prints how many are left. Once
`backups/domjudge_live.sql.gz` is fresh, drop them on both PCs:

```bash
cd ~/prog/TBK/domjudge-local/backups
ls -lt domjudge_live_*.sql*          # look at what is there first
rm domjudge_live_*.sql*              # keeps domjudge_live.sql.gz, which has no timestamp
```

The `backups/` folders are in `.gitignore`, so no snapshot is ever committed.

## Test before contest day

Copying files proves nothing about the takeover. Do one full rehearsal: run the takeover on PC 2 with a copied backup and check that the contest, teams and submissions are there.
