# Full Guide: running a DOMjudge contest on a local network

From a single laptop and a single modem to several modems and several PCs, with the commands for every step.

**Contents**

1. [Overview and requirements](#1-overview-and-requirements)
2. [Phase 1: first run on one machine (needs Internet)](#2-phase-1-first-run-on-one-machine-needs-internet)
3. [Phase 2: one modem, teams on the LAN](#3-phase-2-one-modem-teams-on-the-lan)
4. [Phase 3: adding a second (or third…) modem](#4-phase-3-adding-a-second-or-third-modem)
5. [Phase 4: adding another PC (extra judges / hot standby)](#5-phase-4-adding-another-pc-extra-judges--hot-standby)
6. [Contest day](#6-contest-day)
7. [Things to know](#7-things-to-know)
8. [Troubleshooting](#8-troubleshooting)
9. [Command cheat sheet](#9-command-cheat-sheet)

Modem-specific detail (menu paths, channel plan, topology rules) is also in [MULTI_MODEM_SETUP.md](MULTI_MODEM_SETUP.md). The modem steps below were written from a working setup with **TOPNET VDSL Router VN020-F6** modems; the PC 2 steps come from the repo's scripts and have **not** been run end to end in that setup (marked where relevant).

---

## 1. Overview and requirements

### What runs where

```
 Teams' laptops/phones ──Wi-Fi──► Modem(s) ──LAN──► PC 1 (main server)
                                     │                 ├─ MariaDB
                                     │                 ├─ DOMserver  (web UI + API, port 8080)
                                     └─LAN──► PC 2     └─ judgehosts (compile + run submissions)
                                              (optional: extra judges, hot standby)
```

- **PC 1** runs everything: database, web server and judgehosts, all in Docker.
- **Modems** only carry traffic. No Internet is needed during the contest.
- **PC 2** (optional) adds judging capacity and can take over as the main server if PC 1 dies.

### PC 1 requirements

| Item | Needed |
|---|---|
| OS | Linux with Docker Engine and the Compose plugin (`docker compose`). The working setup used native Docker (not Docker Desktop) on Linux Mint |
| cgroups | **cgroup v2**: `stat -fc %T /sys/fs/cgroup` must print `cgroup2fs`. The judgehosts run privileged with `cgroup: host` |
| CPU | 4 cores minimum. More cores means more judgehosts (see §2.4) |
| RAM | The database is configured with a 2 GB buffer pool; the working setup had 16 GB |
| Disk | About 10 GB free for the images (the custom judgehost image alone is about 1.6 GB) |
| Internet | Only for Phase 1 (building and pulling images) |
| Ports | TCP 8080 reachable from the team network |

Quick check:

```bash
docker --version && docker compose version
stat -fc %T /sys/fs/cgroup       # expect: cgroup2fs
nproc && free -h && df -h .
ss -ltn | grep ':8080 ' || echo "port 8080 is free"
```

---

## 2. Phase 1: first run on one machine (needs Internet)

Do this on a normal Internet connection, **before** moving to the contest network. The modems have no Internet, and this phase downloads a lot.

### 2.1 Get the code and the config

```bash
git clone <your-repo-url> domjudge-local
cd domjudge-local
cp .env.example .env
```

Edit `.env` and **change the passwords** (see §7.2):

```
MYSQL_ROOT_PASSWORD=...
MYSQL_PASSWORD=...
JUDGEDAEMON_PASSWORD=...        # overwritten automatically by start-contest.sh
CONTAINER_TIMEZONE=Africa/Tunis
DOMJUDGE_ADMIN_PASSWORD=...     # the jury/admin login
```

Optional judge settings (see §2.4):

```
JUDGE_COUNT=4                   # number of judgehosts (default: automatic)
JUDGE_RESERVED_CORES=3          # cores kept free for the OS/web/DB (default: automatic)
```

### 2.2 Build the judgehost image

It adds PyPy3, Rust, Go, Node.js, C# (Mono) and Kotlin on top of the stock image, both in the container and in the judging sandbox. Takes roughly 5 to 15 minutes.

```bash
docker build -t domjudge/judgehost:9.0.1-custom -f Dockerfile.judgehost .
```

If it fails, the last lines of the output say which package download broke. Re-run it; layers already built are cached.

### 2.3 Start the contest

```bash
./start-contest.sh
```

What it does, in order:

1. Starts MariaDB and DOMserver (pulls the images the first time).
2. Waits until the web server and the initial credentials exist.
3. Raises PHP/Nginx upload limits to 512 MB, installs the custom theme and logo, enables the languages (C, C++, Java, PyPy3, Rust, Kotlin, JS, C#, Go) and seeds a contest.
4. Syncs the admin and judgehost passwords between DOMjudge and `.env`.
5. Starts the judgehosts (count and CPU pinning chosen automatically, see below) and waits for them to register.

It ends with a summary box containing the URLs and credentials.

Launcher variants:

| Script | Use when |
|---|---|
| `./start-contest.sh` | Works anywhere; picks the Wi-Fi IP, else any LAN IP, else `127.0.0.1` |
| `./start-contest-wifi.sh` | PC 1 is on Wi-Fi; refuses to start if there is no Wi-Fi IP. Also starts the 5-minute backup daemon |
| `./start-contest-ethernet.sh` | PC 1 is wired; refuses to start if the cable has no IP. Also starts the 5-minute backup daemon |

### 2.4 How many judgehosts get started

[judges.sh](judges.sh) decides this from the machine's core count and writes the CPU pinning into `.env` (`JUDGE_CPUSET_1..8`), which [docker-compose.yml](docker-compose.yml) reads. Defaults:

- Cores kept free for the OS, web server and database: `max(2, cores / 3)`.
- Judgehosts: `min(8, cores - reserved)`, each pinned to its own core.

| Machine cores | Judgehosts | Pinned to cores |
|---|---|---|
| 4 | 2 | 2–3 |
| 8 | 6 | 2–7 |
| 12 | 8 | 4–11 |
| 16 | 8 | 5–12 |

Override with `JUDGE_COUNT` and/or `JUDGE_RESERVED_CORES` in `.env` (then re-run the launcher). Judgehosts should not share cores, because pinned cores keep timings fair and stable. If you set `JUDGE_COUNT` higher than the cores available, the script warns you.

Running the launcher again re-computes the pinning and recreates judgehost containers whose pinning changed. Your contest data is kept (it lives in the `dj-db-data` volume).

### 2.5 Verify

Open `http://localhost:8080/jury` and log in as `admin` with `DOMJUDGE_ADMIN_PASSWORD`.

| Check | Where | Expected |
|---|---|---|
| Judgehosts | Jury → Judgehosts | One green entry per judgehost started |
| Languages | Jury → Languages | The languages you want, enabled for submission |
| Contest | Jury → Contests | A contest with problems, started or startable (“Start now”) |
| End to end | Log in at `http://localhost:8080` as the demo team (`demo` / `demo`), submit a solution | Verdict becomes `CORRECT` within seconds |

Command-line view:

```bash
docker compose ps
docker compose logs --tail 30 dj-judgehost-1
```

### 2.6 Stop, resume, wipe

| Task | Command |
|---|---|
| Stop, keep all data | `./stop-contest.sh` |
| Resume | `./start-contest.sh` |
| Destroy everything, database included | `./nuke-everything.sh` (asks for confirmation) |

Data lives in the Docker volume `dj-db-data`. Containers use `restart: unless-stopped`, so they come back by themselves after a reboot as long as Docker starts at boot.

---

## 3. Phase 2: one modem, teams on the LAN

Goal: teams join the modem's Wi-Fi and open `http://<PC1_IP>:8080`.

### 3.1 Modem settings (VN020-F6 admin panel)

Open `http://192.168.1.1` (the default LAN address). Every change must be saved with the **“enregistrer”** button in the banner at the top, or it is lost on reboot.

| What | Menu | Setting |
|---|---|---|
| Wi-Fi channel | Configuration → WLAN → De base | Channel **1**, **6** or **11** (the only non-overlapping ones on 2.4 GHz). The default, 4, overlaps with both neighbours |
| Wi-Fi security | Configuration → WLAN → Sécurité | **WPA2-AES** only (the default is mixed TKIP+AES, which is slower), with your own password |
| Client isolation | Configuration → WLAN → Avancée | Make sure Wi-Fi clients are **not** isolated from the LAN |
| WPS | Configuration → WLAN → WPS | Disable |
| Fixed IP for PC 1 | Configuration → LAN → DHCP statique | Map PC 1's MAC address (`ip -br link`) to a fixed address, e.g. `192.168.1.10` |

The VN020-F6 is 2.4 GHz only. Its WLAN mode list contains just `AP`: no repeater, no WDS, no client mode.

### 3.2 Connect PC 1

- Prefer **Ethernet** into a `LAN` port of the modem. Judges should not share the Wi-Fi band with the teams. (Never the DSL/WAN port.)
- Disconnect PC 1 from any other network (home/campus Wi-Fi); two active networks confuse the IP detection.
- Check the address: `hostname -I` should show the reserved IP, e.g. `192.168.1.10`. Linux will say “no Internet”; that is expected.

### 3.3 Start and test

```bash
./start-contest-ethernet.sh      # or ./start-contest-wifi.sh, or ./start-contest.sh
```

The images are already on the machine, so no Internet is needed. If the containers are still running from Phase 1, you do not need to restart anything: they talk to each other inside Docker, not through the LAN IP.

Test from a phone on the modem's Wi-Fi: `http://192.168.1.10:8080`.

If a firewall is active on PC 1:

```bash
sudo ufw status
sudo ufw allow 8080/tcp
```

Docker-published ports often bypass `ufw`. If the page does not load and the firewall looks fine, check Wi-Fi client isolation on the modem first.

### 3.4 What to give the teams

- Wi-Fi name and password.
- Contest URL: `http://<PC1_IP>:8080`.
- Their team login (create teams under Jury → Teams, or import them).

---

## 4. Phase 3: adding a second (or third…) modem

Every extra modem becomes a **“dumb” access point** on the same network: same subnet, **no DHCP**, joined to modem 1 by an Ethernet cable. A team on any modem then uses the same URL.

```
 PC 1 (192.168.1.10) ── Modem 1 (192.168.1.1, DHCP on, ch 1)
                              │  cable, LAN ↔ LAN
                         Modem 2 (192.168.1.250, DHCP off, ch 11)
```

A cable is required with the VN020-F6: it cannot bridge over Wi-Fi.

### 4.1 Configure the new modem on its own first

Both modems ship as `192.168.1.1`, so configure the new one **before** connecting it to modem 1.

1. Power it up and connect a laptop to it only (Wi-Fi or cable). Open `http://192.168.1.1`.
2. **Configuration → LAN → LAN**: change the IP to a free address in modem 1's subnet that is **outside modem 1's DHCP pool**, e.g. `192.168.1.250` (next modems: `.249`, `.248`, …). Save.
3. **Configuration → LAN → DHCP**: **disable** the DHCP server. Save.
4. **Configuration → WLAN → De base**: set a channel that does not overlap the others (modem 1 on 1, this one on 11; a third on 6). You may use the same SSID and password as modem 1 so teams can pick whichever is closest.
5. **Sécurité**: WPA2-AES. **Avancée**: clients not isolated. **WPS**: off.
6. Click **“enregistrer”**.

Your laptop no longer gets an address from this modem. To reopen its admin page later, set a static IP such as `192.168.1.99` on the laptop and browse to `http://192.168.1.250`.

### 4.2 Connect and test

1. Cable from a **LAN** port of modem 1 to a **LAN** port of the new modem. **Never WAN/DSL.**
2. A phone on the new modem's Wi-Fi should get a `192.168.1.x` address (given by modem 1 through the cable).
3. From that phone open `http://192.168.1.10:8080`.

### 4.3 Rules for several modems

- **Star, not chain.** Cable each modem to modem 1, or to an unmanaged switch that also connects modem 1 and the PCs. In a chain, one failure drops everything behind it.
- **No loops.** Never plug two ports of the same device together, and never close a ring of cables. These modems have no loop protection; a loop floods the network and takes it all down. Each modem needs exactly **one** path to modem 1.
- **Only one DHCP server** in the whole network (modem 1).
- **About 100 m per cable.** Put an unmanaged switch every 100 m or less on longer runs.
- **Channels 1, 6, 11 only.** With more than three modems in range of each other you must reuse channels, so keep same-channel modems far apart. A 20 MHz channel width is best if the option exists.
- **Capacity** (rule of thumb, not measured): small 2.4 GHz modems handle a few tens of simultaneous clients each before slowing. Validate with `stress_test_50teams.py` (§6.3). For more headroom, dual-band (5 GHz) access points beat extra 2.4 GHz modems.
- Other brands can be mixed in if they can disable DHCP and change their LAN IP.

---

## 5. Phase 4: adding another PC (extra judges / hot standby)

PC 2 can do two jobs, both from [pc2-standby-and-judges/](pc2-standby-and-judges/):

1. **Extra judges**: 4 more judgehosts that pull submissions from PC 1.
2. **Hot standby**: restore the latest database snapshot and become the main server if PC 1 dies.

> These steps follow the repo's scripts. They were not exercised end to end on the modem setup, so test them in advance. See also [PC2_SETUP_GUIDE.txt](PC2_SETUP_GUIDE.txt).

### 5.1 Connect PC 2

Plug PC 2 into any `LAN` port of any modem in the network (Ethernet preferred). It must be on the same subnet as PC 1: from PC 2, `curl -I http://192.168.1.10:8080/` should answer.

### 5.2 Prepare PC 2 (needs Internet, do it beforehand)

```bash
git clone <your-repo-url> domjudge-local && cd domjudge-local
docker build -t domjudge/judgehost:9.0.1-custom -f Dockerfile.judgehost .
cd pc2-standby-and-judges
cp .env.example .env
```

Instead of building again, you can copy PC 1's image to PC 2 over SSH (`./deploy-to-pc2-ssh.sh <PC2_IP> <user>` from PC 1 does this and starts the judges) or via a USB bundle (`./export-to-pc2-package.sh`).

Edit `pc2-standby-and-judges/.env` on PC 2:

| Variable | Value |
|---|---|
| `MAIN_SERVER_IP` | PC 1's reserved IP, e.g. `192.168.1.10` |
| `JUDGEDAEMON_PASSWORD` | **Must equal** PC 1's value. Run `grep JUDGEDAEMON_PASSWORD .env` on PC 1 *after* its first `start-contest.sh` (the script rewrites it) |
| `MYSQL_*`, `DOMJUDGE_ADMIN_PASSWORD` | Same as PC 1 (needed for failover) |

### 5.3 Run PC 2 as extra judges

```bash
cd pc2-standby-and-judges
./start-remote-judges.sh        # checks PC 1 is reachable, then starts the judges
```

Check in the jury: **Judgehosts** should show the new `remote-judge-*` entries in green. Stop with `./stop-remote-judges.sh`.

The remote compose file starts 4 judgehosts with no CPU pinning. If PC 2 has few cores, trim [pc2-standby-and-judges/docker-compose.remote-judge.yml](pc2-standby-and-judges/docker-compose.remote-judge.yml) to fewer judges so they do not compete for CPU.

### 5.4 Hot standby: keep PC 2's backups fresh

On PC 1:

```bash
./auto-backup.sh &       # rewrites ./backups/domjudge_live.sql.gz every minute,
                         # plus a safety copy domjudge_live.prev.sql.gz
                         # (the -wifi / -ethernet launchers start this for you)
./sync-backup-to-remote.sh <user>@<PC2_IP>:~/domjudge-local/pc2-standby-and-judges/backups/ &
```

There are two snapshots, both gzip-compressed (roughly 1 MB instead of 42 MB) and both rewritten in place, so neither PC accumulates files: `backups/domjudge_live.sql.gz` is the fresh dump (every minute by default), and `backups/domjudge_live.prev.sql.gz` is the safety copy — an earlier live dump, refreshed at most every `BACKUP_PREV_EVERY` seconds (600 by default). With one slot the history that copy gives swings between one interval and about `BACKUP_PREV_EVERY` + one interval, so count on "a few minutes", not on a guaranteed ten. Set `BACKUP_INTERVAL`, `BACKUP_PREV_EVERY` (and `BACKUP_FILENAME` for another name) in `.env`. Each dump is written aside, verified with `gzip -t` and renamed into place only once complete, so a failed or interrupted dump keeps both existing files rather than replacing one with a truncated file.

The sync needs SSH access to PC 2 (set up key-based login first) and copies every 60 seconds. It mirrors PC 1's folder with `--delete` so PC 2 holds the same two files, and skips the sync rather than wiping PC 2 if `backups/` has no backup. `SYNC_PREV=0` sends only the live dump; on the pull side, `PULL_PREV=0` takes only the live dump. The HTTP pull below re-downloads a file only when PC 1's version is newer.

**Without SSH** (the usual case when `ssh` times out between the two PCs), serve the folder over HTTP instead:

```bash
./serve-backups.sh                                 # PC 1, port 8081 (ufw allow 8081/tcp)
cd pc2-standby-and-judges && ./pull-backups.sh     # PC 2, pulls every 60 s
```

Last resort: copy `backups/domjudge_live.sql.gz` (and `domjudge_live.prev.sql.gz` if you want the fallback) by hand to PC 2's `pc2-standby-and-judges/backups/`. The full procedure for both options is in [BACKUP_TO_PC2.md](BACKUP_TO_PC2.md).

### 5.5 Emergency failover (PC 1 died)

On PC 2:

```bash
cd pc2-standby-and-judges
./takeover-and-become-main-server.sh
```

It stops the remote judges, starts MariaDB, imports the newest snapshot in `backups/` that is actually readable (each candidate is tested with `gzip -t`, newest first, so a truncated live dump falls back to the safety copy), then starts DOMserver and 2 local judgehosts, and prints the new URL.

- Data loss is at most the snapshot interval (5 minutes) plus the sync delay.
- To avoid teams having to change URL, give PC 2 PC 1's old IP (`192.168.1.10`) once PC 1 is off, or move the DHCP reservation on modem 1 to PC 2's MAC address.
- **Never run both servers at once** on the same IP. If PC 1 comes back, keep it off the network or stop its containers.

---

## 6. Contest day

### 6.1 Checklist

- [ ] Images built, contest tested end to end on a normal connection beforehand
- [ ] Passwords changed from the defaults (§7.2)
- [ ] Each extra modem: unique IP, DHCP off, channel set, saved
- [ ] Cables in **LAN** ports, no loops
- [ ] PC 1 has its reserved IP and is on the contest network only
- [ ] Port 8080 reachable (firewall, client isolation)
- [ ] Jury shows all judgehosts green
- [ ] A phone on **each** modem opens the URL and a test submission is judged
- [ ] Backups running; PC 2 receiving them (if used)
- [ ] Teams, problems and the contest start time reviewed in the jury

### 6.2 Monitoring

```bash
docker compose ps
docker compose logs -f dj-domserver
docker compose logs --tail 50 dj-judgehost-1
ls -l backups/                       # the live file's time should move every BACKUP_INTERVAL
```

Jury pages worth keeping open: Judgehosts, Submissions (a growing “pending” queue means the judges are the bottleneck), and Clarifications.

### 6.3 Load tests (run before the contest, not during)

```bash
./stress_test_50teams.py      # 50 simultaneous teams submitting
./stress_test.py              # parallel submissions across languages, TLE/RTE/CE
./qa_test_suite.py            # functional end-to-end checks
```

These scripts assume a specific database layout (a contest with `cid=3`, the `demo` team, a certain problem set, and the database password in the file itself). On a fresh database they may fail for setup reasons, not real faults; check or adapt them first. The stress tests also clean up the data they create.

---

## 7. Things to know

### 7.1 Network

- Modem admin changes need a save click, and a modem can reset the pending changes if rebooted before that.
- The modem's clock showed 2012 and its DSL link is down. Neither matters for a local contest. The contest times follow **PC 1's clock**, so make sure that is right.
- Some pages may fetch web fonts or scripts from the Internet. On the contest network they will simply fall back to default fonts.
- The generic launcher's IP detection prefers the Wi-Fi interface. If PC 1 is wired but Wi-Fi is also connected somewhere else, use `./start-contest-ethernet.sh`.

### 7.2 Security

- The jury panel is reachable by anyone who can reach port 8080, i.e. every team. Set a **strong** `DOMJUDGE_ADMIN_PASSWORD`; the default shown in the examples is public.
- `.env.example` contains example database passwords. Replace them in `.env`. Do not commit `.env` (it is in `.gitignore`).
- [orchestrator.py](orchestrator.py) contains a hard-coded Polygon API key and secret and a hard-coded database password. Rotate the key and move these out of the file before publishing the repo.
- `demo` / `demo` is a default team account. Remove or change it before the contest.

### 7.3 The project itself

- [start-contest.sh](start-contest.sh) seeds a specific contest (“Manouba Contest”, fixed dates, one problem by internal id) and tries to attach problem id 5. On a fresh database that step may fail silently; set up your real contest in the jury (or via [orchestrator.py](orchestrator.py), which needs Internet and Polygon access, so run it **before** the contest network). Check that your languages are enabled in the jury after the first start.
- [orchestrator.py](orchestrator.py) scrapes Codeforces, builds problem packages, uploads them to DOMjudge and Polygon and test-submits a reference solution. Its contest and problem list is hard-coded at the top of the file.
- `custom-frontend/` is a standalone UI that proxies the DOMjudge API. Nothing in the compose files uses it.
- `backup-team-ui-before/` and `restore-team-ui.sh` roll back the theme to an earlier version.
- Everything except databases is in git; the database is in the `dj-db-data` volume. Back it up (`auto-backup.sh`) and keep a copy outside the PC. `backups/` is git-ignored on purpose: dumps are large and contain password hashes.
- Updating a template: files in [custom-templates/](custom-templates/) are mounted read-only into DOMserver. `pc2-standby-and-judges/custom-templates/` is a copy used for failover; keep the two in sync.

---

## 8. Troubleshooting

| Symptom | Likely cause / fix |
|---|---|
| `start-contest.sh` stops at step 5 with `Requested CPUs are not available` | You are on an old version of the scripts. Pull the latest: judgehost count and pinning now adapt to the core count |
| Fewer judgehosts than expected | By design: `cores - reserved`. Set `JUDGE_COUNT` / `JUDGE_RESERVED_CORES` in `.env` and re-run |
| `docker build` fails | Needs Internet; re-run, read the last error lines |
| Jury shows no judgehosts | `docker compose logs dj-judgehost-1`; check `JUDGEDAEMON_PASSWORD` in `.env` matches the server (re-run the launcher to re-sync) |
| Submissions stay “pending” | No judgehost is green, or all are busy |
| Phone on the new modem gets no address | Cable in WAN/DSL port or not connected to modem 1 |
| Phone gets an address in a different range | The new modem's DHCP is still enabled |
| Network collapses after connecting a modem | Duplicate `192.168.1.1`, or a cable loop |
| Address OK but `:8080` does not load | Wi-Fi client isolation, PC firewall, or wrong IP |
| Works on modem 1 only | LAN-to-LAN cable, isolation setting, or “enregistrer” not clicked on the second modem |
| Teams can no longer reach the server after a reboot | PC 1's IP changed; check the DHCP reservation |
| Remote judges (PC 2) not appearing | Wrong `MAIN_SERVER_IP`, wrong `JUDGEDAEMON_PASSWORD`, or PC 1 unreachable on port 8080 |
| Port 8080 already in use | Another service on the host; `ss -ltnp \| grep 8080` |
| Pages have no custom fonts | Expected without Internet |

---

## 9. Command cheat sheet

```bash
# Setup (online)
cp .env.example .env
docker build -t domjudge/judgehost:9.0.1-custom -f Dockerfile.judgehost .

# Run
./start-contest.sh                  # or -wifi / -ethernet
./stop-contest.sh                   # stop, keep data
./nuke-everything.sh                # wipe all data

# Inspect
docker compose ps
docker compose logs -f dj-domserver
hostname -I
ip -br link                         # MAC address for the DHCP reservation

# Judges
JUDGE_COUNT=4                       # in .env, then re-run the launcher

# Backups and PC 2
./auto-backup.sh &
./sync-backup-to-remote.sh user@PC2_IP:~/domjudge-local/pc2-standby-and-judges/backups/ &
./deploy-to-pc2-ssh.sh PC2_IP user  # push scripts + image to PC 2 and start judges
cd pc2-standby-and-judges
./start-remote-judges.sh            # PC 2: extra judges
./stop-remote-judges.sh
./takeover-and-become-main-server.sh   # PC 2: become the main server
```

| URL | Purpose |
|---|---|
| `http://<PC1_IP>:8080` | Teams and public scoreboard |
| `http://<PC1_IP>:8080/jury` | Jury / admin (user `admin`) |
