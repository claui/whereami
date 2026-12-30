#!/usr/bin/env bats
# shellcheck shell=bash
# Daemon behavior: reconciliation, startup sync, and the monitor loop.
# ip and systemctl are shimmed; the suite stays hermetic.

load test_helper

setup_home_profile() {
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
}

@test "reconcile activates a detected profile" {
  setup_home_profile
  printf '%s\n' 'fd00:1234:5678:1:2:3:4:5/64' \
    > "${SHIM_STATE_DIR}/ip-addresses"
  load_monitor_framework
  load_profiles
  monitor_reconcile
  [ -e "${WHEREAMI_RUN_DIR}/home-network" ]
  run grep -F 'Wants=whereami@home-network.service' \
    "${SHIM_STATE_DIR}/systemd-run.log"
  assert_success
}

@test "reconcile deactivates a profile that went away" {
  setup_home_profile
  touch "${WHEREAMI_RUN_DIR}/home-network"
  load_monitor_framework
  load_profiles
  monitor_reconcile
  [ ! -e "${WHEREAMI_RUN_DIR}/home-network" ]
  run grep -F 'Conflicts=whereami@home-network.service' \
    "${SHIM_STATE_DIR}/systemd-run.log"
  assert_success
}

@test "reconcile acts on transitions only" {
  setup_home_profile
  printf '%s\n' 'fd00:1234:5678:1:2:3:4:5/64' \
    > "${SHIM_STATE_DIR}/ip-addresses"
  load_monitor_framework
  load_profiles
  monitor_reconcile
  monitor_reconcile
  run grep -cF 'Wants=whereami@home-network.service' \
    "${SHIM_STATE_DIR}/systemd-run.log"
  assert_success
  assert_output '1'
}

@test "all criteria must match for a profile to be active" {
  use_sandbox_profiles <<'EOF'
{
  "home-network": {
    "pretty": "Home network",
    "when": [
      { "ula": "fd00:1234:5678::/48" },
      { "ula": "fd00:aaaa:bbbb::/48" }
    ]
  }
}
EOF
  make_ip_shim
  make_systemd_run_shim
  printf '%s\n' 'fd00:1234:5678:1:2:3:4:5/64' \
    > "${SHIM_STATE_DIR}/ip-addresses"
  load_monitor_framework
  load_profiles
  monitor_reconcile
  [ ! -e "${WHEREAMI_RUN_DIR}/home-network" ]
  printf '%s\n' 'fd00:aaaa:bbbb:1:2:3:4:5/64' \
    >> "${SHIM_STATE_DIR}/ip-addresses"
  monitor_reconcile
  [ -e "${WHEREAMI_RUN_DIR}/home-network" ]
}

@test "startup sync heals anchor state after a daemon restart" {
  setup_home_profile
  printf '%s\n' 'fd00:1234:5678:1:2:3:4:5/64' \
    > "${SHIM_STATE_DIR}/ip-addresses"
  touch "${WHEREAMI_RUN_DIR}/home-network"
  load_monitor_framework
  load_profiles
  monitor_startup_sync
  run grep -F 'Wants=whereami@home-network.service' \
    "${SHIM_STATE_DIR}/systemd-run.log"
  assert_success
}

@test "startup sync removes markers of unconfigured profiles" {
  setup_home_profile
  touch "${WHEREAMI_RUN_DIR}/old-profile"
  load_monitor_framework
  load_profiles
  monitor_startup_sync
  [ ! -e "${WHEREAMI_RUN_DIR}/old-profile" ]
  run grep -F 'Conflicts=whereami@old-profile.service' \
    "${SHIM_STATE_DIR}/systemd-run.log"
  assert_success
}

@test "daemon exits non-zero when ip monitor reaches EOF" {
  setup_home_profile
  printf '%s\n' 'fd00:1234:5678:1:2:3:4:5/64' \
    > "${SHIM_STATE_DIR}/ip-addresses"
  printf '%s\n' 'event one' 'event two' > "${SHIM_STATE_DIR}/ip-events"
  load_monitor_framework
  run __monitor_netlink_events
  assert_failure 1
  [ -e "${WHEREAMI_RUN_DIR}/home-network" ]
  run grep -cF 'Wants=whereami@home-network.service' \
    "${SHIM_STATE_DIR}/systemd-run.log"
  assert_success
  assert_output '1'
}

@test "netlink events trigger re-evaluation" {
  setup_home_profile
  touch "${SHIM_STATE_DIR}/ip-monitor-slow"
  printf '%s\n' 'event one' 'event two' 'event three' \
    > "${SHIM_STATE_DIR}/ip-events"
  export WHEREAMI_RECHECK_INTERVAL=30
  export WHEREAMI_DEBOUNCE=0.1
  # The address appears after the first evaluation pass.
  (
    sleep 0.3
    printf '%s\n' 'fd00:1234:5678:1:2:3:4:5/64' \
      > "${SHIM_STATE_DIR}/ip-addresses"
  ) &
  run timeout 5 "${PROJECT_ROOT}/bin/monitor-netlink-events"
  assert_failure 1
  [ -e "${WHEREAMI_RUN_DIR}/home-network" ]
  run grep -F 'Wants=whereami@home-network.service' \
    "${SHIM_STATE_DIR}/systemd-run.log"
  assert_success
}

@test "safety-net timeout re-evaluates without netlink events" {
  setup_home_profile
  touch "${SHIM_STATE_DIR}/ip-monitor-hang"
  export WHEREAMI_RECHECK_INTERVAL=0.3
  export WHEREAMI_DEBOUNCE=0.1
  (
    sleep 0.5
    printf '%s\n' 'fd00:1234:5678:1:2:3:4:5/64' \
      > "${SHIM_STATE_DIR}/ip-addresses"
  ) &
  run timeout 1.5 "${PROJECT_ROOT}/bin/monitor-netlink-events"
  assert_failure 124
  [ -e "${WHEREAMI_RUN_DIR}/home-network" ]
  run grep -F 'Wants=whereami@home-network.service' \
    "${SHIM_STATE_DIR}/systemd-run.log"
  assert_success
}

@test "missing configuration is not an error for the daemon" {
  load_monitor_framework
  export WHEREAMI_CONFIG="${TEST_TMP}/does-not-exist.json"
  run __monitor_netlink_events
  assert_success
  assert_output --partial 'no configuration'
}

@test "invalid configuration fails the daemon" {
  use_sandbox_profiles <<'EOF'
{ broken
EOF
  make_ip_shim
  load_monitor_framework
  run __monitor_netlink_events
  assert_failure
}

setup_mobile_profile() {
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
}

@test "iface criterion activates a profile when a matching interface has an address" {
  setup_mobile_profile
  printf '%s\n' 'wwan0 inet 10.80.139.129/30' \
    > "${SHIM_STATE_DIR}/ip-addr-show"
  load_monitor_framework
  load_profiles
  monitor_reconcile
  [ -e "${WHEREAMI_RUN_DIR}/mobile-data" ]
  run grep -F 'Wants=whereami@mobile-data.service' \
    "${SHIM_STATE_DIR}/systemd-run.log"
  assert_success
}

@test "iface criterion ignores interfaces that do not match the glob" {
  setup_mobile_profile
  printf '%s\n' 'wlan0 inet 192.168.0.86/24' \
    > "${SHIM_STATE_DIR}/ip-addr-show"
  load_monitor_framework
  load_profiles
  monitor_reconcile
  [ ! -e "${WHEREAMI_RUN_DIR}/mobile-data" ]
}

@test "iface criterion deactivates a profile when the address goes away" {
  setup_mobile_profile
  printf '%s\n' 'wwan0 inet6 2a01:599:443:8588::1/64' \
    > "${SHIM_STATE_DIR}/ip-addr-show"
  load_monitor_framework
  load_profiles
  monitor_reconcile
  [ -e "${WHEREAMI_RUN_DIR}/mobile-data" ]
  : > "${SHIM_STATE_DIR}/ip-addr-show"
  monitor_reconcile
  [ ! -e "${WHEREAMI_RUN_DIR}/mobile-data" ]
  run grep -F 'Conflicts=whereami@mobile-data.service' \
    "${SHIM_STATE_DIR}/systemd-run.log"
  assert_success
}

@test "ula and iface criteria must both match" {
  use_sandbox_profiles <<'EOF'
{
  "home-wifi": {
    "pretty": "Home wi-fi",
    "when": [
      { "ula": "fd00:1234:5678::/48" },
      { "iface": "wlan*" }
    ]
  }
}
EOF
  make_ip_shim
  make_systemd_run_shim
  printf '%s\n' 'fd00:1234:5678:1:2:3:4:5/64' \
    > "${SHIM_STATE_DIR}/ip-addresses"
  load_monitor_framework
  load_profiles
  monitor_reconcile
  [ ! -e "${WHEREAMI_RUN_DIR}/home-wifi" ]
  printf '%s\n' 'wlan0 inet6 fd00:1234:5678:1:2:3:4:5/64' \
    > "${SHIM_STATE_DIR}/ip-addr-show"
  monitor_reconcile
  [ -e "${WHEREAMI_RUN_DIR}/home-wifi" ]
}
