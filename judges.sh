#!/usr/bin/env bash
# ==============================================================================
# Judgehost sizing helper — sourced by start-contest*.sh (not meant to be run).
#
# Decides how many judgehosts to start and which CPU core each one is pinned to,
# based on the machine's core count, then persists the pinning in .env so that
# docker-compose.yml (cpuset: ${JUDGE_CPUSET_N}) matches.
#
# Rule (defaults):
#   reserved cores = max(2, cores / 3)      -> left to the OS, DOMserver, MariaDB
#   judgehosts     = min(8, cores - reserved)
#   judge i runs on core (reserved + i - 1)
#   12 cores -> 8 judges on cores 4-11 (same as before)
#    8 cores -> 6 judges on cores 2-7
#    4 cores -> 2 judges on cores 2-3
#
# Optional overrides in .env (or exported in the shell):
#   JUDGE_COUNT=4             number of judgehosts to start (1-8)
#   JUDGE_RESERVED_CORES=3    cores kept free for everything else
#
# After configure_judges() these globals are set:
#   JUDGE_COUNT_ACTIVE   number of judgehosts that will be started
#   JUDGE_SERVICES       compose service names, e.g. "dj-judgehost-1 dj-judgehost-2"
#   JUDGE_CORES_LABEL    human-readable core list, e.g. "2-7"
# ==============================================================================

MAX_JUDGES=8

# upsert_env KEY VALUE FILE — set KEY=VALUE in FILE, appending if missing.
upsert_env() {
  local key="$1" value="$2" file="$3"
  if grep -q "^${key}=" "${file}" 2>/dev/null; then
    sed -i "s|^${key}=.*|${key}=${value}|" "${file}"
  else
    printf '%s=%s\n' "${key}" "${value}" >> "${file}"
  fi
}

# read_env KEY FILE — print KEY's value from FILE (empty if absent).
read_env() {
  grep -E "^${1}=" "${2}" 2>/dev/null | tail -n1 | cut -d= -f2- || true
}

configure_judges() {
  local env_file="$1"
  local cores reserved count available i core

  cores=$(nproc 2>/dev/null || echo 4)

  reserved="${JUDGE_RESERVED_CORES:-$(read_env JUDGE_RESERVED_CORES "${env_file}")}"
  if [ -z "${reserved}" ]; then
    reserved=$(( cores / 3 ))
    if [ "${reserved}" -lt 2 ]; then reserved=2; fi
  fi
  # Always keep at least one core for judging.
  if [ "${reserved}" -ge "${cores}" ]; then
    if [ "${cores}" -gt 1 ]; then reserved=$(( cores - 1 )); else reserved=0; fi
  fi
  available=$(( cores - reserved ))

  count="${JUDGE_COUNT:-$(read_env JUDGE_COUNT "${env_file}")}"
  if [ -z "${count}" ]; then count="${available}"; fi
  if [ "${count}" -gt "${MAX_JUDGES}" ]; then count="${MAX_JUDGES}"; fi
  if [ "${count}" -lt 1 ]; then count=1; fi
  if [ "${count}" -gt "${available}" ]; then
    echo -e "${YELLOW:-}[!] JUDGE_COUNT=${count} is more than the ${available} cores available for judging;" \
            "some judgehosts will share cores and timings may be unreliable.${NC:-}"
  fi

  JUDGE_COUNT_ACTIVE="${count}"
  JUDGE_SERVICES=""
  local first_core="" last_core=""
  for (( i = 1; i <= MAX_JUDGES; i++ )); do
    if [ "${i}" -le "${count}" ]; then
      core=$(( (reserved + i - 1) % cores ))
      upsert_env "JUDGE_CPUSET_${i}" "${core}" "${env_file}"
      JUDGE_SERVICES="${JUDGE_SERVICES} dj-judgehost-${i}"
      if [ -z "${first_core}" ]; then first_core="${core}"; fi
      last_core="${core}"
    else
      # Unused slot: leave it unpinned so a plain `docker compose up` never fails.
      upsert_env "JUDGE_CPUSET_${i}" "" "${env_file}"
    fi
  done
  JUDGE_SERVICES="${JUDGE_SERVICES# }"

  if [ "${first_core}" = "${last_core}" ]; then
    JUDGE_CORES_LABEL="${first_core}"
  else
    JUDGE_CORES_LABEL="${first_core}-${last_core}"
  fi

  export JUDGE_COUNT_ACTIVE JUDGE_SERVICES JUDGE_CORES_LABEL
  local i2
  for (( i2 = 1; i2 <= MAX_JUDGES; i2++ )); do
    export "JUDGE_CPUSET_${i2}=$(read_env "JUDGE_CPUSET_${i2}" "${env_file}")"
  done
}

# judges_running_count — how many of the selected judgehost containers are running.
judges_running_count() {
  local running=0 svc state
  for svc in ${JUDGE_SERVICES}; do
    state=$(docker inspect --format '{{.State.Status}}' "${svc}" 2>/dev/null || echo "unknown")
    if [ "${state}" = "running" ]; then running=$(( running + 1 )); fi
  done
  echo "${running}"
}
