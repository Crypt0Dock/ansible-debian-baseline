# firewall

nftables host firewall: inbound dropped by default, established traffic,
loopback, ICMP and SSH allowed, plus the ports you list.

```yaml
# group_vars/all.yml: every host
firewall_allow:
  - port: 9100
    sources: ["10.0.10.5/32"]
    comment: prometheus scrape

# group_vars/web.yml: added on top
firewall_allow_extra:
  - port: 443
    comment: https
```

Two lists because Ansible does not merge lists between group_vars files:
`firewall_allow` is for everyone, `firewall_allow_extra` per group or host.
`sources` accepts IPv4 and IPv6 addresses or CIDRs.

The role owns one table, `inet baseline`, written to `/etc/nftables.conf`
and loaded by `nftables.service`. It does not `flush ruleset`, so tables
created by Docker, libvirt or fail2ban survive a reload. The file is checked
with `nft -c -f` before it replaces the old one.

Docker hosts need `firewall_forward_policy: accept`, otherwise container
traffic is dropped in the forward hook.

There is no automatic rollback timer. If you restrict `firewall_ssh_sources`,
check that the machine running Ansible is in it, and test on one host first.
