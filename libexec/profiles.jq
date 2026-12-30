# whereami profile configuration format
#
# Validates /etc/whereami/profiles.json and emits one TSV row per
# criterion: profile name, pretty name, criterion type, criterion
# value. See whereami-profiles(5) for the format documentation.
#
# A profile is an object with a non-empty `pretty` display name and a
# non-empty `when` array of criteria; all criteria must match for the
# profile to be active. Each criterion is an object with exactly one
# key. Criterion types: `ula`, whose value is a ULA prefix (fc00::/7)
# with prefix length, and `iface`, whose value is an interface name
# glob (e.g. wwan*) matching interfaces with a global-scope address.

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
  elif .key == "iface" then
    if (.value | type) != "string" then
      error("profile " + $name + ": iface must be a string")
    elif (.value | test("^[A-Za-z0-9_*?.-]+$") | not) then
      error("profile " + $name
        + ": iface must be an interface name glob (e.g. wwan*)")
    else . end
  else
    error("profile " + $name + ": unknown criterion: " + .key)
  end
| [$name, $profile.pretty, .key, .value]
| @tsv
