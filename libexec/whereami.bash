source libexec/constants.bash
source libexec/options.bash
source libexec/profiles.bash

# Prints one section (header, underline, aligned rows) of the listing.
# Only the word "detected" is highlighted, and only when color is on.
function __whereami_print_section {
  local header=$1 status=$2 width=$3 color=$4
  shift 4
  printf '%s\n' "${header}"
  printf '%s\n' "${header//?/=}"
  local pretty
  for pretty in "$@"; do
    if [[ ${color} == yes && ${status} == detected ]]; then
      printf '%-*s  \033[32m%s\033[0m\n' "${width}" "${pretty}" "${status}"
    else
      printf '%-*s  %s\n' "${width}" "${pretty}" "${status}"
    fi
  done
}

# Color is enabled on a tty unless NO_COLOR is set (any non-empty
# value, per <https://no-color.org>) or TERM is dumb. WHEREAMI_COLOR
# (always|never|auto) overrides the automatic detection.
function __whereami_color_enabled {
  case "${WHEREAMI_COLOR:-auto}" in
    always)
      echo yes
      ;;
    never)
      echo no
      ;;
    *)
      if [[ -t 1 && -z ${NO_COLOR:-} && ${TERM:-} != dumb ]]; then
        echo yes
      else
        echo no
      fi
      ;;
  esac
}

function __whereami {
  parse_options "$@" || return 1
  load_profiles || return 1
  local name pretty width=0 color
  color=$(__whereami_color_enabled)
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
  __whereami_print_section 'Active profiles' 'detected' "${width}" "${color}" \
    "${active[@]}"
  echo
  __whereami_print_section 'Inactive profiles' 'not detected' "${width}" \
    "${color}" "${inactive[@]}"
}

export -f __whereami
