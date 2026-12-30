#!/usr/bin/env bats
# shellcheck shell=bash
# End-to-end tests through the real bin/ stubs.
# Each test cd's into the sandbox first, proving the tools are
# independent of the working directory they are invoked from.

load test_helper

setup() {
  common_setup
  cd "${TEST_TMP}" || return 1
}

@test "stub lists profiles from any working directory" {
  use_sandbox_profiles <<'EOF'
{
  "home-network": {
    "pretty": "Home",
    "when": [ { "ula": "fd00:1234:5678::/48" } ]
  },
  "train-wifi": {
    "pretty": "Train",
    "when": [ { "ula": "fd00:cccc:dddd::/48" } ]
  }
}
EOF
  touch "${WHEREAMI_RUN_DIR}/home-network"
  run "${PROJECT_ROOT}/bin/whereami"
  assert_success
  assert_output 'Active profiles
===============
Home   detected

Inactive profiles
=================
Train  not detected'
}

@test "--version works through the stub" {
  run "${PROJECT_ROOT}/bin/whereami" --version
  assert_success
  assert_output --partial 'whereami v0.1.0'
}

@test "unknown options fail through the stub" {
  run "${PROJECT_ROOT}/bin/whereami" --bogus
  assert_failure
  assert_output --partial 'Unknown option'
}

@test "monitor stub detects a profile end to end" {
  use_sandbox_profiles <<'EOF'
{
  "home-network": {
    "pretty": "Home network",
    "when": [ { "ula": "fd00:1234:5678::/48" } ]
  }
}
EOF
  make_ip_shim
  make_systemd_run_shim
  printf '%s\n' 'fd00:1234:5678:1:2:3:4:5/64' \
    > "${SHIM_STATE_DIR}/ip-addresses"
  printf '%s\n' 'event one' > "${SHIM_STATE_DIR}/ip-events"
  run timeout 5 "${PROJECT_ROOT}/bin/monitor-netlink-events"
  assert_failure 1
  assert_output --partial 'profile home-network detected'
  [ -e "${WHEREAMI_RUN_DIR}/home-network" ]
  run grep -F 'Wants=whereami@home-network.service' \
    "${SHIM_STATE_DIR}/systemd-run.log"
  assert_success
}

@test "monitor stub exits cleanly without configuration" {
  export WHEREAMI_CONFIG="${TEST_TMP}/does-not-exist.json"
  run "${PROJECT_ROOT}/bin/monitor-netlink-events"
  assert_success
  assert_output --partial 'no configuration'
}

@test "monitor stub detects an iface profile end to end" {
  use_sandbox_profiles <<'EOF'
{
  "mobile-data": {
    "pretty": "Mobile data",
    "when": [ { "iface": "wwan*" } ]
  }
}
EOF
  make_ip_shim
  make_systemd_run_shim
  printf '%s\n' 'wwan0 inet 10.80.139.129/30' \
    > "${SHIM_STATE_DIR}/ip-addr-show"
  printf '%s\n' 'event one' > "${SHIM_STATE_DIR}/ip-events"
  run timeout 5 "${PROJECT_ROOT}/bin/monitor-netlink-events"
  assert_failure 1
  assert_output --partial 'profile mobile-data detected'
  [ -e "${WHEREAMI_RUN_DIR}/mobile-data" ]
  run grep -F 'Wants=whereami@mobile-data.service' \
    "${SHIM_STATE_DIR}/systemd-run.log"
  assert_success
}

# Regression tests for the tty detection: bats' `run` captures stdout
# through a pipe, so a pty via script(1) is needed to exercise auto
# mode. A command substitution around the tty check would silently
# disable coloring here.

setup_tty_profiles() {
  use_sandbox_profiles <<'EOF'
{
  "home-network": {
    "pretty": "Home",
    "when": [ { "ula": "fd00:1234:5678::/48" } ]
  }
}
EOF
  touch "${WHEREAMI_RUN_DIR}/home-network"
  unset NO_COLOR WHEREAMI_COLOR
}

@test "auto mode highlights detected on a tty" {
  setup_tty_profiles
  export TERM=xterm
  run script -qec "${PROJECT_ROOT}/bin/whereami" /dev/null
  assert_success
  assert_output --partial $'\033[32mdetected\033[0m'
}

@test "NO_COLOR suppresses highlighting on a tty" {
  setup_tty_profiles
  export TERM=xterm NO_COLOR=1
  run script -qec "${PROJECT_ROOT}/bin/whereami" /dev/null
  assert_success
  refute_output --partial $'\033['
}

@test "TERM=dumb suppresses highlighting on a tty" {
  setup_tty_profiles
  export TERM=dumb
  run script -qec "${PROJECT_ROOT}/bin/whereami" /dev/null
  assert_success
  refute_output --partial $'\033['
}
