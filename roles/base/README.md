# base

Timezone, locales, time sync, a short list of packages, unattended security
upgrades and journald limits.

- Timezone: `/etc/localtime` symlink + `/etc/timezone`. I don't use
  `timedatectl` because it needs dbus, which minimal images don't have; these
  two files are what it writes anyway.
- Time sync: `chrony` (default) or `systemd-timesyncd`. The other one is
  removed. `chrony.conf` is templated in full: it is short, and Debian and
  Ubuntu ship different defaults (Ubuntu adds NTS servers in `sources.d`).
- Unattended upgrades: security pocket only. The config is a separate file
  (`52baseline-unattended-upgrades`) that clears the distro lists with
  `#clear` and sets its own, so `50unattended-upgrades` stays untouched and
  dpkg never asks about a modified conffile. No automatic reboot by default.
- journald: drop-in in `/etc/systemd/journald.conf.d/`.

All variables are in [defaults/main.yml](defaults/main.yml) and validated by
[meta/argument_specs.yml](meta/argument_specs.yml).

Set `base_time_sync_start: false` in containers: chrony and timesyncd both
refuse to run without the right to set the clock.
