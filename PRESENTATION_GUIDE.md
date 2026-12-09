# Running the award ceremony (ICPC Resolver)

When a contest ends, the scoreboard has been frozen for the last hour: everyone
can see who submitted during the freeze, but nobody knows whether those
submissions passed. This presentation replays that freeze on stage — one hidden
submission at a time, from the bottom of the board upward — until only the
champion is left.

It reads the real standings out of DOMjudge, so **the same command works for any
contest**. Nothing is hard-coded: teams, problems, problem colours, the freeze
window and the penalty constant all come from the contest itself.

---

## The one command

```bash
./launch-presentation.sh
```

That picks the contest that most recently finished, pulls its standings, serves
the page and opens a browser at `http://localhost:3000`.

If you want a different contest, name it:

```bash
./launch-presentation.sh --list          # what contests exist?
./launch-presentation.sh finals          # that one
./launch-presentation.sh finals --top 12 # that one, top 12 teams only
```

> **It only reads.** The ceremony issues `GET` requests against the DOMjudge API
> and touches nothing else — not the database, not the contest settings, not the
> judgehosts. It is safe to run while a contest is still live.

---

## Before you go on stage

Run it once, a few minutes early, and check three things on screen:

1. **The badge in the top right says `LIVE RESULTS`** (green).
   If it says `SAMPLE DATA` (amber), you are looking at a built-in demo board —
   fake teams with names like *Alpha Shinobi*. See
   [When the board shows SAMPLE DATA](#when-the-board-shows-sample-data).
2. **The contest name and team count under it are the ones you expect.**
3. **The terminal did not print a warning** about unjudged submissions
   (see [Warnings](#warnings-you-might-see)).

Then press `R` to reset and leave it on the frozen board until you are ready.

---

## Driving the reveal

Each hidden submission takes **two taps**:

| Tap | What happens |
|---|---|
| 1st | The pending cell lights up, the rest of the board dims, a heartbeat plays. This is the pause for suspense — hold it as long as you like. |
| 2nd | The verdict is revealed. If it was accepted and the team climbs, the row animates up to its new rank and confetti fires. |

The resolver always picks **the lowest-ranked team that still has something
hidden**, which is why the drama builds toward the top. When nothing is left, the
champion ceremony opens by itself.

### Controls

| Key | Action |
|---|---|
| `Space` / `→` / click anywhere | Next beat |
| `A` | Auto-play — advances on a timer, pausing longer for the top 3. Press again to stop. |
| `M` | Mute / unmute |
| `F` | Fullscreen |
| `R` | Reset to the frozen board, re-reading the synced data |

`R` is your undo. If you tap too fast and blow a reveal, press `R` and start the
board over.

### Reading a cell

| Cell | Meaning |
|---|---|
| `+2` over `86` | Solved on the 2nd try, at minute 86 |
| `-3` | 3 failed tries, never solved |
| `?` over `+2` | Hidden by the freeze — 2 tries so far, verdict unknown. **These are what get revealed.** |
| `·` | Never submitted |

Under each rank you will see a small `F#4` — that is where the team stood on the
**frozen** board, so the audience can see how far someone climbed. On crowded
boards (roughly 28 teams or more) the rows get too short for it and it is hidden,
along with the affiliation line.

---

## Refreshing mid-ceremony

If a judgehost finishes a late submission while you are presenting, you do not
need to restart anything:

```bash
./sync-contest.sh      # in another terminal
```

Then press `R` in the browser. It re-reads the file and rebuilds the frozen board.

---

## Options

`launch` = `./launch-presentation.sh`, `sync` = `./sync-contest.sh`.

| Option | Works on | Use it when |
|---|---|---|
| `--list` | both | You want to see the contest ids and which ones have finished. |
| `--top N` | both | You only want the top N teams on screen (finalists). |
| `--freeze-minutes N` | both | The contest had **no freeze configured** and you want the last N minutes replayed as a reveal anyway. |
| `--penalty N` | both | The penalty per rejected try is not 20 minutes and the API did not report it. |
| `--port N` | launch | Port 3000 is taken by something else. |
| `--demo` | launch | You want to rehearse the flow without DOMjudge running. |
| `--no-sync` | launch | You want the board exactly as last synced — no re-fetch. |
| `--no-browser` | launch | You will open the browser yourself (e.g. on the projector machine). |
| `--min-solved N` | sync | You want to hide teams below N solved. |

Either script will print its full list with `--help`.

### Where it connects

Read from `.env`, override with environment variables:

| Variable | Default |
|---|---|
| `DOMJUDGE_URL` | `http://localhost:8080` |
| `DOMJUDGE_ADMIN_USER` | `admin` |
| `DOMJUDGE_ADMIN_PASSWORD` | `admin1234` |

```bash
DOMJUDGE_URL=http://192.168.1.50:8080 ./launch-presentation.sh
```

---

## When the board shows SAMPLE DATA

The amber `SAMPLE DATA` badge means the page could not load real standings and
fell back to a built-in demo board. **Do not present it** — the teams are
invented. The terminal will have said why. Usually one of:

| Cause | Fix |
|---|---|
| DOMjudge is not running | `./start-contest.sh`, then re-run |
| Wrong URL or password | Check `DOMJUDGE_URL` and `DOMJUDGE_ADMIN_PASSWORD` in `.env` |
| Contest id does not exist | `./launch-presentation.sh --list` |

If a sync fails but an **earlier** export is still on disk, the ceremony uses
that instead and says so in the terminal — the badge stays green, so check the
`Synced:` timestamp it prints if you are unsure how fresh it is.

---

## Warnings you might see

**`N submission(s) have no verdict yet`** — some submissions are still queued on
the judgehosts. They are treated as *not scoring*, so a team could be shown
lower than they finish. Wait for the judges to drain, then `./sync-contest.sh`
and press `R`.

**`This contest has no scoreboard freeze configured`** — nothing was hidden, so
there is nothing to reveal; the board opens final and the first tap crowns the
winner. To get a reveal anyway, replay the last hour with
`--freeze-minutes 60`.

**`⚠ N teams do not fit — bottom rows are cut off`** (on screen, amber) — more
teams than the screen can hold. This matters more than it looks: the resolver
reveals from the **bottom up**, so the cut-off rows are exactly the ones about to
be revealed. Re-run with `--top N` as the message suggests.

The board fits about **50 teams** on a 1080p screen, at any number of problems.

---

## Notes

- The page is a single static file served by `python3 -m http.server`. Closing
  the terminal does not kill it; it keeps running until you stop it or reboot.
  Re-running `./launch-presentation.sh` reuses the server if it is already yours.
- Standings live in `presentation/contest-data.json`, rewritten on every launch.
  It is gitignored.
- Audio is generated in the browser (no files). Some browsers block sound until
  you click once — the first click doubles as your first tap, so click the page
  before you start.
- Verified from 3 to 50 teams and 3 to 12 problems. The DOMjudge HTTP path has
  not been exercised against a live server from this checkout, so run
  `./launch-presentation.sh --list` once beforehand to confirm it connects.
