#!/usr/bin/env bats
# shellcheck shell=bash
# CLI listing behavior.

load test_helper

setup_profiles() {
  use_sandbox_profiles <<'EOF'
{
  "home-network": {
    "pretty": "Home",
    "when": [ { "ula": "fd00:1234:5678::/48" } ]
  },
  "beach-apartment": {
    "pretty": "Beach",
    "when": [ { "ula": "fd00:aaaa:bbbb::/48" } ]
  },
  "train-wifi": {
    "pretty": "Train",
    "when": [ { "ula": "fd00:cccc:dddd::/48" } ]
  }
}
EOF
}

@test "listing sorts by active status then lexicographically" {
  setup_profiles
  touch "${WHEREAMI_RUN_DIR}/home-network"
  load_framework
  run __whereami
  assert_success
  assert_output 'Active profiles
===============
Home   detected

Inactive profiles
=================
Beach  not detected
Train  not detected'
}

@test "without markers all profiles are inactive" {
  setup_profiles
  load_framework
  run __whereami
  assert_success
  assert_output 'Active profiles
===============

Inactive profiles
=================
Beach  not detected
Home   not detected
Train  not detected'
}

@test "missing run directory lists all profiles as inactive" {
  setup_profiles
  rm -rf -- "${WHEREAMI_RUN_DIR}"
  load_framework
  run __whereami
  assert_success
  assert_output --partial 'Home   not detected'
}

@test "empty configuration prints empty sections" {
  use_sandbox_profiles <<'EOF'
{}
EOF
  load_framework
  run __whereami
  assert_success
  assert_output 'Active profiles
===============

Inactive profiles
================='
}

@test "invalid configuration fails the listing" {
  use_sandbox_profiles <<'EOF'
{ broken
EOF
  load_framework
  run __whereami
  assert_failure
  assert_output --partial 'cannot load profiles'
}

@test "main function tolerates positional arguments" {
  setup_profiles
  load_framework
  run __whereami foo bar
  assert_success
  assert_output --partial 'Active profiles'
}

@test "WHEREAMI_COLOR=always highlights only the word detected" {
  setup_profiles
  touch "${WHEREAMI_RUN_DIR}/home-network"
  load_framework
  export WHEREAMI_COLOR=always
  run __whereami
  assert_success
  assert_output --partial $'Home   \033[32mdetected\033[0m'
  assert_output --partial 'Beach  not detected'
  refute_output --partial $'\033[32mnot detected'
}

@test "WHEREAMI_COLOR=always overrides NO_COLOR" {
  setup_profiles
  touch "${WHEREAMI_RUN_DIR}/home-network"
  load_framework
  export WHEREAMI_COLOR=always NO_COLOR=1
  run __whereami
  assert_success
  assert_output --partial $'\033[32mdetected\033[0m'
}

@test "WHEREAMI_COLOR=never suppresses highlighting" {
  setup_profiles
  touch "${WHEREAMI_RUN_DIR}/home-network"
  load_framework
  export WHEREAMI_COLOR=never
  run __whereami
  assert_success
  refute_output --partial $'\033['
}

@test "auto mode without a tty produces plain output" {
  setup_profiles
  touch "${WHEREAMI_RUN_DIR}/home-network"
  load_framework
  run __whereami
  assert_success
  refute_output --partial $'\033['
}
