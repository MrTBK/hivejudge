# Running the contest over two (or more) modems

How to run DOMjudge on a local network built from several modems/routers, so teams can connect to whichever one is closest and still reach the same server. No Internet is needed during the contest.

This guide was written from a working setup with **TOPNET VDSL Router VN020-F6** modems. Anything specific to that model is marked as such. The menu names are the ones shown in its (French) admin panel.

---

## 1. The idea

All modems must behave as **one single network**:

- one subnet (e.g. `192.168.1.0/24`),
- **one** DHCP server (modem 1),
- every other modem acts only as a **Wi-Fi access point + switch** (a "dumb AP"),
- modems are joined by an **Ethernet cable, LAN port to LAN port**.

Result: a team on any modem opens the same URL, `http://<PC1_IP>:8080`.

```
                 Internet: NOT needed
                          │
   ┌──────────────────────┴───────────────────────┐
   │ Modem 1  192.168.1.1   DHCP ON   Wi-Fi ch 1  │
   └───┬──────────────────────────────────┬───────┘
       │ LAN                        LAN   │  Ethernet cable
   PC 1 (server)  192.168.1.10             │  (LAN ↔ LAN, never WAN/DSL)
   reserved IP                      ┌──────┴───────────────────────┐
                                    │ Modem 2  192.168.1.250       │
                                    │ DHCP OFF   Wi-Fi ch 11       │
                                    └──────────────────────────────┘
```

### Why a cable is required (VN020-F6)

The Wi-Fi settings page (`WLAN → De base`) offers **only `AP` mode**, and the WLAN menu has no WDS/repeater entry (only: De base, Sécurité, MBSSID, Liste de contrôle d'accès, Avancée, WPS). The modem cannot join another modem over Wi-Fi, so the link between modems has to be wired.

If you cannot run a cable, the options are powerline (CPL) adapters, or a separate router/extender that supports client-bridge/repeater mode. A wireless bridge shares the 2.4 GHz band with the teams, so it is a poor fit for a full contest.

---

## 2. Configure the modems

> Every change in the admin panel must be saved with the **"enregistrer"** button in the banner at the top ("Config est modifié pour le rendre efficace pour toujours"). Unsaved changes are lost on reboot.

Both modems ship with the same address (`192.168.1.1`), so **configure modem 2 on its own first**, before connecting it to modem 1.

### Modem 2 (the access point)

Connect a laptop to modem 2 only (not yet to modem 1), open `http://192.168.1.1`, then:

| Step | Admin panel path | Setting |
|---|---|---|
| 1 | Configuration → LAN → LAN (`tcpiplan.htm`) | Set the LAN IP to `192.168.1.250` (or any address in modem 1's subnet that is **outside** its DHCP pool) |
| 2 | Configuration → LAN → DHCP (`dhcpd.htm`) | **Disable the DHCP server** |
| 3 | Configuration → WLAN → De base (`wlbasic.htm`) | Pick a Wi-Fi **channel** that does not overlap modem 1 (see §5). Same SSID as modem 1 is fine |
| 4 | Configuration → WLAN → Sécurité (`wlwpa.htm`) | Use **WPA2-AES** only (the default is mixed TKIP+AES, which is slower). Same password on both modems if they share an SSID |
| 5 | Configuration → WLAN → Avancée (`wladvanced.htm`) | Make sure clients are **not isolated** from each other |
| 6 | Configuration → WLAN → WPS (`wlwps.htm`) | Disable WPS |
| 7 | Banner at the top | Click **enregistrer** |

Once DHCP is off and the IP changed, your laptop will no longer get an address from modem 2. To reopen its admin page, give the laptop a static IP such as `192.168.1.99` and browse to `http://192.168.1.250`.

### Modem 1 (the main one)

- Keep `192.168.1.1` and DHCP **on**.
- Set its Wi-Fi channel too (see §5).
- Reserve a fixed IP for the server PC: **Configuration → LAN → DHCP statique** (`dhcpip.htm`). Associate PC 1's MAC address (`ip -br link`) with `192.168.1.10`. Teams must always see the same URL.

### The cable

Plug one end into a **LAN** port of modem 1 and the other into a **LAN** port of modem 2.
**Never use the WAN / DSL port.** On the VN020-F6 the DSL port is the smaller telephone-style (RJ11) jack. Use the ports labelled `LAN`, not the ones you guess from colour.

### Check

1. Connect a phone to modem 2's Wi-Fi. It should get a `192.168.1.x` address (from modem 1's DHCP, through the cable).
2. Once the server is running (§3), open `http://192.168.1.10:8080` from a phone on **each** modem.

---

## 3. Running the project

### One-time preparation (needs Internet; do this **before** moving to the modems)

The modems have no Internet (DSL is down). The image build and the first start download packages and Docker images, so do them on a normal connection first.

```bash
cd domjudge-local
cp .env.example .env
docker build -t domjudge/judgehost:9.0.1-custom -f Dockerfile.judgehost .   # 5–15 min
./start-contest.sh                                                          # pulls mariadb + domserver
```

After this, all images and the database (Docker volume `dj-db-data`) are on the machine. Nothing further needs Internet.

### CPU cores

The number of judgehosts and the core each one is pinned to are chosen automatically from the machine's core count by [judges.sh](judges.sh) (for example 6 judgehosts on cores 2–7 on an 8-core machine; 8 on cores 4–11 on a 12-core one). Override with `JUDGE_COUNT` / `JUDGE_RESERVED_CORES` in `.env`. Details in [FULL_GUIDE.md](FULL_GUIDE.md#24-how-many-judgehosts-get-started).

### Day-to-day

If the containers are still up, changing network does **not** require a restart: the containers talk to each other inside Docker, not through the LAN IP. Otherwise just run `./start-contest.sh` again (or the `-ethernet` / `-wifi` variant). Contest data persists in the `dj-db-data` volume.

| Task | Command |
|---|---|
| Stop without losing data | `./stop-contest.sh` |
| Destroy everything (DB included) | `./nuke-everything.sh` |
| Status | `docker compose ps` |

### URLs

| Who | URL |
|---|---|
| Teams / public | `http://192.168.1.10:8080` |
| Jury / admin | `http://192.168.1.10:8080/jury` (user `admin`, password = `DOMJUDGE_ADMIN_PASSWORD` in `.env`, default `admin1234`) |

Verify in `/jury`: the **Judgehosts** page lists your judgehosts in green, and **Languages** shows the languages you want enabled for submission.

---

## 4. Connecting the server PC

- Disconnect it from any other network (home/campus Wi-Fi). Two active networks confuse the launcher's IP detection.
- Prefer **Ethernet** into a `LAN` port of modem 1. The judging machines should not share the 2.4 GHz band with the teams.
- Check: `hostname -I` should show `192.168.1.10`. Linux may report "no Internet", which is expected.
- If `ufw` (or another firewall) is active, allow TCP port 8080: `sudo ufw status`.

### A second PC (extra judges / hot standby)

See [PC2_SETUP_GUIDE.txt](PC2_SETUP_GUIDE.txt). On the modem network:

- Plug PC 2 into any LAN port (any modem).
- In `pc2-standby-and-judges/.env`, set `MAIN_SERVER_IP=192.168.1.10`.
- For failover with no URL change, PC 2 must take over `192.168.1.10`: give it that static IP once PC 1 is off, or change the DHCP reservation on modem 1 to PC 2's MAC.

---

## 5. Wi-Fi channels

The VN020-F6 is 2.4 GHz only (channel 4 by default). On 2.4 GHz only channels **1, 6 and 11** do not overlap.

- Two modems: use **1 and 11** (or 1 and 6).
- Three modems: use **1, 6 and 11**.
- Avoid in-between channels such as 4: they overlap with both neighbours and hurt both modems. Change modem 1 off its default channel too.
- Keep the channel width at 20 MHz if the option is shown; 40 MHz takes two channels' worth of space.

---

## 6. Can I add more than two modems?

**Yes.** The method is the same for each extra modem: it becomes another "dumb AP" on the same subnet.

For every additional modem:

1. Give it a unique LAN IP in the same subnet and outside the DHCP pool (`192.168.1.249`, `.248`, …).
2. Disable its DHCP server.
3. Set its Wi-Fi channel (§5), then save.
4. Connect it by cable, LAN port to LAN port.

### Layout: prefer a star over a chain

- **Star (recommended):** every modem is cabled to modem 1, or to a cheap **unmanaged switch** that also connects modem 1 and the PCs. A failure of one cable affects only that modem.
- **Daisy chain** (1 → 2 → 3) also works, but if the middle link or modem fails, everything behind it drops.

### Rules

- **Never create a loop.** Do not join two ports of the same device, and do not close a ring of cables (1 → 2 → 3 → 1). These modems have no loop protection, and a loop floods the network and takes everything down. Each modem must have exactly **one** path to modem 1.
- Each cable segment is limited to **about 100 m** (Cat5e/Cat6). For longer runs, put an unmanaged switch every 100 m or less.
- Only **one** DHCP server on the whole network (modem 1).
- Use only 1, 6 and 11. With more than three modems in range of each other you must reuse channels, so place same-channel modems as far apart as you can.

### Capacity (rule of thumb, not measured)

Small 2.4 GHz modems typically cope with a few tens of simultaneous Wi-Fi clients each before they slow down. This is a guideline, not a spec for the VN020-F6; check it with the project's stress tests ([stress_test_50teams.py](stress_test_50teams.py)) before relying on it. If a room needs more, add another modem. For more headroom, dual-band access points (5 GHz) are a better investment than extra 2.4 GHz modems.

Modems from different brands can be mixed, as long as each can disable DHCP and change its LAN IP.

---

## 7. Troubleshooting

| Symptom | Likely cause |
|---|---|
| Phone on modem 2 gets no address | Cable in the WAN/DSL port, cable not in a LAN port, or the cable is not connected to modem 1 |
| Phone on modem 2 gets a wrong address (a different range) | Modem 2's DHCP server is still enabled. Disable it and save |
| Everything suddenly breaks after connecting modem 2 | Both modems still have `192.168.1.1`, or a cable loop exists |
| Address is fine but `:8080` does not load | PC firewall (`ufw`), or Wi-Fi client isolation (WLAN → Avancée) |
| Works on modem 1, not on modem 2 | LAN-to-LAN cable, isolation setting, or the page was changed but "enregistrer" was not clicked |
| Teams cannot reach the server after a reboot | The PC's IP changed. Check the DHCP reservation (`DHCP statique`) |
| Fewer judgehosts than expected | By design: cores minus reserved cores; see §3 and `JUDGE_COUNT` |
| Fonts / styling missing | Some pages may fetch web fonts from the Internet, which the modem network does not provide |

---

## 8. Contest-day checklist

- [ ] Image built and containers tested on a normal Internet connection beforehand
- [ ] Modem 2 (and any others): unique IP, DHCP off, channel set, saved
- [ ] Cables in **LAN** ports, no loops
- [ ] PC 1 has its reserved IP and is on the modem network only
- [ ] Firewall allows 8080
- [ ] `/jury` shows the judgehosts green
- [ ] A phone on **each** modem opens the contest URL and can submit
- [ ] Backups running: `./auto-backup.sh &` (see [README.md](README.md))
