# 4. Pinned upstream node_exporter release, verified by checksum

Status: accepted

## Context

node_exporter is what Prometheus scrapes on every host
([homelab-observability](https://github.com/Crypt0Dock/homelab-observability)),
so dashboards and alerts depend on its metric names.

- The distro package gives `1.5.0` on Debian 12 and `1.7.0` on Ubuntu 24.04.
  A mixed fleet would expose different collectors and flags, and the version
  changes whenever someone upgrades the OS.
- Downloading "latest" from GitHub at run time means two runs a week apart
  install different binaries, and nothing checks what was downloaded.

Coming from Zabbix, the same rule applies there: a template only behaves
the same on every host if the agents are on the same version.

## Decision

- Pin `node_exporter_version` and the sha256 of the amd64 and arm64
  archives, copied from the release's `sha256sums.txt`, in role defaults.
- `get_url` with `checksum:` downloads to `/var/cache/node_exporter/`. A
  mismatch fails the task and nothing is installed. A file already present
  with the right checksum is not downloaded again (idempotent, works
  offline after the first run).
- Unpack to `/opt/node_exporter/<version>/` and symlink
  `/usr/local/bin/node_exporter`. Rolling back is setting the previous
  version; the old directory is still there.
- `node_exporter_download_base_url` can point to an internal mirror for
  hosts without internet access.

## Consequences

- Upgrading is a deliberate change: bump the version, paste two checksums,
  review the diff, run on one host. It shows up in git history.
- The checksum proves the file matches what the release page lists. It does
  not prove the release itself is genuine: the checksums come from the same
  GitHub release. Verifying a signature would need upstream to sign
  releases, which node_exporter does not do today.
- No security updates through apt for this binary. I have to watch upstream
  releases myself (a Renovate rule would help, not done yet).
- Old version directories accumulate in `/opt/node_exporter/`. They are a
  few MB each; no cleanup task for now.
