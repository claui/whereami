# whereami-profiles

## Description

`/etc/whereami/profiles.json` defines the network profiles that the
`monitor-netlink-events` daemon evaluates and that the `whereami` CLI
lists. The file is provided by the user; the package ships an example
next to the example mount drop-in.

The file is a single JSON object mapping profile names to profile
objects, for example:

```json
{
  "home-network": {
    "pretty": "Home network",
    "when": [
      {
        "ula": "fd00:1234:5678::/48"
      }
    ]
  }
}
```

## Profile fields

Profile name (the object key)
: Identifier used for the marker file `/run/whereami/NAME` and the
  anchor unit `whereami@NAME.service`. Must match
  `[a-z0-9][a-z0-9_-]*`.

pretty
: Non-empty display name used by the `whereami` listing. Must not
  contain tabs or newlines.

when
: Non-empty array of criteria. **All** criteria must match for the
  profile to be active. Each criterion is an object with exactly one
  key.

## Criteria

`ula`
: A ULA prefix in `fc00::/7` with prefix length, e.g.
  `fd00:1234:5678::/48`. Matches when any interface has a global-scope
  IPv6 address within the prefix; matching is done by iproute2, so
  compressed and expanded forms are equivalent. Use a prefix you
  rolled yourself so it is unique to your network.

The `ula` criterion is a location signal, not authentication: a hostile
network could advertise the same prefix. For a home setup this is
negligible, but do not treat profile detection as a security boundary.

## Validation

The configuration is validated when it is loaded. Invalid JSON,
unknown fields in criteria, empty `when` arrays, malformed profile
names, and ULA values outside `fc00::/7` or without a prefix length are
rejected with an error message. The daemon additionally rejects ULA
prefixes that iproute2 cannot parse, so typos surface at startup
instead of silently keeping a profile inactive.

An empty object (`{}`) is valid and defines no profiles.

## See also

**whereami**(1), **monitor-netlink-events**(1)
