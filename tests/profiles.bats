#!/usr/bin/env bats
# shellcheck shell=bash
# Configuration parsing and validation.

load test_helper

@test "valid configuration loads profiles and criteria" {
  use_sandbox_profiles <<'EOF'
{
  "home-network": {
    "pretty": "Home network",
    "when": [
      { "ula": "fd00:1234:5678::/48" }
    ]
  }
}
EOF
  load_framework
  load_profiles
  [ "${PROFILE_NAMES[*]}" = 'home-network' ]
  [ "${PROFILE_PRETTY[home-network]}" = 'Home network' ]
  [ "${#PROFILE_CRITERION_NAMES[@]}" -eq 1 ]
  [ "${PROFILE_CRITERION_NAMES[0]}" = 'home-network' ]
  [ "${PROFILE_CRITERION_TYPES[0]}" = 'ula' ]
  [ "${PROFILE_CRITERION_VALUES[0]}" = 'fd00:1234:5678::/48' ]
}

@test "multiple profiles and criteria are loaded in order" {
  use_sandbox_profiles <<'EOF'
{
  "home-network": {
    "pretty": "Home network",
    "when": [
      { "ula": "fd00:1234:5678::/48" },
      { "ula": "fd00:aaaa:bbbb::/48" }
    ]
  },
  "train-wifi": {
    "pretty": "Train wi-fi",
    "when": [
      { "ula": "fd00:cccc:dddd::/48" }
    ]
  }
}
EOF
  load_framework
  load_profiles
  [ "${PROFILE_NAMES[*]}" = 'home-network train-wifi' ]
  [ "${#PROFILE_CRITERION_NAMES[@]}" -eq 3 ]
  [ "${PROFILE_CRITERION_VALUES[1]}" = 'fd00:aaaa:bbbb::/48' ]
  [ "${PROFILE_CRITERION_NAMES[2]}" = 'train-wifi' ]
}

@test "empty configuration object loads zero profiles" {
  use_sandbox_profiles <<'EOF'
{}
EOF
  load_framework
  run load_profiles
  assert_success
}

@test "missing configuration file is rejected" {
  load_framework
  export WHEREAMI_CONFIG="${TEST_TMP}/does-not-exist.json"
  run load_profiles
  assert_failure
  assert_output --partial 'cannot load profiles'
}

@test "invalid JSON is rejected" {
  use_sandbox_profiles <<'EOF'
{ not json
EOF
  load_framework
  run load_profiles
  assert_failure
  assert_output --partial 'cannot load profiles'
}

@test "non-object top level is rejected" {
  use_sandbox_profiles <<'EOF'
[]
EOF
  load_framework
  run load_profiles
  assert_failure
  assert_output --partial 'top level must be a JSON object'
}

@test "invalid profile name is rejected" {
  use_sandbox_profiles <<'EOF'
{
  "Home Network": {
    "pretty": "Home network",
    "when": [ { "ula": "fd00:1234:5678::/48" } ]
  }
}
EOF
  load_framework
  run load_profiles
  assert_failure
  assert_output --partial 'profile name must match'
}

@test "missing pretty name is rejected" {
  use_sandbox_profiles <<'EOF'
{
  "home-network": {
    "when": [ { "ula": "fd00:1234:5678::/48" } ]
  }
}
EOF
  load_framework
  run load_profiles
  assert_failure
  assert_output --partial 'pretty must be a non-empty string'
}

@test "empty when array is rejected" {
  use_sandbox_profiles <<'EOF'
{
  "home-network": {
    "pretty": "Home network",
    "when": []
  }
}
EOF
  load_framework
  run load_profiles
  assert_failure
  assert_output --partial 'when must be a non-empty array'
}

@test "unknown criterion is rejected" {
  use_sandbox_profiles <<'EOF'
{
  "home-network": {
    "pretty": "Home network",
    "when": [ { "ssid": "MyHomeSSID" } ]
  }
}
EOF
  load_framework
  run load_profiles
  assert_failure
  assert_output --partial 'unknown criterion: ssid'
}

@test "criterion with two keys is rejected" {
  use_sandbox_profiles <<'EOF'
{
  "home-network": {
    "pretty": "Home network",
    "when": [ { "ula": "fd00:1234:5678::/48", "ssid": "x" } ]
  }
}
EOF
  load_framework
  run load_profiles
  assert_failure
  assert_output --partial 'exactly one key'
}

@test "ULA outside fc00::/7 is rejected" {
  use_sandbox_profiles <<'EOF'
{
  "home-network": {
    "pretty": "Home network",
    "when": [ { "ula": "2001:db8::/32" } ]
  }
}
EOF
  load_framework
  run load_profiles
  assert_failure
  assert_output --partial 'must be a ULA prefix'
}

@test "ULA without prefix length is rejected" {
  use_sandbox_profiles <<'EOF'
{
  "home-network": {
    "pretty": "Home network",
    "when": [ { "ula": "fd00:1234:5678::" } ]
  }
}
EOF
  load_framework
  run load_profiles
  assert_failure
  assert_output --partial 'must include a prefix length'
}

@test "iface criterion loads" {
  use_sandbox_profiles <<'EOF'
{
  "mobile-data": {
    "pretty": "Mobile data",
    "when": [ { "iface": "wwan*" } ]
  }
}
EOF
  load_framework
  load_profiles
  [ "${PROFILE_NAMES[*]}" = 'mobile-data' ]
  [ "${PROFILE_CRITERION_TYPES[0]}" = 'iface' ]
  [ "${PROFILE_CRITERION_VALUES[0]}" = 'wwan*' ]
}

@test "non-string iface is rejected" {
  use_sandbox_profiles <<'EOF'
{
  "mobile-data": {
    "pretty": "Mobile data",
    "when": [ { "iface": 42 } ]
  }
}
EOF
  load_framework
  run load_profiles
  assert_failure
  assert_output --partial 'iface must be a string'
}

@test "empty iface is rejected" {
  use_sandbox_profiles <<'EOF'
{
  "mobile-data": {
    "pretty": "Mobile data",
    "when": [ { "iface": "" } ]
  }
}
EOF
  load_framework
  run load_profiles
  assert_failure
  assert_output --partial 'iface must be an interface name glob'
}

@test "iface with invalid characters is rejected" {
  use_sandbox_profiles <<'EOF'
{
  "mobile-data": {
    "pretty": "Mobile data",
    "when": [ { "iface": "wwan0; rm -rf /" } ]
  }
}
EOF
  load_framework
  run load_profiles
  assert_failure
  assert_output --partial 'iface must be an interface name glob'
}
