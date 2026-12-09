# Full server guide: HiveJudge local DOMjudge cluster

Complete reference for installing, configuring, networking, scaling, backing up, and running this DOMjudge cluster.

## Contents

1. [Architecture and repository layout](#1-architecture-and-repository-layout)
2. [Host requirements and pre-flight checks](#2-host-requirements-and-pre-flight-checks)
3. [Environment and configuration reference](#3-environment-and-configuration-reference)
4. [Main server (PC 1): build, start, stop, reset](#4-main-server-pc-1-build-start-stop-reset)
5. [Contest setup, teams, UI theme, and testing](#5-contest-setup-teams-ui-theme-and-testing)
6. [Local network and multi-modem setup](#6-local-network-and-multi-modem-setup)
7. [Second PC (PC 2): remote judges, backups, password sync, failover](#7-second-pc-pc-2-remote-judges-backups-password-sync-failover)
8. [Award ceremony (ICPC Resolver)](#8-award-ceremony-icpc-resolver)
9. [Contest-day checklist and troubleshooting](#9-contest-day-checklist-and-troubleshooting)

## 1. Architecture and repository layout

### Topology

```text
Teams (laptops / phones) --Wi-Fi or LAN--> Modem(s) / Switch --LAN--> PC 1 (Main Server)
                                                 |                      |-- dj-mariadb (MariaDB 11.4, volume dj-db-data)
                                                 |                      |-- dj-domserver (DOMjudge 9.0.1, ports 80 & 8080)
                                                 |                      '-- dj-judgehost-1..8 (CPU-pinned sandboxes)
                                                 |
                                                 '--LAN--> PC 2 (Optional)
                                                             |-- Normal mode: dj-remote-judge-1..8 -> PC 1 :8080
                                                             '-- Failover mode: dj-standby-mariadb + dj-standby-domserver + 4 judges
```

PC 1 runs the database, web UI/API, and primary judgehosts in Docker. Modems and switches carry LAN traffic only; no Internet is needed after images are built and pulled. PC 2 is optional and runs either remote judgehosts against PC 1 or a hot-standby server from synced database dumps.

### Docker stacks and isolation

| Stack | Compose file | Project / Network | Subnet | Volume |
|---|---|---|---|---|
| Main server (PC 1) | `docker-compose.yml` | `domjudge-net` | `10.200.0.0/16` (gw `10.200.0.1`) | `dj-db-data` |
| Remote judges (PC 2) | `pc2-standby-and-judges/docker-compose.remote-judge.yml` | Default project | Default bridge | None |
| Hot standby (PC 2) | `pc2-standby-and-judges/docker-compose.standby.yml` | `dj-standby` / `domjudge-standby-net` | `10.201.0.0/16` (gw `10.201.0.1`) | `dj-standby-db-data` |

The Docker bridge subnets (`10.200.0.0/16` and `10.201.0.0/16`) are pinned so they never collide with common `172.16.0.0/12` or `192.168.0.0/16` LAN ranges. Container names and volumes on `dj-standby` are distinct from the main stack so both stacks can exist on the same machine during failover drills.

### Ports used

| Port | Protocol | Service | Who needs access |
|---|---|---|---|
| `80` | TCP | DOMserver HTTP (`0.0.0.0:80->80`) | Teams, jury, mDNS URL `http://<CONTEST_DOMAIN>` |
| `8080` | TCP | DOMserver HTTP (`0.0.0.0:8080->80`) | Teams fallback, PC 2 remote judges, scripts |
| `8081` | TCP | `serve-backups.sh` HTTP server (configurable) | PC 2 `pull-backups.sh` |
| `3000` | TCP | `launch-presentation.sh` HTTP server (configurable) | Presenter browser (`localhost:3000`) |
| `22` | TCP | SSH / rsync (optional) | `deploy-to-pc2-ssh.sh`, `sync-backup-to-remote.sh` |
| `5353` | UDP | mDNS / Avahi (`beebattle.local` or `CONTEST_DOMAIN`) | LAN devices resolving `.local` |

### Repository map

| Path | Role |
|---|---|
| `docker-compose.yml`, `Dockerfile.judgehost` | Main server stack and multi-compiler judgehost image definition |
| `.env`, `.env.example` | Main server credentials, CPU pinning, domain, backup settings |
| `start-contest.sh`, `start-contest-ethernet.sh`, `judges.sh` | Main server launchers and automatic CPU-core judgehost sizing |
| `stop-contest.sh`, `nuke-everything.sh` | Stop containers cleanly (keep DB) or destroy containers and `dj-db-data` |
| `apply-reset.sh`, `reset-cluster.sql` | Purge contests and teams while keeping `admin`, `tbk`, `judgehost`, `spectator` |
| `setup-demo-contest.sh`, `demo_problems/` | Create demo contest (`demo`) and upload problems A (`Print TBK`) and B (`Print 0 to 9`) |
| `add-players.sh`, `add-players.sql` | Create 30 team/user accounts (`player1` through `player30`) |
| `custom-templates/` | Custom Twig templates, `hive-theme.css`, logos, and favicons |
| `auto-backup.sh`, `serve-backups.sh`, `sync-backup-to-remote.sh` | 1-minute hot backup daemon and HTTP/SSH distribution to PC 2 |
| `deploy-to-pc2-ssh.sh`, `export-to-pc2-package.sh`, `setup-pc2.sh` | Deploy PC 2 over SSH, offline USB archive, or local script |
| `pc2-standby-and-judges/` | Standalone directory with remote judge, backup pull, and failover scripts |
| `launch-presentation.sh`, `sync-contest.sh`, `sync-contest.py`, `presentation/` | Read-only ICPC Resolver award ceremony |
| `qa_test_suite.py`, `orchestrator.py` | Functional QA suite (stdlib) and Codeforces/Polygon problem scraper |

## 2. Host requirements and pre-flight checks

### Hardware and OS requirements (PC 1)

| Requirement | Minimum / Recommended | Notes |
|---|---|---|
| OS | Linux with native Docker Engine and Docker Compose plugin (`docker compose`) | Avoid Docker Desktop VMs because cgroup v2 host sharing is required |
| Cgroups | cgroup v2 (`cgroup2fs`) | Judgehosts run with `privileged: true`, `cgroup: host`, and `/sys/fs/cgroup:/sys/fs/cgroup:rw` |
| CPU | 4 cores minimum; 8 to 16 cores recommended | Cores are divided between OS/DB/web and 1-to-1 pinned judgehosts |
| RAM | 8 GB minimum; 16 GB recommended | MariaDB sets `--innodb-buffer-pool-size=2G` and `--max-connections=1000` |
| Disk | 10 GB free minimum | `domjudge/judgehost:9.0.1-custom` alone is roughly 1.6 GB |
| Network tools (optional) | `avahi-daemon` (`avahi-publish-address`), `qrencode` | Required only for `.local` mDNS broadcasting and terminal QR codes |
| Internet | Needed only during initial build and image pull | Offline during the contest |

### Pre-flight verification commands

Run these on PC 1 before building:

```bash
docker --version && docker compose version
stat -fc %T /sys/fs/cgroup       # must output: cgroup2fs
nproc && free -h && df -h .
ss -ltn | grep -E ':(80|8080) ' || echo "ports 80 and 8080 are free"
command -v avahi-publish-address && echo "mDNS ready" || echo "no avahi-publish-address (IP fallback still works)"
```

If `ufw` is active on PC 1, open the required LAN ports before teams or PC 2 connect:

```bash
sudo ufw status
sudo ufw allow 80/tcp
sudo ufw allow 8080/tcp
sudo ufw allow 8081/tcp   # only needed when running serve-backups.sh
```

Note that Docker-published ports (`80`, `8080`) often bypass `ufw` rules via iptables, whereas host-level services like `serve-backups.sh` (port `8081`) and `ssh` (port `22`) are filtered by `ufw`.

## 3. Environment and configuration reference

### Main server (`.env`)

Copy `.env.example` to `.env` if needed (`cp .env.example .env`). Note that `.env` is currently tracked in git in this repository; change all default passwords before a real contest and do not push private contest credentials to a public fork.

| Variable | Default | Used by | Meaning |
|---|---|---|---|
| `MYSQL_ROOT_PASSWORD` | `dj_root_sec_9971bc391f42` | Compose, `auto-backup.sh`, `apply-reset.sh`, `setup-demo-contest.sh`, `add-players.sh` | MariaDB `root` password |
| `MYSQL_PASSWORD` | `dj_user_sec_6682de108e45` | Compose, `start-contest*.sh`, `apply-reset.sh` | MariaDB `domjudge` user password |
| `JUDGEDAEMON_PASSWORD` | Set on first start | Compose, `start-contest*.sh`, `deploy-to-pc2-ssh.sh` | Password for DOMjudge `judgehost` API account; `.env` is the source of truth |
| `CONTAINER_TIMEZONE` | `Africa/Tunis` | Compose | Container timezone for DOMjudge and judgehosts |
| `FRONTEND_PORT` | `3002` | Informational only | Unused by `docker-compose.yml` (DOMserver binds `80` and `8080`) |
| `DOMJUDGE_ADMIN_PASSWORD` | `admin1234` | `start-contest*.sh`, `apply-reset.sh`, `setup-demo-contest.sh`, `launch-presentation.sh`, `sync-contest.sh` | Password forced onto the DOMjudge `admin` user |
| `JUDGE_COUNT` | Auto | `judges.sh` | Override number of local judgehosts (`1` to `8`) |
| `JUDGE_RESERVED_CORES` | Auto | `judges.sh` | Override CPU cores kept free for OS and database/web |
| `JUDGE_CPUSET_1..8` | Written by `judges.sh` | `docker-compose.yml` | Core ID pinned to each `dj-judgehost-N` (empty string means unpinned) |
| `CONTEST_DOMAIN` | `beebattle.local` | `start-contest*.sh`, `stop-contest.sh` | Local mDNS hostname broadcast via `avahi-publish-address` |
| `BACKUP_INTERVAL` | `60` | `auto-backup.sh` | Seconds between MariaDB dumps |
| `BACKUP_PREV_EVERY` | `600` | `auto-backup.sh` | Minimum seconds between refreshes of `domjudge_live.prev.sql.gz` (`0` = every cycle) |
| `BACKUP_FILENAME` | `domjudge_live.sql.gz` | `auto-backup.sh` | Live snapshot filename inside `backups/` |
| `BACKUP_HTTP_PORT` | `8081` | `serve-backups.sh` | Port for HTTP backup server |
| `DOMJUDGE_URL` | `http://localhost:8080` | `launch-presentation.sh`, `sync-contest.sh` | Target DOMjudge base URL for award ceremony sync |
| `DOMJUDGE_ADMIN_USER` | `admin` | `launch-presentation.sh`, `sync-contest.sh` | Username for resolver API reads |
| `PRESENTATION_PORT` | `3000` | `launch-presentation.sh` | Port for resolver web UI |
| `PRESENTATION_TOP` | `0` | `launch-presentation.sh` | Limit resolver to top N teams (`0` = all) |

### Second PC (`pc2-standby-and-judges/.env`)

Create from `pc2-standby-and-judges/.env.example` or let `deploy-to-pc2-ssh.sh` copy it.

| Variable | Default | Used by | Meaning |
|---|---|---|---|
| `MAIN_SERVER_IP` | `192.168.1.12` / `192.168.1.50` | `docker-compose.remote-judge.yml`, `start-remote-judges.sh`, `pull-backups.sh` | LAN IP of PC 1 |
| `MYSQL_ROOT_PASSWORD` | Must match PC 1 | `docker-compose.standby.yml`, `takeover-and-become-main-server.sh` | Needed if PC 2 promotes to main server |
| `MYSQL_PASSWORD` | Must match PC 1 | `docker-compose.standby.yml`, `takeover-and-become-main-server.sh` | Needed if PC 2 promotes to main server |
| `JUDGEDAEMON_PASSWORD` | Must match PC 1 | `docker-compose.remote-judge.yml`, `docker-compose.standby.yml`, `start-remote-judges.sh` | Authenticates remote and standby judges |
| `CONTAINER_TIMEZONE` | `Africa/Tunis` | Both PC 2 compose files | Container timezone |
| `DOMJUDGE_ADMIN_PASSWORD` | Must match PC 1 | `takeover-and-become-main-server.sh` | Admin password synced after failover |
| `CONTEST_DOMAIN` | `beebattle.local` | `takeover-and-become-main-server.sh`, `stop-remote-judges.sh` | mDNS hostname broadcast if PC 2 takes over |
| `BACKUP_HTTP_PORT` | `8081` | `pull-backups.sh` | Must match `serve-backups.sh` on PC 1 |
| `BACKUP_FILENAME` | `domjudge_live.sql.gz` | `pull-backups.sh` | Must match `auto-backup.sh` on PC 1 |
| `PULL_PREV` | `1` | `pull-backups.sh` | Set `0` to download only `domjudge_live.sql.gz` |

## 4. Main server (PC 1): build, start, stop, reset

### Step 1: Build the custom judgehost image (requires Internet)

`Dockerfile.judgehost` extends `domjudge/judgehost:9.0.1` and installs compilers both in the outer container and inside `/chroot/domjudge`:

- System packages: `python3`, `python3-pip`, `rustc`, `golang-go`, `mono-mcs`, `mono-runtime`, `libbz2-1.0`, `libsqlite3-0`, `libncurses6`
- Standalone runtimes: Kotlin `2.1.0` (`/opt/kotlinc`), Node.js `22.12.0` LTS (`/opt/node`), PyPy `3.10-v7.3.17` (`/opt/pypy3`)
- Chroot tweaks: `/etc/ld.so.conf.d/pypy.conf`, `/etc/ld.so.conf.d/java.conf` (Java 21 OpenJDK), and Go wrapper `/chroot/domjudge/usr/local/bin/go` setting `GOROOT=/usr/lib/go-1.22`

Build it while connected to the Internet (takes 5 to 15 minutes):

```bash
docker build -t domjudge/judgehost:9.0.1-custom -f Dockerfile.judgehost .
```

If a download times out, re-run the same command; Docker caches completed layers.

### Step 2: Start the cluster

Choose one of the two launchers:

| Script | Interface selection | Behavior when missing |
|---|---|---|
| `./start-contest.sh` | Ethernet (`eth*`/`enp*`/`eno*`/`enx*`/`ens*`) -> Wi-Fi (`wl*`/`wlan*`) -> default route -> non-bridge global IP -> `127.0.0.1` | Falls back to `127.0.0.1` |
| `./start-contest-ethernet.sh` | Wired Ethernet interface only | Exits with error if no active Ethernet IP exists |

What both scripts perform in order:

1. Start `mariadb` and `domserver` (`docker compose up -d mariadb domserver`).
2. Wait up to 180 seconds for `/opt/domjudge/domserver/etc/initial_admin_password.secret`, `restapi.secret`, `nginx RUNNING` in supervisor, and HTTP 200/302 on `http://127.0.0.1:8080/`.
3. Tune DOMserver limits inside the container (`upload_max_filesize = 512M`, `post_max_size = 512M`, `max_file_uploads = 500`, `memory_limit = 1024M`, `pm.max_children = 100`, Nginx `client_max_body_size 512M`) and restart `php` and `nginx` via `supervisorctl`.
4. Copy branding images, favicons, and `hive-theme.css` from `custom-templates/` into DOMserver's `webapp/public/` and run `console cache:clear`.
5. Register the `go` executable and `Go` language in MariaDB, set `allow_submit = 1` on `cpp`, `c`, `java`, `py3`, `rs`, `kt`, `js`, `csharp`, `go`, create/update `spectator` (role `6` `api_reader`, no jury role `2` so scoreboard stays frozen), and backfill empty `team.externalid` values.
6. Sync `admin` (`DOMJUDGE_ADMIN_PASSWORD`), `judgehost` (`JUDGEDAEMON_PASSWORD`), and `spectator` (`spectator`) passwords via `domjudge:reset-user-password`. If `JUDGEDAEMON_PASSWORD` in `.env` is empty, it seeds `.env` once from `restapi.secret` using `awk` (safe for `|`, `&`, `/`).
7. Run `configure_judges` from `judges.sh`, write `JUDGE_CPUSET_1..8` into `.env`, and start `dj-judgehost-1..N`.
8. Start `auto-backup.sh` in the background (logs to `backups/backup_daemon.log`) if not already running.
9. Wait up to 35 seconds for all local judgehosts to register at `/api/v4/judgehosts`.
10. Broadcast `CONTEST_DOMAIN` (default `beebattle.local`) via `avahi-publish-address -R`, print the status table, and display a UTF-8 QR code if `qrencode` is installed.

### How CPU-core pinning works (`judges.sh`)

Defaults when `JUDGE_COUNT` and `JUDGE_RESERVED_CORES` are unset in `.env`:

- `reserved = max(2, cores / 3)` (clamped so at least 1 core remains for judging)
- `count = min(8, cores - reserved)`
- Judgehost `i` (`1..count`) pins to core `(reserved + i - 1) % cores`; unused slots `count+1..8` are written as empty strings so plain `docker compose` commands never fail.

| Host cores | Reserved for OS/DB/Web | Judgehosts started | Pinned cores |
|---|---|---|---|
| 4 | 2 | 2 | `2-3` |
| 8 | 2 | 6 | `2-7` |
| 12 | 4 | 8 | `4-11` |
| 16 | 5 | 8 | `5-12` |

Override in `.env` (for example `JUDGE_COUNT=4` and `JUDGE_RESERVED_CORES=4`) and re-run `./start-contest.sh`.

### Stopping, resetting, and wiping

| Action | Command | Effect on data |
|---|---|---|
| Stop cluster and daemons | `./stop-contest.sh` | Kills `auto-backup.sh`, `sync-contest`, `serve-backups.sh`, `pull-backups.sh`, `sync-backup-to-remote.sh`, and `avahi-publish-address`; stops all compose stacks; preserves `dj-db-data` volume |
| Purge contests and teams only | `./apply-reset.sh` | Runs `reset-cluster.sql` against MariaDB, deletes all contests, submissions, clarifications, and teams, deletes users except `admin`, `tbk`, `judgehost`, `spectator`, and re-syncs `admin` (`DOMJUDGE_ADMIN_PASSWORD`) and `spectator` (`spectator`) passwords |
| Complete teardown | `./nuke-everything.sh` | Prompts `[y/N]`, runs `docker compose down -v --remove-orphans` (destroys `dj-db-data` volume and standby/remote stacks), and resets `JUDGEDAEMON_PASSWORD` in `.env` to `placeholder_will_be_auto_updated` |

Notes on `reset-cluster.sql`:
- `reset-cluster.sql` temporarily sets `FOREIGN_KEY_CHECKS = 0` and deletes `team` rows without clearing `user.teamid` on remaining users; verify in Jury or SQL (`UPDATE user SET teamid = NULL;`) if you see HTTP 500 API errors after a reset.
- Containers use `restart: unless-stopped`, so they start automatically after a host reboot if Docker starts on boot.

## 5. Contest setup, teams, UI theme, and testing

### Built-in scripts for testing and onboarding

| Script | Purpose | Details |
|---|---|---|
| `./setup-demo-contest.sh` | Create a test contest (`demo`) | Creates contest `demo` (5h duration, freeze after 4h), generates `demo_problems/A.zip` (`Print TBK`) and `demo_problems/B.zip` (`Print 0 to 9`), uploads both via `POST /api/v4/contests/demo/problems`, clears Symfony cache |
| `./add-players.sh` | Seed 30 practice accounts | Loads `add-players.sql` to create `player1` through `player30` (password equals username) and clears Symfony cache |
| `./qa_test_suite.py` | Run automated smoke tests | Stdlib Python script targeting `http://127.0.0.1:8080`; verifies container health, UI rendering, language auto-detect, Python/C++ Accepted verdicts, Wrong Answer verdict, and scoreboard |
| `./orchestrator.py` | Scrape Codeforces + upload to Polygon/DOMjudge | Hardcoded contest metadata and sample Polygon credentials; replace the API key, secret, and `DOMJUDGE_PASS` before running |

Notes:
- `start-contest.sh` prints `./.venv/bin/p2d` as a reminder in its banner, though `tools/polygon2domjudge.py` is not included on `main`. For standard contests, upload ICPC/DOMjudge problem `.zip` archives under `Jury -> Problems -> Import` or via `/api/v4/contests/<cid>/problems`.
- Remove or disable the default `demo` (`demo`/`demo`) team account and any `player1..30` accounts before running a live competition.

### Custom UI templates and assets

`docker-compose.yml` mounts 13 Twig templates from `custom-templates/` read-only into `/opt/domjudge/domserver/webapp/templates/`. Static assets (`hive-theme.css`, logos, favicons) are copied into `/opt/domjudge/domserver/webapp/public/` by `start-contest*.sh` (and `takeover-and-become-main-server.sh`).

If you edit files under `custom-templates/`:
1. Mirror the exact same changes into `pc2-standby-and-judges/custom-templates/` so PC 2 failover keeps the same UI.
2. Re-run `./start-contest.sh` (or copy the static asset into `dj-domserver` and run `docker compose exec -T domserver /opt/domjudge/domserver/webapp/bin/console cache:clear`).

## 6. Local network and multi-modem setup

### Single-modem setup

Tested against TOPNET VDSL Router VN020-F6 modems (other routers work with equivalent settings). Open `http://192.168.1.1` and click `enregistrer` in the top banner after changes (unsaved settings vanish on reboot):

| Setting | VN020-F6 French menu path | Value |
|---|---|---|
| Wi-Fi channel | Configuration -> WLAN -> De base (`wlbasic.htm`) | `1`, `6`, or `11` (avoid default `4`, which overlaps neighboring channels) |
| Wi-Fi security | Configuration -> WLAN -> Securite (`wlwpa.htm`) | `WPA2-AES` only (avoid mixed TKIP+AES) |
| Client isolation | Configuration -> WLAN -> Avancee (`wladvanced.htm`) | Disabled (clients must be able to reach LAN hosts) |
| WPS | Configuration -> WLAN -> WPS (`wlwps.htm`) | Disabled |
| PC 1 static IP | Configuration -> LAN -> DHCP statique (`dhcpip.htm`) | Bind PC 1's MAC address (`ip -br link`) to a fixed IP such as `192.168.1.10` |

Connect PC 1 to a `LAN` port on the modem with an Ethernet cable (never the DSL/WAN RJ11 jack). Disconnect PC 1 from any other Wi-Fi or tethered network so interface auto-detection picks the contest LAN IP. Verify `hostname -I` shows `192.168.1.10`.

### Multi-modem setup (dumb access points)

VN020-F6 modems only support `AP` mode (no WDS or wireless repeater), so extra modems must connect over Ethernet. Configure each extra modem while connected to a laptop alone, before plugging it into Modem 1:

1. Connect to `http://192.168.1.1`.
2. In `Configuration -> LAN -> LAN` (`tcpiplan.htm`), assign a static IP on Modem 1's subnet outside Modem 1's DHCP pool (`192.168.1.250` for Modem 2, `.249` for Modem 3).
3. In `Configuration -> LAN -> DHCP` (`dhcpd.htm`), disable DHCP.
4. In `Configuration -> WLAN -> De base`, pick a non-overlapping channel (`1` on Modem 1, `11` on Modem 2, `6` on Modem 3; 20 MHz channel width). Using the same SSID and WPA2-AES password lets teams join whichever AP is closest.
5. In `Avancee` and `WPS`, disable client isolation and disable WPS.
6. Click `enregistrer`.
7. Cable a `LAN` port on Modem 1 to a `LAN` port on Modem 2 (never WAN/DSL).

Rules for multi-modem topologies:
- Use a star layout (all modems cabled back to Modem 1 or to an unmanaged switch). A daisy chain drops downstream APs if a middle link fails.
- Never create cable loops or plug two ports on the same modem together; consumer modems lack STP loop protection and a loop crashes the whole LAN.
- Keep only one DHCP server active (Modem 1).
- Keep Ethernet runs under 100 meters per cable segment; insert an unmanaged switch if longer.
- Check reachability from a phone on every modem: open `http://<PC1_IP>` and `http://<PC1_IP>:8080`.

### Access URLs and offline behavior

- Primary URL (if client supports mDNS/Bonjour/Avahi): `http://beebattle.local` (or `http://${CONTEST_DOMAIN}`).
- Reliable IP URL (works on all devices, including Android phones without `.local` mDNS): `http://<PC1_IP>` or `http://<PC1_IP>:8080`.
- Jury panel: `http://<PC1_IP>/jury` or `http://localhost/jury`.
- Modem clocks and missing DSL sync do not affect DOMjudge; contest start, freeze, and end times follow PC 1's system clock (`date`) and `CONTAINER_TIMEZONE`.
- If pages load external fonts/CDN links when offline, browsers fall back to local system fonts cleanly.

## 7. Second PC (PC 2): remote judges, backups, password sync, failover

PC 2 must sit on the same LAN subnet as PC 1 (Ethernet into any LAN port preferred).

### Preparing PC 2

Three ways to install PC 2:

#### Method A: 1-click deploy over SSH (from PC 1, recommended when SSH works)

Start PC 1 first so `.env` has the active `JUDGEDAEMON_PASSWORD`, then run:

```bash
./deploy-to-pc2-ssh.sh <PC2_IP> <PC2_USER>
```

This script tests SSH, `rsync`s `pc2-standby-and-judges/` to `~/domjudge-pc2/` on PC 2, writes `MAIN_SERVER_IP` and `JUDGEDAEMON_PASSWORD` into PC 2's `.env`, streams `domjudge/judgehost:9.0.1-custom` via `docker save | ssh docker load` if missing, runs `./start-remote-judges.sh`, and copies the latest snapshot from `backups/`.

#### Method B: Offline USB bundle (from PC 1)

```bash
./export-to-pc2-package.sh
```

Packages `pc2-standby-and-judges/`, the latest `backups/*.sql.gz`, and optionally `domjudge/judgehost:9.0.1-custom` (~1.6 GB compressed) into `pc2_deployment_bundle/` and `domjudge_pc2_bundle.tar.gz`. On PC 2, extract it, load the image (`docker load -i judgehost_custom.tar.gz`), verify `MAIN_SERVER_IP` and `JUDGEDAEMON_PASSWORD` in `.env`, and start remote judges.

#### Method C: Automated script on a cloned repo (on PC 2)

```bash
./setup-pc2.sh <PC1_IP>
```

Creates `pc2-standby-and-judges/.env` from `.env.example` if missing, sets `MAIN_SERVER_IP=<PC1_IP>`, tests `http://<PC1_IP>:8080/`, builds `Dockerfile.judgehost` if needed, and starts all 8 services in `docker-compose.remote-judge.yml`. Ensure `JUDGEDAEMON_PASSWORD` in `pc2-standby-and-judges/.env` matches PC 1's `.env`.

### Running remote judges on PC 2

```bash
cd pc2-standby-and-judges
./start-remote-judges.sh
```

What `start-remote-judges.sh` checks:
1. Connectivity to `http://${MAIN_SERVER_IP}:8080/`.
2. Credentials via `curl -u "judgehost:${JUDGEDAEMON_PASSWORD}" http://${MAIN_SERVER_IP}:8080/api/v4/judgehosts` (exits immediately on HTTP `401` so stale passwords do not fail silently).
3. Starts `docker-compose.remote-judge.yml` (`dj-remote-judge-1` through `dj-remote-judge-8`) and polls until `remote-judge-*` registers on PC 1.

Important: `docker-compose.remote-judge.yml` defines 8 remote judgehosts without CPU pinning (`cpuset`). If PC 2 has fewer than 8 cores, remove excess services or run only a subset (for example `docker compose -f docker-compose.remote-judge.yml up -d remote-judge-1 remote-judge-2 remote-judge-3 remote-judge-4`) so judges do not starve each other.

Stop remote judges with:

```bash
cd pc2-standby-and-judges
./stop-remote-judges.sh
```

### Keeping `JUDGEDAEMON_PASSWORD` in sync (fixing HTTP 401)

`restapi.secret` inside `dj-domserver` regenerates whenever the container is recreated, so `start-contest*.sh` treats PC 1's `.env` (`JUDGEDAEMON_PASSWORD`) as the source of truth and pushes it into MariaDB via `domjudge:reset-user-password judgehost`.

To verify credentials manually from PC 2:

```bash
source pc2-standby-and-judges/.env
curl -s -o /dev/null -w '%{http_code}\n' \
  -u "judgehost:${JUDGEDAEMON_PASSWORD}" \
  "http://${MAIN_SERVER_IP}:8080/api/v4/judgehosts"
```

| HTTP code | Meaning | Action |
|---|---|---|
| `200` | Credentials match | Check container logs: `docker compose -f docker-compose.remote-judge.yml logs -f` |
| `401` | Password mismatch | Re-run `./deploy-to-pc2-ssh.sh` from PC 1 or update `JUDGEDAEMON_PASSWORD` on PC 2 |
| `404` | Wrong service or path | Verify `MAIN_SERVER_IP` points to DOMserver |
| `000` | No route / connection refused | Verify PC 1 is up, IP is right, and port `8080` is reachable |

When updating `JUDGEDAEMON_PASSWORD` manually on PC 2, avoid `sed` because passwords can contain `/`, `|`, or `&`. Edit the file in an editor or use `awk`:

```bash
PW='exact-password-from-pc1'
JUDGE_PW="$PW" awk '
  /^JUDGEDAEMON_PASSWORD=/ { print "JUDGEDAEMON_PASSWORD=" ENVIRON["JUDGE_PW"]; next }
  { print }
' .env > .env.new && mv .env.new .env
./stop-remote-judges.sh && ./start-remote-judges.sh
```

Editing `.env` does not update running containers until `docker compose` recreates them.

### Live database backups and sync to PC 2

`auto-backup.sh` (started automatically by `start-contest*.sh`) runs `mariadb-dump --single-transaction --quick domjudge | gzip` every `BACKUP_INTERVAL` seconds (default `60`). Each dump is written to a `.part` file, verified with `gzip -t`, and atomically renamed over `backups/domjudge_live.sql.gz`. A second slot, `backups/domjudge_live.prev.sql.gz`, is copied from the previous live file at most once every `BACKUP_PREV_EVERY` seconds (default `600`). Disk usage stays constant at roughly 2 MB.

Sync options from PC 1 to PC 2:

#### HTTP pull (no SSH required, recommended on unreliable links)

On PC 1 (allow port `8081` if `ufw` is active):
```bash
./serve-backups.sh
```
On PC 2:
```bash
cd pc2-standby-and-judges
./pull-backups.sh
```
`pull-backups.sh` polls every 60s using `If-Modified-Since`, validates `.gz` downloads with `gzip -t`, and updates `backups/` atomically. Pass `PULL_PREV=0 ./pull-backups.sh` to fetch only the live dump. Stop `serve-backups.sh` with Ctrl+C when finished because anyone on the LAN can download dumps (which contain password hashes) while port `8081` is served.

#### SSH + rsync push

On PC 2, ensure `openssh-server` and `rsync` are installed and key-based SSH from PC 1 works (`ssh-keygen -t ed25519` and `ssh-copy-id <user>@<PC2_IP>`).
On PC 1:
```bash
./sync-backup-to-remote.sh <user>@<PC2_IP>:~/domjudge-pc2/backups/ &
```
Uses `rsync -az --delete` (skipping sync if local `backups/` is empty) and accepts `SYNC_PREV=0` to keep the safety copy local.

#### Manual USB copy

Copy `backups/domjudge_live.sql.gz` (and optionally `backups/domjudge_live.prev.sql.gz`) into `pc2-standby-and-judges/backups/` on PC 2.

Check that sync is alive by watching file modification timestamps on PC 2 (`ls -l backups/`). Older timestamped snapshots (`domjudge_live_YYYYMMDD_*.sql*`) are never deleted automatically; remove them manually with `rm backups/domjudge_live_*.sql*` once current dumps are confirmed.

### Emergency failover (PC 1 crashes)

On PC 2:

```bash
cd pc2-standby-and-judges   # or ~/domjudge-pc2 if deployed via SSH
./takeover-and-become-main-server.sh
```

What `takeover-and-become-main-server.sh` executes:
1. Stops `docker-compose.remote-judge.yml` and removes `dj-remote-judge-1..8`; removes non-`dj-standby` containers holding standby names; stops any running main-stack containers or containers binding ports `80`/`8080` without deleting their data.
2. Scans `backups/*.sql.gz` and `*.sql` newest-first, validates each `.gz` with `gzip -t`, and selects the newest intact snapshot (falling back automatically to `domjudge_live.prev.sql.gz` if the live dump is corrupted).
3. Starts `dj-standby-mariadb`, polls TCP `127.0.0.1:3306` until ready (avoiding the entrypoint's temporary Unix-socket bootstrap instance), creates the `domjudge` DB/user if missing, imports the dump, and fixes empty `team.externalid` rows.
4. Starts `dj-standby-domserver`, waits for readiness, applies 512 MB upload tuning, copies `custom-templates/` assets, syncs `admin`, `judgehost`, and `spectator` passwords from `.env`, and clears Symfony cache.
5. Starts 4 local standby judgehosts (`dj-standby-judgehost-1..4`).
6. Broadcasts `CONTEST_DOMAIN` via `avahi-publish-address`, prints the URLs and QR code.

Rules during and after failover:
- Never keep PC 1 and PC 2 serving the same `CONTEST_DOMAIN` or same IP at the same time. Unplug PC 1 from the switch or run `./stop-contest.sh` on PC 1 before bringing it back.
- For zero-reload failover without changing team URLs, unplug PC 1 and assign PC 1's static IP (`192.168.1.10`) to PC 2 (or update the DHCP reservation on Modem 1 to PC 2's MAC address).
- Data loss is bounded by `BACKUP_INTERVAL` + sync interval (roughly 2 minutes by default).

## 8. Award ceremony (ICPC Resolver)

`launch-presentation.sh` and `sync-contest.sh` query DOMjudge read-only over HTTP `GET`, write `presentation/contest-data.json`, and serve `presentation/index.html` using `python3 -m http.server`.

### Commands

```bash
./launch-presentation.sh                     # most recently finished contest
./launch-presentation.sh --list              # list contest IDs and status
./launch-presentation.sh finals --top 12     # specific contest, top 12 teams
./launch-presentation.sh --demo              # offline sample board (no DOMjudge needed)
./sync-contest.sh                            # refresh contest-data.json while presenting
```

### CLI flags (`launch-presentation.sh` and `sync-contest.sh`)

| Flag | Scripts | Effect |
|---|---|---|
| `--list` | both | Print contest IDs and status |
| `--top N` | both | Keep top N teams only |
| `--freeze-minutes N` | both | Synthesize a freeze reveal over the last N minutes if none was configured |
| `--penalty N` | both | Override rejected-attempt penalty minutes (default read from contest) |
| `--min-solved N` | `sync-contest.sh` | Hide teams with fewer than N solved problems |
| `--port N` | `launch-presentation.sh` | Serve presentation on custom port (default `3000`) |
| `--no-sync` | `launch-presentation.sh` | Reuse existing `presentation/contest-data.json` |
| `--demo` | `launch-presentation.sh` | Delete `contest-data.json` and render built-in sample data |
| `--no-browser` | `launch-presentation.sh` | Start server without opening local browser |

Override connection target with environment variables if running from another host:

```bash
DOMJUDGE_URL=http://192.168.1.10:8080 DOMJUDGE_ADMIN_PASSWORD=yourpass ./launch-presentation.sh
```

### Presenter keyboard controls and cell legend

| Key / Input | Action |
|---|---|
| `Space` / `Right Arrow` / Click | Next beat: first tap spotlights pending cell and dims board; second tap reveals verdict and animates rank climb |
| `A` | Toggle auto-play (pauses longer on top 3) |
| `M` | Mute or unmute browser-synthesized audio (click page once first if browser blocks autoplay audio) |
| `F` | Toggle fullscreen |
| `R` | Reset to frozen board and re-read `presentation/contest-data.json` |

| Cell display | Meaning |
|---|---|
| `+2` / `86` | Solved on attempt 2 at minute 86 |
| `-3` | 3 rejected tries, unsolved |
| `?` / `+2` | Frozen submission (pending reveal) |
| `.` | No submissions |

Pre-stage check: verify the top-right badge reads `LIVE RESULTS` (green). If it reads `SAMPLE DATA` (amber), DOMjudge sync failed. Verify team count and contest name, and check the terminal for unjudged-submission warnings or the amber overflow warning (boards fit roughly 50 teams on 1080p; use `--top N` if taller).

## 9. Contest-day checklist and troubleshooting

### Contest-day checklist

- [ ] Custom judgehost image built and `qa_test_suite.py` or demo submission verified while online
- [ ] Passwords changed in `.env` (`DOMJUDGE_ADMIN_PASSWORD`, `MYSQL_*`) and `demo` / `player1..30` disabled or removed
- [ ] All modems configured: Modem 1 DHCP on, Modem 2+ unique IP + DHCP off + channel 1/6/11 + client isolation off + saved with `enregistrer`
- [ ] Cables in `LAN` ports only (no WAN/DSL, no loops)
- [ ] PC 1 on contest LAN only, static IP confirmed (`hostname -I`), firewall allows `80` and `8080`
- [ ] Jury (`/jury/judgehosts`) shows all local and remote judgehosts green
- [ ] Phone on every modem opens `http://<PC1_IP>` and submits cleanly
- [ ] `auto-backup.sh` running and PC 2 receiving updated timestamps in `pc2-standby-and-judges/backups/`
- [ ] Contest start/freeze/end times verified against PC 1 system clock (`date`)

### Live monitoring commands

```bash
docker compose ps
docker compose logs -f dj-domserver
docker compose logs --tail 50 dj-judgehost-1
ls -lh backups/                               # mtime should advance every BACKUP_INTERVAL
ps aux | grep -E 'auto-backup|serve-backups|pull-backups|sync-backup|avahi-publish'
```

In `/jury`, keep `Judgehosts`, `Submissions` (watch for growing `pending` queues), and `Clarifications` open.

### Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `start-contest-ethernet.sh` exits with no active Ethernet error | Cable unplugged or interface down | Connect cable to modem `LAN` port or run `./start-contest.sh` |
| `docker compose up` fails with CPU pinning error | Manual compose run with stale `JUDGE_CPUSET_*` | Run `./start-contest.sh` so `judges.sh` recalculates `JUDGE_CPUSET_1..8` |
| `docker build` fails | Missing Internet or transient package mirror error | Re-run `docker build -t domjudge/judgehost:9.0.1-custom -f Dockerfile.judgehost .` |
| Judgehosts missing or offline in `/jury` | `JUDGEDAEMON_PASSWORD` mismatch or daemon crashed | Run `docker compose logs dj-judgehost-1`; re-run `./start-contest.sh` |
| PC 2 gets HTTP `401` | Stale `JUDGEDAEMON_PASSWORD` in `pc2-standby-and-judges/.env` | Run `./deploy-to-pc2-ssh.sh <PC2_IP> <user>` or sync with `awk` and restart remote judges |
| `beebattle.local` fails on Android/some laptops | Device lacks mDNS support or `avahi-publish-address` missing | Use direct IP `http://<PC1_IP>` or `http://<PC1_IP>:8080` |
| IP reachable on Modem 1 only, not Modem 2 | Cable in WAN/DSL port, client isolation on, or forgot `enregistrer` | Re-cable `LAN` to `LAN`, verify isolation off, save config |
| Network drops after plugging Modem 2 | IP conflict (`192.168.1.1`) or Ethernet loop | Give Modem 2 unique IP (`.250`) and remove loop |
| Port `80` or `8080` already in use | Host nginx/apache or old container running | Run `sudo ss -ltnp \| grep -E ':(80\|8080) '` and stop conflicting service |
| HTTP 500 on API after `./apply-reset.sh` | Dangling `user.teamid` after deleting `team` rows | Run `UPDATE user SET teamid = NULL;` in MariaDB |
| Standby takeover says no usable backup | `backups/` empty or all `.gz` files failed `gzip -t` | Copy valid `domjudge_live.sql.gz` or `.prev.sql.gz` into `pc2-standby-and-judges/backups/` |
| Presentation shows `SAMPLE DATA` | DOMserver down, wrong URL/password, or no contests | Check `DOMJUDGE_URL` / `DOMJUDGE_ADMIN_PASSWORD` in `.env` and run `./launch-presentation.sh --list` |
