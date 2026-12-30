<!-- markdownlint-configure-file { "MD041": { "level": 1 } } -->

# Synopsis

```shell
whereami [FLAGS]
monitor-netlink-events [FLAGS]
```

# Description

Where am I detects which network you are on and lets you bind systemd
units to that knowledge. A small daemon, `monitor-netlink-events`,
subscribes to kernel netlink address events (via `ip monitor address`)
and evaluates user-defined profiles, e.g. “home network”, detected by
the presence of your unique local IPv6 (ULA) prefix on any interface.

For each profile, the daemon maintains:

- a marker file `/run/whereami/PROFILE`, present exactly while the
  profile is detected, and
- an anchor unit `whereami@PROFILE.service`, active exactly while the
  profile is detected.

Other units can then bind to network presence declaratively, e.g. a
CIFS mount that should only exist while you are home:

```ini
[Unit]
BindsTo=whereami@home-network.service
After=whereami@home-network.service
ConditionPathExists=/run/whereami/home-network

[Mount]
LazyUnmount=yes
```

`BindsTo=` unmounts the share when the profile goes away;
`ConditionPathExists=` makes automount-triggered mount attempts fail
fast while the profile is inactive, instead of hanging against an
unreachable server. `LazyUnmount=` ensures the unmount cannot hang when
the server is already unreachable.

Detection is interface-agnostic: the ULA prefix may be present on
Wi-Fi, on an Ethernet dongle, or on both. Events only trigger a full
re-evaluation of all profiles; event payloads are never parsed. A
periodic safety-net re-evaluation covers lost netlink events.

`whereami` is the companion CLI. It reads the configuration and the
marker files and prints a human-readable listing, sorted by active
status and then lexicographically by display name:

```log
Active profiles
===============
Home network    detected

Inactive profiles
=================
Holiday apartment  not detected
Train wi-fi        not detected
```

The CLI works whether or not the daemon is running; without markers,
all profiles are listed as not detected.

# Configuration

Profiles are defined in `/etc/whereami/profiles.json` (override with
`WHEREAMI_CONFIG`). The file is a JSON object mapping profile names to
profile objects:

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

Profile name
: Identifier used for the marker file and the anchor unit instance.
  Must match `[a-z0-9][a-z0-9_-]*`.

pretty
: Non-empty display name used by the `whereami` listing. Must not
  contain tabs or newlines.

when
: Non-empty array of criteria. **All** criteria must match for the
  profile to be active. Each criterion is an object with exactly one
  key.

The supported criterion is:

ula
: A ULA prefix in `fc00::/7` with prefix length, e.g.
  `fd00:1234:5678::/48`. Matches when any interface has a global-scope
  IPv6 address within the prefix. Use a prefix you rolled yourself so
  it is unique to your network.

The configuration is owned by you, not by the package; see
`/usr/share/whereami/share/examples/profiles.json` (Debian) or
`/usr/lib/whereami/share/examples/profiles.json` (Arch Linux) for an
example. If the configuration file does not exist, the daemon logs a
notice and exits successfully; create the file and start the service
when you are ready.

# Systemd integration

The package ships two units:

`monitor-netlink-events.service`
: The daemon. Enable and start it with:

  ```shell
  sudo systemctl enable --now monitor-netlink-events.service
  ```

`whereami@.service`
: Template for the per-profile anchor units. Instances are started and
  stopped by the daemon; do not enable them yourself.

Bind your own units to an anchor with `BindsTo=` and `After=`, and gate
on-demand activation with `ConditionPathExists=/run/whereami/PROFILE`.
See `/usr/share/whereami/share/examples/whereami-mount.conf` (Debian)
or `/usr/lib/whereami/share/examples/whereami-mount.conf` (Arch Linux)
for a complete mount drop-in example.

Note that systemd evaluates `Condition*=` only at start time; the
condition alone never unmounts an active mount. The `BindsTo=`
dependency on the anchor unit is what stops the mount when the profile
goes away.

# Flags

## `-V`, `--version`

Print the program name and version, then exit.

# Environment variables

`WHEREAMI_CONFIG`
: Path to the configuration file. The default is
  `/etc/whereami/profiles.json`.

`WHEREAMI_RUN_DIR`
: Directory for the marker files. The default is `/run/whereami`.

`WHEREAMI_RECHECK_INTERVAL`
: Daemon only. Safety-net interval in seconds after which profiles are
  re-evaluated even without netlink events. The default is `60`.
  Fractional values are allowed.

`WHEREAMI_DEBOUNCE`
: Daemon only. Quiet period in seconds used to coalesce bursts of
  netlink events into a single evaluation pass. The default is `0.3`.

# Files

`/etc/whereami/profiles.json`
: Profile configuration (provided by the user).

`/run/whereami/PROFILE`
: Marker file, present exactly while the profile is detected. The
  directory is on tmpfs and does not survive reboots; the daemon
  recreates it at startup.

# Exit status

`whereami` exits 0 on success and non-zero if the configuration cannot
be loaded. `monitor-netlink-events` exits non-zero when `ip monitor`
exits or the configuration is invalid, so that systemd restarts it
(`Restart=on-failure`); a missing configuration file is not an error.
