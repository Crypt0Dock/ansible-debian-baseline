# 3. Validate role inputs with meta/argument_specs.yml

Status: accepted

## Context

The Ansible errors I find hardest to catch are not in the tasks, they are
in the input: a string where a list was expected (`"22"` iterated character by
character), a typo in a choice (`timesyncd` vs `systemd-timesyncd`), a
missing key in a dict. Ansible happily runs with those, and the error shows
up halfway through the play, after some hosts have already changed, or not
at all.

Options: `assert` tasks at the top of each role, or
`meta/argument_specs.yml`, which ansible-core (2.11+) turns into a
validation task that runs before the role's first task.

## Decision

- Every role has a `meta/argument_specs.yml` with types, `choices` and
  `elements` for lists, and suboptions for list-of-dict variables
  (`users_ssh_admins`, `firewall_allow`).
- `assert` is kept only for checks that depend on the host or on several
  variables together, which argument specs cannot express: "at least one
  admin has a key", "the connection user keeps access", "a checksum exists
  for this CPU architecture", "the timezone file exists".
- Variables are prefixed with the role name (ansible-lint `var-naming`).

## Consequences

- A wrong type fails in the first second, on every host, before any change.
- The spec doubles as documentation: `ansible-doc --type role -r roles base`
  prints it.
- The spec does not apply defaults to suboptions. Tasks still use
  `item.state | default('present')`, so defaults are written in two places.
- It is one more file to keep in sync with `defaults/main.yml`. If I add a
  variable and forget the spec, nothing warns me; review has to catch it.
