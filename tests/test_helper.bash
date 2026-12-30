# shellcheck shell=bash
# Common setup for the Where am I test suite.
# Everything runs against a throwaway sandbox (HOME, XDG directories)
# with a private PATH for shims, so the suite works offline and
# regardless of the host's actual state.

bats_load_library bats-support
bats_load_library bats-assert

PROJECT_ROOT="$(cd -- "${BATS_TEST_DIRNAME}/.." && pwd)"
BASENAME=whereami

common_setup() {
  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
  export SHIM_STATE_DIR="${TEST_TMP}"
  export HOME="${TEST_TMP}/home"
  export XDG_CACHE_HOME="${TEST_TMP}/cache"
  export XDG_CONFIG_HOME="${TEST_TMP}/config"
  mkdir -p -- "${HOME}" "${XDG_CACHE_HOME}" "${XDG_CONFIG_HOME}" \
    "${TEST_TMP}/bin"
  export PATH="${TEST_TMP}/bin:${PATH}"
}

common_teardown() {
  rm -rf -- "${TEST_TMP}"
}

setup() { common_setup; }
teardown() { common_teardown; }

# Source the whole framework (defines __whereami
# and all supporting functions). The pushd mirrors the internal stub:
# libexec scripts source their siblings relative to the project root.
load_framework() {
  pushd "${PROJECT_ROOT}" > /dev/null || return 1
  # shellcheck source=libexec/whereami.bash
  source "libexec/whereami.bash"
  popd > /dev/null || return 1
}

# Source the daemon framework (defines __monitor_netlink_events
# and all supporting functions).
load_monitor_framework() {
  pushd "${PROJECT_ROOT}" > /dev/null || return 1
  # shellcheck source=libexec/monitor-netlink-events.bash
  source "libexec/monitor-netlink-events.bash"
  popd > /dev/null || return 1
}

# Read a profiles.json from stdin into the sandbox and point
# WHEREAMI_CONFIG / WHEREAMI_RUN_DIR at sandbox paths.
use_sandbox_profiles() {
  export WHEREAMI_CONFIG="${TEST_TMP}/profiles.json"
  export WHEREAMI_RUN_DIR="${TEST_TMP}/run"
  cat > "${WHEREAMI_CONFIG}"
  mkdir -p -- "${WHEREAMI_RUN_DIR}"
}

# Install a PATH shim; the body comes from stdin. Shims can record calls
# and steer their behavior through flag files in SHIM_STATE_DIR.
make_shim() { # <name>
  cat > "${TEST_TMP}/bin/$1"
  chmod +x "${TEST_TMP}/bin/$1"
}

# Shim for iproute2's ip. `ip monitor address` replays the scripted
# lines in SHIM_STATE_DIR/ip-events; with the ip-monitor-hang flag file
# it stays silent instead, with ip-monitor-slow it emits one line every
# 0.5s. Address queries (`ip -6 -o addr show to PREFIX scope global`)
# match the addresses in SHIM_STATE_DIR/ip-addresses by leading
# hextets (test data uses uncompressed prefixes). JSON address listings
# (`ip -o --json addr show scope global up`) are synthesized from
# `dev family addr/prefixlen` lines in SHIM_STATE_DIR/ip-addr-show,
# including the empty addr_info and {} entries real ip emits for
# address-less interfaces.
make_ip_shim() {
  : > "${SHIM_STATE_DIR}/ip-addresses"
  : > "${SHIM_STATE_DIR}/ip-events"
  : > "${SHIM_STATE_DIR}/ip-addr-show"
  make_shim ip <<'EOF'
#!/bin/bash
set -eu
case "${1:-}" in
  monitor)
    if [[ -e "${SHIM_STATE_DIR}/ip-monitor-hang" ]]; then
      sleep 5
    elif [[ -e "${SHIM_STATE_DIR}/ip-monitor-slow" ]]; then
      while IFS= read -r line; do
        printf '%s\n' "${line}"
        sleep 0.5
      done < "${SHIM_STATE_DIR}/ip-events"
    else
      cat "${SHIM_STATE_DIR}/ip-events"
    fi
    ;;
  -o)
    json='[{"addr_info":[]}'
    while read -r dev family addr; do
      [[ -n "${dev}" ]] || continue
      json+=",{\"addr_info\":[{\"dev\":\"${dev}\",\"family\":\"${family}\","
      json+="\"local\":\"${addr%/*}\",\"prefixlen\":${addr#*/},\"scope\":\"global\"},{}]}"
    done < "${SHIM_STATE_DIR}/ip-addr-show"
    printf '%s,{}]\n' "${json}"
    ;;
  -6)
    prefix=''
    args=("$@")
    for ((i = 0; i < ${#args[@]}; i++)); do
      if [[ ${args[i]} == to ]]; then prefix=${args[i + 1]}; fi
    done
    prefix=${prefix%%/*}
    prefix=${prefix%::}
    while IFS= read -r addr; do
      [[ -n "${addr}" ]] || continue
      case "${addr}" in
        "${prefix}"*) printf '3: wlan0    inet6 %s scope global\n' "${addr}" ;;
      esac
    done < "${SHIM_STATE_DIR}/ip-addresses"
    ;;
esac
EOF
}

# Shim for systemd-run: records every invocation, one line per call.
make_systemd_run_shim() {
  make_shim systemd-run <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >> "${SHIM_STATE_DIR}/systemd-run.log"
EOF
}
