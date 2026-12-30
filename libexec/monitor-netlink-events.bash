source libexec/constants.bash
source libexec/options.bash
source libexec/profiles.bash

# Anchor units refuse manual start/stop (RefuseManualStart= and
# RefuseManualStop= in whereami@.service), so the daemon requests them
# by dependency instead: an ephemeral unit that pulls the anchor in
# (Wants=) or conflicts it away (Conflicts=), then vanishes.
function monitor_start_anchor {
  local unit=$1
  systemd-run --quiet --collect \
    --property="Description=Where am I: start ${unit}" \
    --property="Wants=${unit}" \
    -- /usr/bin/true \
    || echo >&2 "whereami: warning: failed to start ${unit}"
}

function monitor_stop_anchor {
  local unit=$1
  systemd-run --quiet --collect \
    --property="Description=Where am I: stop ${unit}" \
    --property="Conflicts=${unit}" \
    --property="After=${unit}" \
    -- /usr/bin/true \
    || echo >&2 "whereami: warning: failed to stop ${unit}"
}

# Applies a profile state: maintains the marker file and the
# whereami@<profile>.service anchor unit that other units can bind to.
function monitor_apply_state {
  local name=$1 active=$2
  local marker="${WHEREAMI_RUN_DIR}/${name}"
  local unit="whereami@${name}.service"
  if (( active )); then
    # Create the marker before starting the anchor so that conditions
    # on bound units already pass when the anchor becomes active.
    : > "${marker}"
    monitor_start_anchor "${unit}"
    echo "whereami: profile ${name} detected"
  else
    # Remove the marker before stopping the anchor so that in-flight
    # automount-triggered mount attempts fail their condition fast.
    rm -f -- "${marker}"
    monitor_stop_anchor "${unit}"
    echo "whereami: profile ${name} no longer detected"
  fi
}

# Re-evaluates all profiles and applies state transitions only.
function monitor_reconcile {
  local name active current
  for name in "${PROFILE_NAMES[@]}"; do
    if profile_is_active "${name}"; then active=1; else active=0; fi
    if [[ -e "${WHEREAMI_RUN_DIR}/${name}" ]]; then
      current=1
    else
      current=0
    fi
    if (( active != current )); then
      monitor_apply_state "${name}" "${active}"
    fi
  done
}

# Brings markers and anchor units in sync with the current detection
# state, unconditionally. Runs at startup so that state heals after
# daemon restarts (markers in /run persist across restarts), and
# removes markers of profiles that are no longer configured.
function monitor_startup_sync {
  local name marker
  for marker in "${WHEREAMI_RUN_DIR}"/*; do
    [[ -e "${marker}" ]] || continue
    name=${marker##*/}
    if [[ -z ${PROFILE_PRETTY[${name}]+x} ]]; then
      rm -f -- "${marker}"
      monitor_stop_anchor "whereami@${name}.service"
      echo "whereami: removed stale profile ${name}"
    fi
  done
  for name in "${PROFILE_NAMES[@]}"; do
    if profile_is_active "${name}"; then
      monitor_apply_state "${name}" 1
    else
      monitor_apply_state "${name}" 0
    fi
  done
}

# Validates the numeric settings before they reach `read -t`.
function monitor_validate_settings {
  local setting
  for setting in WHEREAMI_RECHECK_INTERVAL WHEREAMI_DEBOUNCE; do
    if [[ ! ${!setting} =~ ^[0-9]+([.][0-9]+)?$ ]]; then
      echo >&2 "whereami: ${setting} must be a non-negative number"
      return 1
    fi
  done
}

# Loads the configuration and fails fast on ULA prefixes that iproute2
# cannot parse, so typos surface at startup instead of silently
# keeping a profile inactive.
function monitor_load_profiles {
  load_profiles || return 1
  local i
  for i in "${!PROFILE_CRITERION_TYPES[@]}"; do
    if [[ ${PROFILE_CRITERION_TYPES[i]} == ula ]]; then
      if ! ip -6 -o addr show to "${PROFILE_CRITERION_VALUES[i]}" \
        scope global > /dev/null; then
        echo >&2 "whereami: invalid ULA prefix: ${PROFILE_CRITERION_VALUES[i]}"
        return 1
      fi
    fi
  done
}

# Watches netlink address events. Any event merely triggers a full
# re-evaluation (reconciliation); event payloads are never parsed.
# A timeout doubles as a safety net against lost netlink events.
# When `ip monitor` exits, the daemon exits non-zero so that systemd
# restarts it (Restart=on-failure).
function monitor_loop {
  local rc
  while :; do
    if read -t "${WHEREAMI_RECHECK_INTERVAL}" -r _; then
      # Coalesce event bursts into a single evaluation pass.
      while read -t "${WHEREAMI_DEBOUNCE}" -r _; do :; done
      monitor_reconcile
    else
      rc=$?
      if (( rc > 128 )); then
        monitor_reconcile
      else
        echo >&2 'whereami: ip monitor exited unexpectedly'
        return 1
      fi
    fi
  done < <(ip monitor address)
}

function __monitor_netlink_events {
  parse_options "$@" || return 1
  monitor_validate_settings || return 1
  if [[ ! -e "${WHEREAMI_CONFIG}" ]]; then
    echo "whereami: no configuration at ${WHEREAMI_CONFIG}; nothing to do"
    return 0
  fi
  monitor_load_profiles || return 1
  mkdir -p -- "${WHEREAMI_RUN_DIR}" || return 1
  monitor_startup_sync
  echo "whereami: monitoring netlink address events" \
    "(safety-net recheck every ${WHEREAMI_RECHECK_INTERVAL}s)"
  monitor_loop
}

export -f __monitor_netlink_events
