# node_exporter

Installs Prometheus node_exporter from the upstream release, not the distro
package (Debian 12 ships 1.5.0, Ubuntu 24.04 ships 1.7.0; I want the same
version and the same metrics on every host).

- The version and the sha256 of each archive are pinned in
  [defaults/main.yml](defaults/main.yml). `get_url` verifies the checksum and
  skips the download when the archive is already there.
- Each version is unpacked in `/opt/node_exporter/<version>/` and
  `/usr/local/bin/node_exporter` is a symlink to it. Rolling back is setting
  the previous version again.
- Runs as the `node_exporter` system user with a sandboxed systemd unit
  (`ProtectSystem=strict`, `NoNewPrivileges`, empty capability set, syscall
  filter...). `systemd-analyze security node_exporter` scores it below 3.0,
  the molecule test checks that.
- Textfile collector directory: `/var/lib/node_exporter/textfile_collector`.
  Write `*.prom` files there atomically (write to a temp file, then `mv`).

To upgrade: change `node_exporter_version`, copy the two lines for amd64 and
arm64 from the release's `sha256sums.txt`, run with `--check --diff` first.

`node_exporter_listen_address` defaults to `0.0.0.0` and relies on the
firewall role to only let Prometheus in. Set it to the host's private IP to
also restrict it at the socket level.

Prometheus side: [homelab-observability](https://github.com/Crypt0Dock/homelab-observability).
