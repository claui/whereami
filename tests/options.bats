#!/usr/bin/env bats
# shellcheck shell=bash

load test_helper

@test "--version prints name and version" {
  load_framework
  run parse_options --version
  assert_success
  assert_output --partial 'whereami v0.1.0'
}

@test "-V is the short form of --version" {
  load_framework
  run parse_options -V
  assert_success
  assert_output --partial 'whereami v'
}

@test "unknown option is rejected" {
  load_framework
  run parse_options --bogus
  assert_failure
  assert_output --partial 'Unknown option --bogus'
}
