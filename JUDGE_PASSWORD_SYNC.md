# Judgehost password: keeping PC 1 and PC 2 in sync

PC 2's remote judges log into PC 1's DOMserver as the user `judgehost`. If the password
on the two machines does not match, PC 2 gets **HTTP 401** and no judge ever registers:

```
[✓] Main DOMserver is reachable!
      Checking judgehost credentials...
[✗] DOMserver rejected the judgehost password (HTTP 401).
```

Reachability is not the problem when you see this. The password is.

---

## TL;DR — the procedure

On **PC 1** (the main server), in this order:

```bash
cd ~/prog/TBK/domjudge-local
./start-contest.sh                      # or ./start-contest-wifi.sh | ./start-contest-ethernet.sh
./deploy-to-pc2-ssh.sh <PC2_IP> <PC2_USER>
```

`deploy-to-pc2-ssh.sh` pushes **both** the current `JUDGEDAEMON_PASSWORD` and the correct
`MAIN_SERVER_IP` to PC 2, then starts the remote judges there. That is the whole procedure.

Start the contest **before** deploying. Deploying first pushes a password that the server
has not been configured with yet.

No SSH between the PCs? See [Manual sync without SSH](#manual-sync-without-ssh).

---

## How the password actually works

Three places hold a copy of it. They must agree.

| Where | What holds it | Who writes it |
|---|---|---|
| PC 1 database | the `judgehost` row in DOMjudge's `user` table | `start-contest*.sh`, via `domjudge:reset-user-password` |
| PC 1 `.env` | `JUDGEDAEMON_PASSWORD=` | `start-contest*.sh` |
| PC 2 `pc2-standby-and-judges/.env` | `JUDGEDAEMON_PASSWORD=` | `deploy-to-pc2-ssh.sh`, or you, by hand |

PC 2's judge containers read `JUDGEDAEMON_PASSWORD` from PC 2's `.env`
(see `pc2-standby-and-judges/docker-compose.remote-judge.yml`) and authenticate against
PC 1's **database**. PC 1's `.env` is only the bookkeeping copy — but it is the one the
deploy script reads when it pushes to PC 2, so it has to be right too.

### `.env` is the source of truth

`start-contest*.sh` now takes the password from `.env` and forces the database to match it:

```bash
JUDGE_PW="${JUDGEDAEMON_PASSWORD:-}"
if [ -z "${JUDGE_PW}" ]; then
  # only when .env has no password yet: seed it from the container's restapi.secret
fi
...
console domjudge:reset-user-password judgehost "${JUDGE_PW}"
```

So the password **does not change** from one run to the next. Once PC 2 has the right
value, it keeps working across restarts, `docker compose down`, and reboots.

> **Why it used to break.** The scripts previously did the opposite: they read
> `/opt/domjudge/domserver/etc/restapi.secret` out of the `dj-domserver` container and
> adopted whatever was in it. That file is **not on a volume** — the domserver in
> `docker-compose.yml` only mounts the twig templates — so it lives in the container's
> writable layer and DOMjudge generates a **brand-new secret every time the container is
> recreated**. PC 1 adopted the new value and wrote it to its own `.env`; PC 2's copy
> went stale the instant you restarted the cluster, and nothing pushed the new one.

### Why the failover direction never had this problem

`takeover-and-become-main-server.sh` makes PC 2 the main server by **restoring PC 1's
`.sql` dump**. That dump already contains the `judgehost` password hash from PC 1, and the
takeover script never touches it. So PC 2-as-server accepts the password PC 1 already had
in its `.env`. Nothing rotates, nothing drifts.

This is why "PC 2 main, PC 1 judging" worked while "PC 1 main, PC 2 judging" returned 401.
The bug was only ever on the path that `start-contest*.sh` controls.

---

## Normal contest: PC 1 is the server

**On PC 1:**

```bash
cd ~/prog/TBK/domjudge-local
./start-contest.sh                      # also syncs admin / judgehost / spectator passwords
./auto-backup.sh &                      # live dump + safety copy in backups/, every minute
./deploy-to-pc2-ssh.sh 192.168.1.20 tbk # <PC2_IP> <PC2_USER> — pushes password + IP, starts judges
```

The deploy script prints a confirmation line when the push lands:

```
[✓] Pushed current JUDGEDAEMON_PASSWORD to PC 2.
```

**On PC 2**, if you prefer to start the judges yourself instead of letting the deploy script do it:

```bash
cd ~/domjudge-pc2          # or domjudge-local/pc2-standby-and-judges
./start-remote-judges.sh
```

It checks credentials before starting anything, so a stale password fails fast with a clear
message rather than leaving you staring at containers that silently do nothing.

Stop them with `./stop-remote-judges.sh`.

---

## Failover: PC 2 becomes the server

**On PC 2:**

```bash
cd ~/domjudge-pc2
./takeover-and-become-main-server.sh
```

No password action needed. The restored dump carries the `judgehost` hash, and PC 1's
`.env` already holds the matching value.

**On PC 1**, to come back as a judge node, point it at PC 2 and start remote judges from
PC 1's own `pc2-standby-and-judges/` copy — the `JUDGEDAEMON_PASSWORD` there is already
correct, only `MAIN_SERVER_IP` needs to change.

### Coming back to PC 1 as the server

If you later restore the contest onto PC 1 and run `start-contest*.sh` again, PC 1's `.env`
value wins and is forced into the database. Confirm PC 2 still matches:

```bash
# PC 1
grep JUDGEDAEMON_PASSWORD .env
# PC 2
grep JUDGEDAEMON_PASSWORD ~/domjudge-pc2/.env
```

Identical? Nothing to do. Different? Re-run `./deploy-to-pc2-ssh.sh`.

---

## Manual sync without SSH

Read the value on PC 1:

```bash
grep JUDGEDAEMON_PASSWORD .env
```

Type it into PC 2's `.env` — `~/domjudge-pc2/.env`, or
`domjudge-local/pc2-standby-and-judges/.env` if PC 2 works from the git clone.

Do **not** patch it with `sed -i "s|...|...|"`. The password is base64-ish and can contain
`|`, `&` and `/`, each of which `sed` interprets. Edit the file in a text editor, or use:

```bash
PW='paste-the-password-here'
JUDGE_PW="$PW" awk '
  /^JUDGEDAEMON_PASSWORD=/ { print "JUDGEDAEMON_PASSWORD=" ENVIRON["JUDGE_PW"]; next }
  { print }
' .env > .env.new && mv .env.new .env
```

Also set `MAIN_SERVER_IP` to PC 1's current LAN IP. Find it on PC 1 with:

```bash
ip -4 route get 1.1.1.1 | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}'
```

Then on PC 2:

```bash
./start-remote-judges.sh
```

---

## Troubleshooting

### Check the credentials by hand from PC 2

```bash
source .env
curl -s -o /dev/null -w '%{http_code}\n' \
  -u "judgehost:${JUDGEDAEMON_PASSWORD}" \
  "http://${MAIN_SERVER_IP}:8080/api/v4/judgehosts"
```

| Code | Meaning | Fix |
|---|---|---|
| `200` | Credentials fine | If judges still don't appear, read the container logs |
| `401` | Password mismatch | Re-run `deploy-to-pc2-ssh.sh` from PC 1, or sync by hand |
| `404` | Wrong URL or a non-DOMjudge server on 8080 | Check `MAIN_SERVER_IP` |
| `000` | Nothing answered | Wrong IP, different network, or PC 1's firewall blocks 8080 |

### Wrong `MAIN_SERVER_IP`

A 401 with the right password is impossible, but a **changed network** is very possible.
Switching Wi-Fi changes PC 1's IP and PC 2 keeps pointing at the old one. Compare PC 1's
actual IP against PC 2's `.env`. `deploy-to-pc2-ssh.sh` detects and pushes it for you.

### Judges started but never register

```bash
docker compose -f docker-compose.remote-judge.yml logs -f
```

Look for `401 Unauthorized` or connection-refused lines. After fixing `.env`, recreate the
containers — editing `.env` alone does not update a running container's environment:

```bash
./stop-remote-judges.sh && ./start-remote-judges.sh
```

### Nuclear option: reset the password on both sides

On PC 1, pick a value, put it in `.env`, and let the start script push it to the database:

```bash
# PC 1
nano .env                 # set JUDGEDAEMON_PASSWORD to a value of your choice
./start-contest.sh        # forces the database to match .env
./deploy-to-pc2-ssh.sh <PC2_IP> <PC2_USER>
```

Avoid spaces and quotes in the value; `|`, `&` and `/` are handled safely now, but a plain
alphanumeric string saves you from having to care.

---

## Related

- [BACKUP_TO_PC2.md](BACKUP_TO_PC2.md) — getting the `.sql` snapshots onto PC 2 (SSH or HTTP)
- [PC2_SETUP_GUIDE.txt](PC2_SETUP_GUIDE.txt) — first-time setup of PC 2
- [FULL_GUIDE.md](FULL_GUIDE.md) — the whole cluster
