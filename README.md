# HiveJudge local DOMjudge cluster

Dockerized local DOMjudge 9.0.1 setup for LAN contests, with CPU-pinned judgehosts, multi-PC remote judging, 1-minute backups with hot-standby failover, and an ICPC Resolver award presentation.

![HiveJudge custom DOMjudge welcome page](docs/assets/hivejudge-frontend.png)

## Quick start (PC 1)

1. Build the custom judgehost image (requires Internet once; adds PyPy3, Rust, Go, Kotlin, Node.js, and C#):

```bash
docker build -t domjudge/judgehost:9.0.1-custom -f Dockerfile.judgehost .
```

2. Review `.env` and change the default passwords (`DOMJUDGE_ADMIN_PASSWORD`, `MYSQL_ROOT_PASSWORD`, `MYSQL_PASSWORD`):

```bash
cp .env.example .env   # or edit the existing .env
```

3. Start the server and judgehosts:

```bash
./start-contest.sh              # auto-detects Ethernet, then Wi-Fi
./start-contest-ethernet.sh     # wired Ethernet only
```

4. Open DOMjudge:
   - Teams and public scoreboard: `http://<CONTEST_DOMAIN>` (default `http://beebattle.local`) or `http://<PC1_IP>` (`:8080` also works)
   - Jury and admin panel: `http://localhost/jury` (user `admin`, password from `.env`)

## Common Commands

| Task | Command |
|---|---|
| Stop containers and keep database | `./stop-contest.sh` |
| Create demo contest (problems A and B) | `./setup-demo-contest.sh` |
| Seed 30 practice accounts (`player1`..`player30`) | `./add-players.sh` |
| Purge contests and teams only | `./apply-reset.sh` |
| Wipe containers and database volume | `./nuke-everything.sh` |
| Deploy PC 2 remote judges and backups over SSH | `./deploy-to-pc2-ssh.sh <PC2_IP> <PC2_USER>` |
| Bundle PC 2 files for USB transfer | `./export-to-pc2-package.sh` |
| Promote PC 2 after PC 1 failure | `cd pc2-standby-and-judges && ./takeover-and-become-main-server.sh` |
| Launch award ceremony (ICPC Resolver) | `./launch-presentation.sh` |

## Full documentation

Read [docs/full-guide.md](docs/full-guide.md) for the full server manual:
1. Architecture, Docker networks, and port map
2. Host cgroup v2 checks and firewall setup
3. Complete `.env` and `pc2-standby-and-judges/.env` variable reference
4. Single-modem and multi-modem LAN setup
5. Remote judges, `JUDGEDAEMON_PASSWORD` sync, HTTP/SSH backups, and failover
6. Award ceremony flags and troubleshooting
