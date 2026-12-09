# ⚡ DOMjudge Local Orchestrator & Multi-Node Cluster

Production-grade, resilient local DOMjudge environment tailored for competitive programming contests. Includes multi-machine judging over LAN and 1-click disaster recovery standby server.

---

## 🚀 Quick Start (Main Server - PC 1)

1. **Configure Environment:**
   ```bash
   cp .env.example .env
   ```
2. **Start Contest:**
   ```bash
   ./start-contest.sh
   # Or for specific network: ./start-contest-wifi.sh | ./start-contest-ethernet.sh
   ```
3. **Access DOMjudge:**
   - Public / Teams: `http://<YOUR_IP>:8080`
   - Jury / Admin: `http://<YOUR_IP>:8080/jury` (User: `admin` / Password in `.env`)

---

## 🖥️ Using a 2nd PC as Extra Judges & Hot Standby Backup

You can connect a friend's PC on the same Wi-Fi / Ethernet LAN to:
1. **Parallelize Submissions:** Add 4+ judgehosts running on PC 2 directly connected to Main DOMserver.
2. **Disaster Recovery:** If PC 1 goes down, PC 2 can restore the latest snapshot and become the main server in ~20 seconds.

👉 **A complete plain-text guide is available in [PC2_SETUP_GUIDE.txt](file:///home/tbk/Projects/domjudge-local/PC2_SETUP_GUIDE.txt).**

### Quick Steps for PC 2:

```bash
# 1. Clone repository on PC 2
git clone https://github.com/MrTBK/<repo-name>.git
cd <repo-name>

# 2. Build multi-compiler judgehost image
docker build -t domjudge/judgehost:9.0.1-custom -f Dockerfile.judgehost .

# 3. Configure connection to PC 1
cd pc2-standby-and-judges
cp .env.example .env
# Set MAIN_SERVER_IP=<PC1_IP> and check passwords
```

#### To run PC 2 as Extra Judges:
```bash
./start-remote-judges.sh
```

#### In case PC 1 goes down (Emergency Failover):
```bash
./takeover-and-become-main-server.sh
```

---

## 🏆 Award Ceremony (ICPC Resolver)

After a contest ends, replay the frozen scoreboard with suspense, rank climbs and
a champion reveal. It reads the real standings from DOMjudge, so the same command
works for any contest:

```bash
./launch-presentation.sh                  # the contest that most recently finished
./launch-presentation.sh finals --top 12  # a specific contest, top 12 teams only
./launch-presentation.sh --list           # which contests exist?
./launch-presentation.sh --demo           # sample board, no DOMjudge needed
```

It picks the contest, pulls the standings, serves the page and opens a browser.
Teams, problems, colours, the freeze window and the penalty constant all come
from the contest itself — nothing is hard-coded.

| Key | Action |
|---|---|
| `Space` / `→` / click | Next beat: spotlight the pending cell, then reveal it |
| `A` | Auto-play |
| `M` | Mute |
| `F` | Fullscreen |
| `R` | Reset to the frozen board (re-reads the synced data) |

Re-fetch mid-ceremony without restarting the server: run `./sync-contest.sh`, then press `R`.

> **Reads only.** The ceremony issues `GET` requests against the DOMjudge API and
> touches nothing else — safe to run while a contest is live. If DOMjudge is
> unreachable it falls back to the last export, or to a sample board clearly
> marked **SAMPLE DATA** on screen so demo numbers are never mistaken for results.

The board sizes itself to the contest: it fits up to ~50 teams and any number of
problems. Past that it says so on screen and suggests `--top N`.

👉 **Full presenter guide — options, cell legend, what to check before going on
stage, troubleshooting: [PRESENTATION_GUIDE.md](PRESENTATION_GUIDE.md).**

---

## 🛡️ Backup & High Availability

- **Automated Hot Backup Daemon:**
  ```bash
  ./auto-backup.sh &
  ```
  Produces a non-blocking transactional SQL dump **every minute**, gzip-compressed
  (about 1 MB instead of 42 MB), into two files that are overwritten in place:

  | File | What it is |
  |---|---|
  | `backups/domjudge_live.sql.gz` | the fresh dump, rewritten every cycle |
  | `backups/domjudge_live.prev.sql.gz` | the safety copy: an earlier live dump, refreshed at most every `BACKUP_PREV_EVERY` seconds (600 by default) |

  So the folder stays at two files for the whole contest. Each dump is written
  aside, verified (`gzip -t`), and only then renamed into place, so a failed or
  interrupted dump leaves both existing files untouched. Tune `BACKUP_INTERVAL`
  and `BACKUP_PREV_EVERY` in `.env`.

- **Continuous Remote Backup Sync to PC 2** (needs SSH to PC 2):
  ```bash
  ./sync-backup-to-remote.sh <user>@<PC2_IP>:~/path/to/pc2-standby-and-judges/backups/ &
  ```

- **No SSH?** PC 1 serves `backups/` over HTTP and PC 2 pulls from it:
  ```bash
  ./serve-backups.sh                              # on PC 1 (port 8081)
  cd pc2-standby-and-judges && ./pull-backups.sh  # on PC 2
  ```

  Both transfers carry those two files and overwrite PC 2's copies, so PC 2 holds
  the same pair, re-sent only when PC 1's version is newer. To leave the safety
  copy on PC 1: `SYNC_PREV=0` for the push, `PULL_PREV=0` for the pull.

  On failover, `takeover-and-become-main-server.sh` imports the newest snapshot
  that is actually readable, so a truncated live dump falls back to the safety
  copy instead of failing the import halfway through.

  Full procedure, both options: [BACKUP_TO_PC2.md](BACKUP_TO_PC2.md).

---

## 🔑 Judgehost Credentials (PC 2 getting HTTP 401)

PC 2's remote judges authenticate as the `judgehost` user against PC 1's DOMserver.
`JUDGEDAEMON_PASSWORD` in PC 1's `.env` is the source of truth; `start-contest*.sh` forces
the database to match it, and `deploy-to-pc2-ssh.sh` pushes it to PC 2 along with
`MAIN_SERVER_IP`:

```bash
./start-contest.sh                          # on PC 1, first
./deploy-to-pc2-ssh.sh <PC2_IP> <PC2_USER>  # then push password + IP and start PC 2's judges
```

Full procedure, failover direction and 401 troubleshooting:
[JUDGE_PASSWORD_SYNC.md](JUDGE_PASSWORD_SYNC.md).
