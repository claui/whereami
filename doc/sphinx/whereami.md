# whereami

## Synopsis

```shell
whereami [FLAGS]
```

## Description

`whereami` lists the network profiles defined in
`/etc/whereami/profiles.json` and shows which of them are currently
detected. Detection is performed by the `monitor-netlink-events`
daemon, which maintains one marker file per detected profile below
`/run/whereami`; `whereami` reads those markers and the configuration.

Profiles are listed in two sections, active first, each sorted
lexicographically by display name:

```log
Active profiles
===============
Home network    detected

Inactive profiles
=================
Holiday apartment  not detected
Train wi-fi        not detected
```

The word `detected` is highlighted in green when standard output is a
terminal, unless `NO_COLOR` is set to a non-empty value or `TERM` is
`dumb`. `WHEREAMI_COLOR` overrides the automatic detection.

`whereami` works whether or not the daemon is running; without marker
files, all profiles are listed as not detected.

## Flags

`-V`, `--version`
: Print the program name and version, then exit.

## Environment variables

`WHEREAMI_CONFIG`
: Path to the configuration file. The default is
  `/etc/whereami/profiles.json`. See **whereami-profiles**(5) for the
  format.

`WHEREAMI_RUN_DIR`
: Directory holding the marker files. The default is `/run/whereami`.

`WHEREAMI_COLOR`
: When to colorize the word `detected`: `always`, `never`, or `auto`
  (the default). `always` and `never` override `NO_COLOR` and the
  terminal detection.

`NO_COLOR`
: If set to a non-empty value, disables color in `auto` mode, per
  <https://no-color.org>.

## Exit status

0 on success; non-zero if the configuration cannot be loaded.

## Files

`/etc/whereami/profiles.json`
: Profile configuration (provided by the user).

`/run/whereami/PROFILE`
: Marker file, present exactly while the profile is detected.

## See also

**monitor-netlink-events**(1), **whereami-profiles**(5)
