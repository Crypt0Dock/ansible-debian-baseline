# 1. sshd hardening as a drop-in file, validated before reload

Status: accepted

## Context

The usual way to harden sshd with Ansible is to template the whole
`/etc/ssh/sshd_config`. I don't like it for two reasons.

- The distro owns that file. Debian and Ubuntu ship different defaults
  (Ubuntu 24.04 adds socket activation, cloud images add
  `50-cloud-init.conf`). A full template overwrites them, and every
  `openssh-server` upgrade then asks about a modified conffile, or worse,
  `--force-confnew` replaces my file during an unattended upgrade.
- sshd is the one service I cannot break. Almost every host I touch at work
  is only reachable over SSH. A bad `sshd_config` followed by a restart means
  going through the hypervisor console, if there is one.

Both Debian 12 and Ubuntu 24.04 start `sshd_config` with
`Include /etc/ssh/sshd_config.d/*.conf`.

## Decision

- Only write `/etc/ssh/sshd_config.d/10-baseline.conf`. The main file is not
  touched; the role checks that it contains the `Include` line and stops if
  it does not.
- The name starts with `10-` because sshd keeps the first value it reads for
  a keyword. It has to sort before `50-cloud-init.conf`.
- Validate twice: the template module runs `sshd -t -f` on the new file
  before moving it in place, then a handler runs `sshd -t` on the full
  config. Only if that passes does the next handler reload `ssh`. On a
  reload sshd re-executes itself with the new config; with an invalid file
  it would simply not come back, which is exactly what the check prevents.
- Same idea for sudo: a drop-in in `/etc/sudoers.d/` checked with
  `visudo -cf`. A broken sudoers file is the other classic way to lose root.
- Preflight assertions refuse to run if no admin would have a key, or if
  the user Ansible connects as would be locked out by `AllowGroups` or
  `PermitRootLogin no`.

## Consequences

- dpkg upgrades of openssh-server stay silent.
- The effective config is the merge of several files. To see what sshd
  really uses I rely on `sshd -T`, and the molecule test asserts on its
  output (including the case where a cloud-init file tries to re-enable
  passwords).
- The drop-in cannot remove a setting the main file sets; it can only win
  over it. That has been enough for everything in this role.
- Validation catches syntax errors and unknown keywords, not logical
  mistakes like an `AllowGroups` that excludes me. The preflight checks
  cover the cases I could think of, not all of them. Running with
  `--check --diff` on one host first is still the rule.
