# Absolute path of the libexec directory, resolved at source time so
# the profile parser finds its .jq file regardless of the working
# directory it is invoked from.
__LIBEXEC="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
export __LIBEXEC

# Configuration file describing the profiles (override: WHEREAMI_CONFIG).
: "${WHEREAMI_CONFIG:=/etc/whereami/profiles.json}"

# Directory holding one marker file per detected profile
# (override: WHEREAMI_RUN_DIR).
: "${WHEREAMI_RUN_DIR:=/run/whereami}"

# Safety-net interval, in seconds, after which profiles are re-evaluated
# even without netlink events (netlink sockets can drop events under
# burst load). Fractional values are allowed.
: "${WHEREAMI_RECHECK_INTERVAL:=60}"

# Quiet period, in seconds, used to coalesce bursts of netlink events
# (e.g. temporary-address churn) into a single evaluation pass.
: "${WHEREAMI_DEBOUNCE:=0.3}"

export WHEREAMI_CONFIG WHEREAMI_RUN_DIR \
  WHEREAMI_RECHECK_INTERVAL WHEREAMI_DEBOUNCE
