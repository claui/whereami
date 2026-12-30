# Shared profile handling for whereami and monitor-netlink-events.
#
# Configuration is a JSON object mapping profile names to objects with
# a `pretty` display name and a non-empty `when` array of criteria.
# All criteria of a profile must match for the profile to be active.
# The only criterion type supported so far is `ula`, whose value is a
# ULA prefix (fc00::/7) with prefix length, e.g. fd00:1234:5678::/48.
# libexec/profiles.jq performs the validation; see whereami-profiles(5).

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
  if ! tsv=$(jq -r -L "${__LIBEXEC}" -f "${__LIBEXEC}/profiles.jq" \
    -- "${WHEREAMI_CONFIG}"); then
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
