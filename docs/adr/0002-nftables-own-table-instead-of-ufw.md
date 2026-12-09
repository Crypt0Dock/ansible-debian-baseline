# 2. nftables with a single owned table instead of ufw

Status: accepted

## Context

I need a default-drop inbound firewall on Debian 12 and Ubuntu 24.04, with
per-host exceptions coming from inventory variables.

Options I looked at:

- **ufw**: installed by default on Ubuntu, not on Debian. The Ansible module
  (`community.general.ufw`) adds rules one by one, so removing a rule from
  the inventory does not remove it from the host unless I also track and
  delete it. The real state lives in ufw's own files, not in something I can
  read in one place.
- **firewalld**: zones and a D-Bus daemon, more than a single server needs.
- **nftables directly**: it is what both distros use underneath anyway
  (iptables is the nft backend on both). One file describes the whole
  ruleset, and `nft -c -f` can check it without applying it.

The trap with nftables is the `flush ruleset` line found in every example,
including Debian's default `/etc/nftables.conf`. On a host running Docker,
libvirt or fail2ban, that line wipes their tables on every reload.

## Decision

- Use nftables. The role renders `/etc/nftables.conf` from a template;
  the inventory is the only source of truth, and a rule removed from it
  disappears on the next run.
- The file manages one table, `inet baseline`, with the
  `table` / `delete table` / `table { ... }` pattern: it replaces my table
  atomically and leaves every other table alone. No `flush ruleset`.
- Check with `nft -c -f` (template `validate:`) before the file is written,
  then reload `nftables.service`.
- Two variables: `firewall_allow` for every host, `firewall_allow_extra` per
  group or host, because group_vars do not merge lists.

## Consequences

- One readable file per host, and `--diff` shows exactly which rule changes.
- A drop in my table cannot be overridden by an accept in another table
  (each base chain sees the packet). That is why `firewall_forward_policy`
  exists: on a Docker host it has to be `accept`.
- No rollback timer. If a rule cuts my own SSH access, the change is
  applied anyway. The SSH rule is always generated, and the preflight is
  "test on one host with `--limit` first". A `nft` + `systemd-run
  --on-active` revert timer is on the list of things to add.
- Testing: in molecule the containers get `NET_ADMIN`, so nft works inside
  the container's own network namespace. The host firewall is not touched.
