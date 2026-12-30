# Shared profile handling for whereami and monitor-netlink-events.
#
# Configuration is a JSON object mapping profile names to objects with
# a `pretty` display name and a non-empty `when` array of criteria.
# All criteria of a profile must match for the profile to be active.
# The only criterion type supported so far is `ula`, whose value is a
# ULA prefix (fc00::/7) with prefix length, e.g. fd00:1234:5678::/48.

# Validates the configuration and emits one TSV row per criterion:
# profile name, pretty name, criterion type, criterion value.
# shellcheck disable=SC2016  # jq variables must not expand in bash
__PROFILES_JQ='
  if type != "object" then
    error("top level must be a JSON object")
  else . end
  | to_entries[]
  | .key as $name
  | .value as $profile
  | if ($name | test("^[a-z0-9][a-z0-9_-]*$")) then .
    else error("profile name must match [a-z0-9][a-z0-9_-]*: " + $name) end
  | if ($profile | type) != "object" then
      error("profile must be an object: " + $name)
    else . end
  | if (($profile.pretty | type) != "string")
      or (($profile.pretty | length) == 0) then
      error("profile " + $name + ": pretty must be a non-empty string")
    else . end
  | if ($profile.pretty | test("[\t\n]")) then
      error("profile " + $name + ": pretty must not contain tabs or newlines")
    else . end
  | if (($profile.when | type) != "array")
      or (($profile.when | length) == 0) then
      error("profile " + $name + ": when must be a non-empty array")
    else . end
  | $profile.when[]
  | if (type != "object") or (length != 1) then
      error("profile " + $name
        + ": each criterion must be an object with exactly one key")
    else . end
  | to_entries[0]
  | if .key == "ula" then
      if (.value | type) != "string" then
        error("profile " + $name + ": ula must be a string")
      elif (.value | test("^[fF][cCdD][0-9a-fA-F]{2}:") | not) then
        error("profile " + $name
          + ": ula must be a ULA prefix in fc00::/7 (e.g. fd00:1234:5678::/48)")
      elif (.value | contains("/") | not) then
        error("profile " + $name
          + ": ula must include a prefix length (e.g. /48)")
      else . end
    else
      error("profile " + $name + ": unknown criterion: " + .key)
    end
  | [$name, $profile.pretty, .key, .value]
  | @tsv
'

# Parses WHEREAMI_CONFIG into the global profile tables:
#   PROFILE_NAMES            profile names, in configuration order
#   PROFILE_PRETTY           pretty name, indexed by profile name
#   PROFILE_CRITERION_*      flat per-criterion tables (name/type/value)
function load_profiles {
  PROFILE_NAMES=()
  declare -gA PROFILE_PRETTY=()
  PROFILE_CRITERION_NAMES=()
  PROFILE_CRITERION_TYPES=()
  PROFILE_CRITERION_VALUES=()
  local tsv name pretty type value
  if ! tsv=$(jq -r "${__PROFILES_JQ}" -- "${WHEREAMI_CONFIG}"); then
    echo >&2 "whereami: cannot load profiles from ${WHEREAMI_CONFIG}"
    return 1
  fi
  while IFS=$'\t' read -r name pretty type value; do
    [[ -n "${name}" ]] || continue
    if [[ -z ${PROFILE_PRETTY[${name}]+x} ]]; then
      PROFILE_NAMES+=("${name}")
      PROFILE_PRETTY["${name}"]=${pretty}
    fi
    PROFILE_CRITERION_NAMES+=("${name}")
    PROFILE_CRITERION_TYPES+=("${type}")
    PROFILE_CRITERION_VALUES+=("${value}")
  done <<< "${tsv}"
}

# Matches a single criterion against the current system state.
function criterion_matches {
  local type=$1 value=$2
  case "${type}" in
    ula)
      # Let iproute2 do real prefix matching across all interfaces;
      # scope global excludes link-local fe80:: addresses.
      [[ -n $(ip -6 -o addr show to "${value}" scope global 2>/dev/null) ]]
      ;;
    *)
      echo >&2 "whereami: unknown criterion type: ${type}"
      return 2
      ;;
  esac
}

# A profile is active when all of its criteria match.
function profile_is_active {
  local name=$1 i
  for i in "${!PROFILE_CRITERION_NAMES[@]}"; do
    [[ ${PROFILE_CRITERION_NAMES[i]} == "${name}" ]] || continue
    criterion_matches "${PROFILE_CRITERION_TYPES[i]}" \
      "${PROFILE_CRITERION_VALUES[i]}" || return 1
  done
  return 0
}
