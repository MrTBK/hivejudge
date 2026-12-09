#!/usr/bin/env python3
"""
DOMjudge -> ICPC Scoreboard Resolver exporter.

Reads a finished (or running) contest from the DOMjudge REST API and writes
presentation/contest-data.json, which presentation/index.html consumes.

This script is strictly READ-ONLY against DOMjudge: it only issues GET
requests. It never touches the database, the contest configuration, or any
container, so it is safe to run while a contest is live.

Usage:
    ./sync-contest.py                 # auto-pick the most recently finished contest
    ./sync-contest.py <contest-id>    # explicit contest
    ./sync-contest.py --list          # show available contests and exit
    ./sync-contest.py --top 12        # keep only the top 12 teams

Environment:
    DOMJUDGE_URL   (default http://localhost:8080)
    DOMJUDGE_USER  (default admin)
    DOMJUDGE_PASS  (default admin1234)
"""

import argparse
import base64
import json
import os
import re
import sys
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_OUT = os.path.join(HERE, "presentation", "contest-data.json")

DEFAULT_COLORS = [
    "#3B82F6", "#10B981", "#F59E0B", "#EF4444", "#8B5CF6",
    "#06B6D4", "#EC4899", "#F97316", "#84CC16", "#A855F7",
    "#14B8A6", "#F43F5E", "#6366F1", "#EAB308", "#22C55E",
]

# Verdicts that mean "the submission was judged and it was not accepted".
# Everything judged that is not AC counts as a failed attempt, except CE when
# compile penalties are disabled (see --no-compile-penalty).
ACCEPTED = "AC"
COMPILE_ERROR = "CE"

WARNINGS = []


def warn(msg):
    WARNINGS.append(msg)
    print(f"[!] {msg}", file=sys.stderr)


# ---------------------------------------------------------------------------
# API access
# ---------------------------------------------------------------------------

class Api:
    """Minimal read-only DOMjudge API v4 client."""

    def __init__(self, base_url, user, password, fixture_dir=None):
        self.base = base_url.rstrip("/")
        self.fixture_dir = fixture_dir
        token = base64.b64encode(f"{user}:{password}".encode()).decode()
        self.auth = f"Basic {token}"

    def get(self, endpoint, quiet=False):
        """GET /api/v4/<endpoint>, returning parsed JSON or None on failure."""
        if self.fixture_dir:
            return self._get_fixture(endpoint)

        url = f"{self.base}/api/v4/{endpoint}"
        req = urllib.request.Request(url)
        req.add_header("Authorization", self.auth)
        req.add_header("Accept", "application/json")
        try:
            with urllib.request.urlopen(req, timeout=20) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as e:
            if not quiet:
                warn(f"HTTP {e.code} on {endpoint}: {e.reason}")
        except Exception as e:  # noqa: BLE001 - network/parse errors are all fatal-ish
            if not quiet:
                warn(f"Could not fetch {endpoint}: {e}")
        return None

    def _get_fixture(self, endpoint):
        """Offline mode: read endpoint responses from a directory of JSON files.

        'contests/demo/problems' -> <dir>/contests_demo_problems.json
        """
        name = re.sub(r"[^A-Za-z0-9]+", "_", endpoint.split("?")[0]).strip("_")
        path = os.path.join(self.fixture_dir, f"{name}.json")
        if not os.path.exists(path):
            return None
        with open(path, encoding="utf-8") as f:
            return json.load(f)


# ---------------------------------------------------------------------------
# Time helpers
# ---------------------------------------------------------------------------

RELTIME_RE = re.compile(
    r"^(?P<sign>-)?(?:(?P<h>\d+):)?(?P<m>\d+):(?P<s>\d+)(?:\.(?P<frac>\d+))?$"
)


def reltime_to_seconds(value):
    """Parse a CLICS RELTIME ('[-]H:MM:SS[.uuu]') into float seconds.

    Also accepts 'MM:SS' and bare numeric seconds. Returns None if unparseable.
    """
    if value is None:
        return None
    if isinstance(value, (int, float)):
        return float(value)
    text = str(value).strip()
    if not text:
        return None

    m = RELTIME_RE.match(text)
    if m:
        hours = int(m.group("h") or 0)
        minutes = int(m.group("m"))
        seconds = int(m.group("s"))
        frac = float(f"0.{m.group('frac')}") if m.group("frac") else 0.0
        total = hours * 3600 + minutes * 60 + seconds + frac
        return -total if m.group("sign") else total

    try:
        return float(text)
    except ValueError:
        return None


def reltime_to_minutes(value, default=None):
    secs = reltime_to_seconds(value)
    if secs is None:
        return default
    return secs / 60.0


def parse_abstime(value):
    """Parse a CLICS absolute timestamp into an aware datetime, or None."""
    if not value:
        return None
    text = str(value).strip()
    # Python's fromisoformat is picky about 'Z' and about +HHMM offsets.
    text = re.sub(r"Z$", "+00:00", text)
    text = re.sub(r"([+-]\d{2})(\d{2})$", r"\1:\2", text)
    try:
        dt = datetime.fromisoformat(text)
    except ValueError:
        return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt


# ---------------------------------------------------------------------------
# Contest selection
# ---------------------------------------------------------------------------

def contest_window(contest):
    """Return (start, end) as aware datetimes, filling end from duration."""
    start = parse_abstime(contest.get("start_time"))
    end = parse_abstime(contest.get("end_time"))
    if end is None and start is not None:
        dur = reltime_to_seconds(contest.get("duration"))
        if dur is not None:
            end = start + timedelta(seconds=dur)
    return start, end


def contest_label(contest):
    return (
        contest.get("formal_name")
        or contest.get("name")
        or contest.get("shortname")
        or str(contest.get("id"))
    )


def pick_contest(contests):
    """Choose the contest a ceremony most likely wants.

    Preference order:
      1. the most recently *finished* contest,
      2. else the currently running one,
      3. else the one starting soonest / most recently defined.
    """
    now = datetime.now(timezone.utc)
    finished, running, other = [], [], []

    for c in contests:
        start, end = contest_window(c)
        if end is not None and end <= now:
            finished.append((end, c))
        elif start is not None and start <= now:
            running.append((start, c))
        else:
            other.append((start or now, c))

    if finished:
        finished.sort(key=lambda pair: pair[0])
        return finished[-1][1], "most recently finished"
    if running:
        running.sort(key=lambda pair: pair[0])
        return running[-1][1], "currently running"
    if other:
        other.sort(key=lambda pair: pair[0])
        return other[0][1], "next scheduled"
    return None, None


# ---------------------------------------------------------------------------
# Core export
# ---------------------------------------------------------------------------

def best_judgement_per_submission(judgements):
    """Map submission_id -> verdict string, or None when still unjudged.

    DOMjudge keeps every judging of a submission (rejudgings included), so we
    prefer the one flagged valid, falling back to the newest by id.
    """
    chosen = {}
    for j in judgements or []:
        sub_id = str(j.get("submission_id"))
        if sub_id == "None":
            continue
        valid = j.get("valid")
        # Sort key: valid judgings beat invalid ones, then newest wins.
        try:
            jid = int(j.get("id"))
        except (TypeError, ValueError):
            jid = 0
        key = (1 if valid in (True, None) else 0, jid)
        prev = chosen.get(sub_id)
        if prev is None or key > prev[0]:
            chosen[sub_id] = (key, j.get("judgement_type_id"))
    return {sid: verdict for sid, (_, verdict) in chosen.items()}


def resolve_problem_state(subs, freeze_sec, penalty_min, count_compile_error):
    """Work out one team's state on one problem.

    `subs` is a chronological list of dicts: {sec, verdict}.
    Returns (cell, pending_item, solved_flag, penalty_contribution).
    """
    attempts = 0            # counted failed attempts + the accepted one
    solve_sec = None
    attempts_at_solve = 0
    saw_unjudged = False
    last_freeze_sec = None
    any_in_freeze = False
    attempts_before_freeze = 0

    for s in subs:
        in_freeze = s["sec"] >= freeze_sec
        if in_freeze:
            any_in_freeze = True
            last_freeze_sec = s["sec"]

        verdict = s["verdict"]
        if verdict is None:
            # Never judged: by ICPC rules it does not score until judged.
            saw_unjudged = True
            continue
        if verdict == COMPILE_ERROR and not count_compile_error:
            continue

        attempts += 1
        if not in_freeze:
            attempts_before_freeze = attempts

        if verdict == ACCEPTED:
            solve_sec = s["sec"]
            attempts_at_solve = attempts
            break  # everything after the first AC is irrelevant

    solved_before_freeze = solve_sec is not None and solve_sec < freeze_sec

    if solved_before_freeze:
        minute = int(solve_sec // 60)
        cell = {"status": "ac", "tries": attempts_at_solve, "time": minute}
        contribution = minute + (attempts_at_solve - 1) * penalty_min
        return cell, None, True, contribution

    if any_in_freeze:
        # Hidden behind the freeze: the resolver will reveal this one.
        if solve_sec is not None:
            result = "AC"
            minute = int(solve_sec // 60)
            tries = attempts_at_solve
        else:
            result = "WA"
            minute = int((last_freeze_sec or 0) // 60)
            tries = max(attempts, 1)
        cell = {
            "status": "pending",
            "tries": tries,
            "time": minute,
            "finalResult": result,
        }
        pending = {
            "prob": None,  # filled in by caller
            "result": result,
            "time": minute,
            "attempts": tries,
            "revealAtSec": last_freeze_sec or 0,
        }
        return cell, pending, False, 0

    if attempts_before_freeze > 0 or attempts > 0:
        tries = attempts_before_freeze or attempts
        return {"status": "wa", "tries": tries, "time": 0}, None, False, 0

    if saw_unjudged:
        return {"status": "wa", "tries": 0, "time": 0}, None, False, 0

    return {"status": "unsubmitted", "tries": 0, "time": 0}, None, False, 0


def build_dataset(api, contest, args):
    cid = str(contest.get("id"))
    title = contest_label(contest)

    # --- problems -----------------------------------------------------------
    problems_raw = api.get(f"contests/{cid}/problems") or []
    if not problems_raw:
        print(f"[!] Contest '{cid}' has no problems.", file=sys.stderr)
        return None

    def prob_sort_key(item):
        idx, p = item
        ordinal = p.get("ordinal")
        if isinstance(ordinal, int):
            return (0, ordinal, idx)
        label = str(p.get("label") or "")
        # Natural sort so '10' lands after '9' when labels are numeric.
        if label.isdigit():
            return (1, int(label), idx)
        return (2, label, idx)

    ordered = sorted(enumerate(problems_raw), key=prob_sort_key)

    problems = []
    prob_by_id = {}
    for slot, (_, p) in enumerate(ordered):
        label = str(p.get("label") or chr(ord("A") + slot))
        pid = str(p.get("id"))
        rgb = p.get("rgb") or p.get("color")
        if isinstance(rgb, str) and re.fullmatch(r"#?[0-9A-Fa-f]{6}", rgb.strip()):
            color = rgb.strip()
            if not color.startswith("#"):
                color = "#" + color
        else:
            color = DEFAULT_COLORS[slot % len(DEFAULT_COLORS)]
        prob_by_id[pid] = label
        problems.append({
            "id": pid,
            "label": label,
            "name": p.get("name") or f"Problem {label}",
            "color": color,
        })
    labels = [p["label"] for p in problems]
    print(f"[✓] {len(problems)} problems: {', '.join(labels)}")

    # --- teams --------------------------------------------------------------
    teams_raw = api.get(f"contests/{cid}/teams") or []
    if not teams_raw:
        print(f"[!] Contest '{cid}' has no teams.", file=sys.stderr)
        return None

    # The official scoreboard already excludes jury/hidden categories, so use
    # it as the whitelist when it is available.
    whitelist = None
    scoreboard = api.get(f"contests/{cid}/scoreboard", quiet=True)
    if isinstance(scoreboard, dict) and scoreboard.get("rows"):
        whitelist = {
            str(r.get("team_id")) for r in scoreboard["rows"] if r.get("team_id") is not None
        }
        if not whitelist:
            whitelist = None

    teams = {}
    skipped = 0
    for t in teams_raw:
        tid = str(t.get("id"))
        if whitelist is not None and tid not in whitelist:
            skipped += 1
            continue
        if whitelist is None and t.get("hidden") is True:
            skipped += 1
            continue
        teams[tid] = {
            "id": tid,
            "name": t.get("display_name") or t.get("name") or f"Team {tid}",
            "affil": t.get("affiliation") or t.get("organization_id") or "",
            "problems": {lbl: {"status": "unsubmitted", "tries": 0, "time": 0} for lbl in labels},
            "frozenSolved": 0,
            "frozenPenalty": 0,
            "frozenRank": 0,
            "currentSolved": 0,
            "currentPenalty": 0,
            "currentRank": 0,
            "pendingQueue": [],
        }
    if skipped:
        print(f"[*] Skipped {skipped} non-scoreboard team(s) (jury/hidden).")
    if not teams:
        print("[!] Every team was filtered out; nothing to show.", file=sys.stderr)
        return None
    print(f"[✓] {len(teams)} teams on the scoreboard.")

    # --- freeze window ------------------------------------------------------
    duration_sec = reltime_to_seconds(contest.get("duration"))
    freeze_dur_sec = reltime_to_seconds(contest.get("scoreboard_freeze_duration"))

    if args.freeze_minutes is not None:
        freeze_dur_sec = args.freeze_minutes * 60.0

    if duration_sec is None:
        warn("Contest has no duration; treating all submissions as in-contest.")
        duration_sec = float("inf")

    if freeze_dur_sec is None or freeze_dur_sec <= 0:
        freeze_sec = float("inf")  # no freeze -> nothing to reveal
        warn(
            "This contest has no scoreboard freeze configured, so there is "
            "nothing hidden to reveal. Pass --freeze-minutes N to replay the "
            "last N minutes as a reveal."
        )
    else:
        freeze_sec = max(0.0, duration_sec - freeze_dur_sec)

    if freeze_sec == float("inf"):
        print("[*] No freeze: the board is shown final, with no reveal steps.")
    else:
        print(
            f"[*] Contest length {duration_sec / 60:.0f}m, "
            f"freeze at {freeze_sec / 60:.0f}m "
            f"(last {freeze_dur_sec / 60:.0f}m hidden)."
        )

    # --- penalty constant ---------------------------------------------------
    penalty_min = args.penalty
    if penalty_min is None:
        raw = contest.get("penalty_time")
        penalty_min = int(raw) if isinstance(raw, (int, float)) else None
    if penalty_min is None:
        cfg = api.get("config?name=penalty_time", quiet=True)
        if isinstance(cfg, dict) and isinstance(cfg.get("penalty_time"), (int, float, str)):
            try:
                penalty_min = int(cfg["penalty_time"])
            except (TypeError, ValueError):
                penalty_min = None
    if penalty_min is None:
        penalty_min = 20
        print("[*] Penalty per wrong try: 20m (DOMjudge default; not reported by API).")
    else:
        print(f"[✓] Penalty per wrong try: {penalty_min}m.")

    count_ce = args.compile_penalty
    if count_ce is None:
        cfg = api.get("config?name=compile_penalty", quiet=True)
        if isinstance(cfg, dict) and "compile_penalty" in cfg:
            count_ce = bool(cfg["compile_penalty"])
    if count_ce is None:
        count_ce = True  # DOMjudge default

    # --- submissions & judgements ------------------------------------------
    submissions = api.get(f"contests/{cid}/submissions") or []
    judgements = api.get(f"contests/{cid}/judgements") or []
    if not submissions:
        warn("No submissions returned for this contest.")
    verdicts = best_judgement_per_submission(judgements)

    grouped = {}
    out_of_window = 0
    unjudged = 0
    for s in submissions:
        tid = str(s.get("team_id"))
        pid = str(s.get("problem_id"))
        if tid not in teams or pid not in prob_by_id:
            continue
        sec = reltime_to_seconds(s.get("contest_time"))
        if sec is None:
            continue
        if sec < 0 or sec > duration_sec:
            out_of_window += 1
            continue
        verdict = verdicts.get(str(s.get("id")))
        if verdict is None:
            unjudged += 1
        grouped.setdefault((tid, prob_by_id[pid]), []).append(
            {"sec": sec, "verdict": verdict}
        )

    if out_of_window:
        print(f"[*] Ignored {out_of_window} submission(s) outside the contest window.")
    if unjudged:
        warn(
            f"{unjudged} submission(s) have no verdict yet; they are treated as "
            "not scoring. Let the judgehosts finish, then re-run this sync."
        )

    for (tid, label), subs in grouped.items():
        subs.sort(key=lambda s: s["sec"])
        team = teams[tid]
        cell, pending, solved, contribution = resolve_problem_state(
            subs, freeze_sec, penalty_min, count_ce
        )
        team["problems"][label] = cell
        if solved:
            team["frozenSolved"] += 1
            team["frozenPenalty"] += int(contribution)
        if pending:
            pending["prob"] = label
            team["pendingQueue"].append(pending)

    # Reveal order inside one team follows submission time.
    for team in teams.values():
        team["pendingQueue"].sort(key=lambda p: (p["revealAtSec"], p["prob"]))
        for p in team["pendingQueue"]:
            p.pop("revealAtSec", None)
        team["currentSolved"] = team["frozenSolved"]
        team["currentPenalty"] = team["frozenPenalty"]

    # --- rank on the frozen board ------------------------------------------
    teams_list = sorted(
        teams.values(),
        key=lambda t: (-t["frozenSolved"], t["frozenPenalty"], t["name"].lower()),
    )

    if args.min_solved > 0:
        before = len(teams_list)
        teams_list = [
            t for t in teams_list
            if t["frozenSolved"] >= args.min_solved or t["pendingQueue"]
        ]
        if len(teams_list) != before:
            print(f"[*] Dropped {before - len(teams_list)} team(s) below --min-solved.")

    if args.top and args.top > 0 and len(teams_list) > args.top:
        print(f"[*] Keeping the top {args.top} of {len(teams_list)} teams.")
        teams_list = teams_list[: args.top]

    for rank, t in enumerate(teams_list, start=1):
        t["frozenRank"] = rank
        t["currentRank"] = rank

    pending_total = sum(len(t["pendingQueue"]) for t in teams_list)
    print(f"[✓] {pending_total} hidden submission(s) to reveal during the ceremony.")

    start, end = contest_window(contest)
    return {
        "source": "domjudge",
        "contestTitle": title,
        "contestId": cid,
        "penaltyTime": penalty_min,
        "problems": problems,
        "teams": teams_list,
        "meta": {
            "generatedAt": datetime.now(timezone.utc).isoformat(timespec="seconds"),
            "startTime": start.isoformat() if start else None,
            "endTime": end.isoformat() if end else None,
            "durationMinutes": None if duration_sec == float("inf") else int(duration_sec // 60),
            "freezeAtMinutes": None if freeze_sec == float("inf") else int(freeze_sec // 60),
            "teamCount": len(teams_list),
            "pendingCount": pending_total,
            "warnings": list(WARNINGS),
        },
    }


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------

def main():
    ap = argparse.ArgumentParser(
        description="Export a DOMjudge contest for the scoreboard resolver presentation.",
    )
    ap.add_argument(
        "contest", nargs="?", default=os.environ.get("CONTEST_ID", ""),
        help="Contest id or shortname. Omit (or pass 'auto') to pick the most recently finished contest.",
    )
    ap.add_argument("--url", default=os.environ.get("DOMJUDGE_URL", "http://localhost:8080"))
    ap.add_argument("--user", default=os.environ.get("DOMJUDGE_USER", "admin"))
    ap.add_argument("--password", default=os.environ.get("DOMJUDGE_PASS", "admin1234"))
    ap.add_argument("--out", default=os.environ.get("PRESENTATION_DATA", DEFAULT_OUT))
    ap.add_argument("--list", action="store_true", help="List contests and exit.")
    ap.add_argument("--top", type=int, default=int(os.environ.get("PRESENTATION_TOP", "0") or 0),
                    help="Keep only the top N teams on the frozen board (0 = all).")
    ap.add_argument("--min-solved", type=int, default=0,
                    help="Drop teams below this solved count (teams with pending reveals are kept).")
    ap.add_argument("--penalty", type=int, default=None,
                    help="Penalty minutes per wrong try (default: ask the contest, else 20).")
    ap.add_argument("--freeze-minutes", type=int, default=None,
                    help="Override the freeze length, in minutes before the end.")
    ap.add_argument("--compile-penalty", dest="compile_penalty", action="store_true", default=None,
                    help="Count compile errors as failed attempts.")
    ap.add_argument("--no-compile-penalty", dest="compile_penalty", action="store_false",
                    help="Do not count compile errors as failed attempts.")
    ap.add_argument("--fixture-dir", default=None,
                    help="Read API responses from a directory of JSON files instead of HTTP (testing).")
    args = ap.parse_args()

    api = Api(args.url, args.user, args.password, fixture_dir=args.fixture_dir)

    where = args.fixture_dir or args.url
    print(f"[*] Reading DOMjudge at {where} (read-only)")

    contests = api.get("contests")
    if not contests:
        print("[!] Could not list contests. Is DOMjudge up and are the credentials right?",
              file=sys.stderr)
        return 2
    if isinstance(contests, dict):
        contests = [contests]

    if args.list:
        now = datetime.now(timezone.utc)
        print(f"\n{'ID':<14} {'STATE':<10} NAME")
        for c in contests:
            start, end = contest_window(c)
            if end is not None and end <= now:
                state = "finished"
            elif start is not None and start <= now:
                state = "running"
            else:
                state = "upcoming"
            print(f"{str(c.get('id')):<14} {state:<10} {contest_label(c)}")
        return 0

    wanted = (args.contest or "").strip()
    if wanted and wanted.lower() != "auto":
        contest = next(
            (c for c in contests
             if str(c.get("id")) == wanted or str(c.get("shortname")) == wanted),
            None,
        )
        if contest is None:
            contest = api.get(f"contests/{wanted}")
        if contest is None:
            print(f"[!] No contest '{wanted}'. Run with --list to see what exists.",
                  file=sys.stderr)
            return 1
        reason = "requested"
    else:
        contest, reason = pick_contest(contests)
        if contest is None:
            print("[!] No usable contest found.", file=sys.stderr)
            return 1

    print(f"[✓] Contest: {contest_label(contest)}  (id {contest.get('id')}, {reason})")

    data = build_dataset(api, contest, args)
    if data is None:
        return 1

    out = os.path.abspath(args.out)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    tmp = out + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
    os.replace(tmp, out)  # atomic, so the browser never reads a half-written file

    print(f"\n[✓] Wrote {out}")
    print(f"[✓] {data['meta']['teamCount']} teams, {len(data['problems'])} problems, "
          f"{data['meta']['pendingCount']} reveals.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
