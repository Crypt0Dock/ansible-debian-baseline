# ansible-debian-baseline

[![ci](https://github.com/Crypt0Dock/ansible-debian-baseline/actions/workflows/ci.yml/badge.svg)](https://github.com/Crypt0Dock/ansible-debian-baseline/actions/workflows/ci.yml)

Ansible roles that take a fresh Debian 12 or Ubuntu 24.04 server to the
baseline I want on every host before anything else is installed on it: time
and locale set, security updates applied automatically, named admin accounts
with SSH keys, sshd hardened, a default-drop firewall, and node_exporter
running so the host shows up in Prometheus.

It is close to what I do at work, so I wrote it the way I'd want to run it
on real servers: every config file is checked before it replaces the old
one, every role runs clean in `--check` mode on a host it has never seen,
and a second run changes nothing. Molecule tests all of that on both
distros.

```mermaid
flowchart LR
    inv[inventories/lab<br/>hosts.yml + group_vars] --> site[playbooks/site.yml<br/>serial 25%, stop on first failure]
    site --> base
    site --> users[users_ssh]
    site --> fw[firewall]
    site --> ne[node_exporter]
    base["base<br/>timezone, locales, chrony,<br/>unattended-upgrades, journald"]
    users["users_ssh<br/>admins + keys, sudo drop-in,<br/>sshd drop-in (sshd -t, then reload)"]
    fw["firewall<br/>nftables table inet baseline<br/>(nft -c, then reload)"]
    ne["node_exporter<br/>pinned + sha256, hardened unit"]
    ne -. ":9100 scraped by" .-> prom[(Prometheus<br/>homelab-observability)]
    fw -. "allows 9100 from" .-> prom
```

## Quick start

Needs Python 3.12+, Docker and `make`. Everything goes into `.venv/` and
`collections/` inside the repo.

```bash
make deps                                   # venv with pinned tools + collections
make lint                                   # yamllint + ansible-lint (production profile)
make test                                   # all molecule scenarios on Debian 12
make test MOLECULE_DISTRO=ubuntu2404        # same on Ubuntu 24.04
make test-one SCENARIO=firewall             # a single scenario
make check                                  # site.yml in --check --diff on a test container
make converge && make check                 # same on a converged container: should report changed=0
make destroy                                # remove the test containers
```

`make check` creates the `default` scenario container if needed and leaves
it running, so you can run it before and after `make converge` and compare.

## Running it against real hosts

Edit `inventories/lab/` (the hosts, IPs and keys in it are examples), then
go step by step. The order matters more than the commands.

```bash
# 1. Can Ansible reach the host, as the user that will stay allowed in?
ansible web-01 -m ansible.builtin.ping

# 2. Dry run on one host and read the diff, especially sshd and nftables.
ansible-playbook playbooks/site.yml --limit web-01 --check --diff

# 3. Apply on that host only, then open a NEW ssh session before closing
#    the current one.
ansible-playbook playbooks/site.yml --limit web-01

# 4. The rest of the fleet. site.yml already rolls out 25% at a time and
#    stops at the first failed batch; make it smaller if you want.
ansible-playbook playbooks/site.yml -e baseline_serial=1
```

`--tags base|users_ssh|firewall|node_exporter` runs a single role.

## Layout

```
roles/
  base/            timezone, locales, chrony or timesyncd, packages, unattended-upgrades, journald
  users_ssh/       admin users and keys, sudo drop-in, sshd drop-in, lockout preflight checks
  firewall/        nftables, one owned table, default drop inbound
  node_exporter/   pinned release, checksum, versioned install dir, sandboxed systemd unit
playbooks/site.yml
inventories/lab/   example inventory (web-01, db-01, mon-01 on 10.0.10.0/24)
molecule/          one scenario per role + "default" which runs site.yml
.config/molecule/  settings shared by all scenarios (image, capabilities, test vars)
docs/adr/          why things are done this way
```

Each role has its own README, `defaults/main.yml` with every variable, and
`meta/argument_specs.yml` that validates types before the first task runs.

## Main variables

| Variable | Default | Role | Notes |
|---|---|---|---|
| `base_timezone` | `Etc/UTC` | base | name under `/usr/share/zoneinfo` |
| `base_time_sync` | `chrony` | base | `chrony` or `timesyncd` |
| `base_ntp_pools` | `[pool.ntp.org]` | base | |
| `base_unattended_upgrades_auto_reboot` | `false` | base | security updates are installed either way |
| `users_ssh_admins` | `[]` (required) | users_ssh | `name`, `ssh_keys`, `state`, optional `password_hash` |
| `users_ssh_allow_groups` | `[sshadmins]` | users_ssh | empty list removes `AllowGroups` |
| `users_ssh_sudo_nopasswd` | `true` | users_ssh | admins have no password by default |
| `firewall_allow` / `firewall_allow_extra` | `[]` | firewall | `port`, `proto`, `sources`, `comment` |
| `firewall_ssh_sources` | `[]` (anywhere) | firewall | restrict SSH by source |
| `firewall_forward_policy` | `drop` | firewall | `accept` on Docker hosts |
| `node_exporter_version` | `1.13.1` | node_exporter | change together with `node_exporter_checksums` |
| `node_exporter_listen_address` | `0.0.0.0` | node_exporter | private IP to bind one interface |

## Tests

Molecule with the Docker driver, on `geerlingguy/docker-debian12-ansible`
and `geerlingguy/docker-ubuntu2404-ansible` (systemd runs as PID 1). Each
scenario runs: create, prepare, **check** (the role in `--check` mode on the
fresh container), converge, idempotence (second run must report zero
changes), verify, destroy.

The verify playbooks test behaviour, not just "file exists":

- `sshd -T` output, with a `50-cloud-init.conf` that sets
  `PasswordAuthentication yes` planted first: the baseline drop-in must win.
- The lockout preflight is fed an admin list without keys and must fail.
- A TCP probe from outside the container reaches an allowed port and times
  out on a port without a rule. A foreign nftables table created before the
  run must still exist after it.
- node_exporter is scraped, a metric dropped in the textfile directory shows
  up, the process does not run as root, and `systemd-analyze security`
  scores the unit below 3.0.
- `unattended-upgrade --dry-run` reports exactly one allowed origin, the
  security pocket.

### What containers cannot test

- **Time sync.** Containers have no `CAP_SYS_TIME` (on purpose, see below),
  so chrony and timesyncd skip themselves. The tests check the package, the
  config (`chronyd -p`) and that the unit is enabled, not that the clock is
  synced. `base_time_sync_start: false` is set for that reason.
- **The firewall is tested inside the container's network namespace.** It
  proves the ruleset loads and filters, not how it interacts with a real
  host's other tables (Docker, libvirt), apart from the "foreign table
  survives" check.
- **Real SSH logins.** Molecule connects with `docker exec`, not SSH. sshd
  runs and its effective config is checked, but no test logs in with a key.
  The first real login test is step 3 above.
- **Reboots, kernel sysctls, unattended-upgrades actually running.** Not
  covered.

The test containers are **not privileged**. They get `SYS_ADMIN` (systemd
needs it for the sandboxing in the node_exporter unit), `NET_ADMIN` (nft in
the container's own network namespace) and AppArmor unconfined. Without
`CAP_SYS_TIME`, chrony cannot touch the clock of the machine running the
tests.

## Design decisions

- [0001](docs/adr/0001-sshd-drop-in-instead-of-full-template.md) sshd hardening as a drop-in, validated before reload
- [0002](docs/adr/0002-nftables-own-table-instead-of-ufw.md) nftables with one owned table instead of ufw
- [0003](docs/adr/0003-argument-specs-for-input-validation.md) argument_specs for input validation
- [0004](docs/adr/0004-pinned-node-exporter-release-with-checksum.md) pinned node_exporter release with checksum

## Known limitations

- Only Debian 12 and Ubuntu 24.04, amd64 and arm64. `site.yml` refuses
  anything else. Only amd64 is tested.
- No automatic rollback if a firewall or sshd change cuts access. The
  validations catch broken files, not a correct file that locks you out.
  That is why the procedure above starts with one host.
- The molecule images use `latest`, the only tag upstream publishes, so a
  test can break when the image changes. Pinning by digest is possible; I
  preferred to keep getting the base image updates.
- The roles are not packaged as a Galaxy collection; they are used from
  this repo with `roles_path`.
- GitHub Actions has not run yet: CI is written to run the same `make`
  targets as locally, but the AppArmor setting above is only tested on a
  machine without AppArmor.

## Next

- auditd with a small rule set, and fail2ban (or sshd's own `PerSourcePenalties`
  once both distros ship OpenSSH 9.8+).
- An nftables revert timer: apply, wait for confirmation, otherwise restore.
- A textfile metric written by Ansible (baseline version, last run) so
  Prometheus can alert on hosts that drifted.
- Renovate rule to bump `node_exporter_version` and its checksums.

Monitoring side: [homelab-observability](https://github.com/Crypt0Dock/homelab-observability)
scrapes the node_exporter installed here. App delivery:
[k8s-gitops-delivery](https://github.com/Crypt0Dock/k8s-gitops-delivery).
