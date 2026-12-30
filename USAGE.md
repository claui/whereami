<!-- markdownlint-configure-file { "MD041": { "level": 1 } } -->

# Synopsis

```shell
whereami [FLAGS]
monitor-netlink-events [FLAGS]
```

# Description

Where am I detects which network you are on and lets you bind systemd
units to that knowledge. The `monitor-netlink-events` daemon watches
kernel netlink address events and evaluates user-defined profiles,
e.g. “home network”, detected by the presence of your unique local
IPv6 (ULA) prefix on any interface, or “mobile data”, detected by a
global address on a `wwan*` interface. For each detected profile it
maintains a marker file `/run/whereami/PROFILE` and an active anchor
unit `whereami@PROFILE.service`. The `whereami` CLI lists the profiles
and their detection status.

Reference documentation: `whereami(1)`, `monitor-netlink-events(1)`,
and `whereami-profiles(5)` (also in `doc/sphinx/` in the source tree).

# Quick start

1. Write `/etc/whereami/profiles.json` (see `share/examples/profiles.json`):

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

   All criteria in `when` must match for a profile to be active. Use a
   ULA prefix you rolled yourself so it is unique to your network.

2. Enable and start the daemon:

   ```shell
   sudo systemctl enable --now monitor-netlink-events.service
   ```

3. Bind your units to the profile, e.g. a CIFS mount that should only
   exist while you are home. Install the example drop-in
   (`share/examples/whereami-mount.conf`) as
   `/etc/systemd/system/mnt-fuchs.mount.d/whereami.conf`:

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
   fast while the profile is inactive; `LazyUnmount=` ensures the
   unmount cannot hang when the server is already unreachable.

4. Check the status:

   ```shell
   whereami
   ```

   ```log
   Active profiles
   ===============
   Home network    detected

   Inactive profiles
   =================
   Holiday apartment  not detected
   Train wi-fi        not detected
   ```

   The word `detected` is highlighted on a tty unless `NO_COLOR` is
   set; `WHEREAMI_COLOR=always|never|auto` overrides.

# Environment variables

`WHEREAMI_CONFIG`
: Path to the configuration file (default: `/etc/whereami/profiles.json`).

`WHEREAMI_RUN_DIR`
: Directory for the marker files (default: `/run/whereami`).

`WHEREAMI_RECHECK_INTERVAL`
: Daemon only. Safety-net re-evaluation interval in seconds (default:
  `60`), covering lost netlink events.

`WHEREAMI_DEBOUNCE`
: Daemon only. Quiet period in seconds to coalesce event bursts
  (default: `0.3`).

`WHEREAMI_COLOR`
: CLI only. `always`, `never`, or `auto` (default) for highlighting
  `detected`; overrides `NO_COLOR` and terminal detection.
