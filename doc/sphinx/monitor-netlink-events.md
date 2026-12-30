# monitor-netlink-events

## Synopsis

```shell
monitor-netlink-events [FLAGS]
```

## Description

`monitor-netlink-events` is the Where am I daemon. It subscribes to
kernel netlink address events (via `ip monitor address`) and evaluates
the profiles defined in `/etc/whereami/profiles.json`, e.g. “home
network”, detected by the presence of your unique local IPv6 (ULA)
prefix on any interface. Detection is interface-agnostic: the prefix
may be present on Wi-Fi, on an Ethernet dongle, or on both.

For each profile, the daemon maintains:

- a marker file `/run/whereami/PROFILE`, present exactly while the
  profile is detected, and
- an anchor unit `whereami@PROFILE.service`, active exactly while the
  profile is detected.

Events only trigger a full re-evaluation of all profiles; event
payloads are never parsed. Bursts of events are coalesced
(`WHEREAMI_DEBOUNCE`), and a periodic safety-net re-evaluation
(`WHEREAMI_RECHECK_INTERVAL`) covers lost netlink events. State changes
are applied on transitions only and logged to the journal.

At startup, the daemon unconditionally syncs markers and anchor units
with the current detection state (so state heals after daemon
restarts), and removes markers of profiles that are no longer
configured.

The anchor units refuse manual start and stop (`RefuseManualStart=`,
`RefuseManualStop=`); the daemon requests them by dependency instead,
through ephemeral `systemd-run` units that pull the anchor in
(`Wants=`) or conflict it away (`Conflicts=`). Do not enable anchor
instances yourself.

## Systemd integration

Enable and start the daemon with:

```shell
sudo systemctl enable --now monitor-netlink-events.service
```

Bind your own units to an anchor with `BindsTo=` and `After=`, and gate
on-demand activation with `ConditionPathExists=`. For example, a CIFS
mount that should only exist while you are home
(`/etc/systemd/system/mnt-fuchs.mount.d/whereami.conf`):

```ini
[Unit]
BindsTo=whereami@home-network.service
After=whereami@home-network.service
ConditionPathExists=/run/whereami/home-network

[Mount]
LazyUnmount=yes
```

`BindsTo=` unmounts the share when the profile goes away.
`ConditionPathExists=` makes automount-triggered mount attempts fail
fast while the profile is inactive, instead of hanging against an
unreachable server; note that systemd evaluates conditions only at
start time, so the condition alone never unmounts an active mount.
`LazyUnmount=` ensures the unmount cannot hang when the server is
already unreachable or files are still open.

A complete example drop-in ships with the package, next to the example
configuration.

## Flags

`-V`, `--version`
: Print the program name and version, then exit.

## Environment variables

`WHEREAMI_CONFIG`
: Path to the configuration file. The default is
  `/etc/whereami/profiles.json`. See **whereami-profiles**(5) for the
  format.

`WHEREAMI_RUN_DIR`
: Directory for the marker files. The default is `/run/whereami`.

`WHEREAMI_RECHECK_INTERVAL`
: Safety-net interval in seconds after which profiles are re-evaluated
  even without netlink events. The default is `60`. Fractional values
  are allowed.

`WHEREAMI_DEBOUNCE`
: Quiet period in seconds used to coalesce bursts of netlink events
  into a single evaluation pass. The default is `0.3`.

## Exit status

The daemon exits non-zero when `ip monitor` exits or the configuration
is invalid, so that systemd restarts it (`Restart=on-failure`). A
missing configuration file is not an error: the daemon logs a notice
and exits successfully; create the file and start the service when you
are ready.

## Files

`/etc/whereami/profiles.json`
: Profile configuration (provided by the user).

`/run/whereami/PROFILE`
: Marker file, present exactly while the profile is detected. The
  directory is on tmpfs and does not survive reboots; the daemon
  recreates it at startup.

## See also

**whereami**(1), **whereami-profiles**(5), **systemd.unit**(5),
**ip-monitor**(8)
