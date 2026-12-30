source libexec/constants.bash
source libexec/options.bash
source libexec/profiles.bash

# Prints one section (header, underline, aligned rows) of the listing.
function __whereami_print_section {
  local header=$1 status=$2 width=$3
  shift 3
  printf '%s\n' "${header}"
  printf '%s\n' "${header//?/=}"
  local pretty
  for pretty in "$@"; do
    printf '%-*s  %s\n' "${width}" "${pretty}" "${status}"
  done
}

function __whereami {
  parse_options "$@" || return 1
  load_profiles || return 1
  local name pretty width=0
  local active=() inactive=()
  for name in "${PROFILE_NAMES[@]}"; do
    pretty=${PROFILE_PRETTY[${name}]}
    if (( ${#pretty} > width )); then
      width=${#pretty}
    fi
    if [[ -e "${WHEREAMI_RUN_DIR}/${name}" ]]; then
      active+=("${pretty}")
    else
      inactive+=("${pretty}")
    fi
  done
  if (( ${#active[@]} > 0 )); then
    mapfile -t active < <(printf '%s\n' "${active[@]}" | LC_ALL=C sort)
  fi
  if (( ${#inactive[@]} > 0 )); then
    mapfile -t inactive < <(printf '%s\n' "${inactive[@]}" | LC_ALL=C sort)
  fi
  __whereami_print_section 'Active profiles' 'detected' "${width}" \
    "${active[@]}"
  echo
  __whereami_print_section 'Inactive profiles' 'not detected' "${width}" \
    "${inactive[@]}"
}

export -f __whereami
