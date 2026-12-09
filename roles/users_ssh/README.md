# users_ssh

Admin accounts with SSH keys, sudo for an admin group, and sshd hardening.

```yaml
users_ssh_admins:
  - name: alice
    comment: Alice Example
    ssh_keys:
      - "ssh-ed25519 AAAA...placeholder alice@example.com"
  - name: bob
    state: absent   # account removed, home directory kept
```

What it does, in order:

1. Preflight checks that fail the run before anything changes:
   at least one present admin has a key, the user Ansible connects as will
   still be allowed in, and `/etc/ssh/sshd_config` includes
   `sshd_config.d/*.conf`.
2. Users, group `sshadmins`, `authorized_keys` with `exclusive: true` (a key
   removed from the inventory is removed from the host).
3. `/etc/sudoers.d/90-baseline-admins`, checked with `visudo -cf` before it
   is written.
4. `/etc/ssh/sshd_config.d/10-baseline.conf`, checked with `sshd -t -f` on
   its own, then the full config is checked with `sshd -t` in a handler
   before the reload. If that fails the host fails and sshd is not reloaded.

The file is named `10-` because sshd keeps the first value it reads: it
must sort before `50-cloud-init.conf`, which turns password logins back on
on some cloud images. The molecule test creates such a file to prove it.

Sudo is `NOPASSWD` by default because the admins have no password (keys
only). Set `users_ssh_sudo_nopasswd: false` and give each user a
`password_hash` (from Vault) if you want sudo to ask for one.

The role does not change the SSH port. On Ubuntu 24.04 sshd is socket
activated and a port change also needs `ssh.socket` to be regenerated, which
is not something I wanted to do blindly.
