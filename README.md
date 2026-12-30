# Where am I

Where am I detects which network you are on (e.g. by your home ULA
prefix) and lets you bind systemd units to that knowledge, so that
network mounts and similar units only exist while you are on the
matching network.

## Installation

### Installing manually

Clone this repository to any directory you like.

### Installing from the AUR

Direct your favorite
[AUR helper](https://wiki.archlinux.org/title/AUR_helpers) to the
`whereami` package.

## Usage

See [`USAGE.md`](https://github.com/claui/whereami/blob/main/USAGE.md) for details.

Quick start: write `/etc/whereami/profiles.json` (see
`share/examples/profiles.json`), then enable and start the daemon:

```shell
sudo systemctl enable --now monitor-netlink-events.service
```

## Contributing to Where am I

See [`CONTRIBUTING.md`](https://github.com/claui/whereami/blob/main/CONTRIBUTING.md).

## License

Copyright (c) 2026 Claudia Pellegrino

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
For a copy of the License, see [LICENSE](LICENSE).
