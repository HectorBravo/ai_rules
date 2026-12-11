# AI Rules & Skills

Versioned AI **rules** and **skills**, installed into the agent folder under a per-repo **prefix**
so several repos coexist without collisions.

|  | repo location | installed location | prefix applied to |
|---|---|---|---|
| rule | `rules/<name>.md` | `~/.agents/rules/<prefix>-<name>.md` | the **file** name |
| skill | `skills/<name>/` | `~/.agents/skills/<prefix>-<name>/` | the **folder** name |

`~/.agents` = `$HOME/.agents` (Linux, macOS) · `%USERPROFILE%\.agents` (Windows). The prefix is the
`prefix=` value in `rulesync.cfg`.

## First install

```bash
scripts/install.sh --dry-run    # Linux, macOS — see the plan, write nothing
scripts/install.sh              # install
```
```bat
scripts\install.bat --dry-run   :: Windows — see the plan, write nothing
scripts\install.bat             :: install
```

Every rule and skill the repo holds lands in `~/.agents` with the prefix added to its name, and the
repo path is recorded there so nothing needs arguments afterwards.

> **Cline**: it reads its rules from `~/.cline/rules`, not from `~/.agents/rules`. When Cline is
> detected, install also points `~/.cline/rules` at `~/.agents/rules`. If that path is already a
> **folder**, it is renamed to `~/.cline/rules_old` before the link is created and you are told —
> nothing is deleted.

## Install a single rule or skill — just copy it

Installing everything is **not** required: put a single rule file into `~/.agents/rules/`, or a single
skill folder into `~/.agents/skills/`, keeping the name and the folder's inner layout as they are in
the repo, then reload the agent session. Copying over something that is already there replaces its
contents; files that exist only at the destination (a skill's local `.env`) are left alone.

For the `core` rule and the `project_indexer` skill that means:

```
rules/core.md            →  ~/.agents/rules/core.md
skills/project_indexer/  →  ~/.agents/skills/project_indexer/
```

## Backup to repo

```bash
scripts/backup.sh --dry-run     # Linux, macOS — see the plan, write nothing
scripts/backup.sh               # back up
```
```bat
scripts\backup.bat --dry-run    :: Windows — see the plan, write nothing
scripts\backup.bat              :: back up
```

Everything installed under this repo's prefix in `~/.agents` is copied back into `rules/` and
`skills/` with the prefix stripped, then `git status` is printed so you can review before committing.
Local `.env` files, caches and logs are never copied into the repo.

## Let the agent sync it for you — `rules_manager`

`install` also puts the `rules_manager` skill into `~/.agents/skills` (as `<prefix>-rules_manager`), so
an agent can run either direction on request — *"install the repo rules"*, *"back up the rule you just
edited"* — without you touching a command. It finds this repo from the path `install` recorded, shows
the `--dry-run` plan before applying, relays any warnings, and never deletes.

## Nothing is deleted

Both directions only copy and overwrite. Rename or delete an item on one side and the copy on the
other side simply stays there: the scripts flag it as an `ORPHAN` warning and leave the decision to
you, so remove it by hand once you have checked it.

## Layout

```
rules/      rule files, one per ruleset
skills/     one folder per skill
vendored/   reserved for third-party rules/skills (not installed)
scripts/    install.sh|.bat, backup.sh|.bat, README.md
rulesync.cfg  tracked per-repo identity: prefix=, backup exclusions, cline link
```

## Use this repo for your own rules/skills

Clone or copy it, set `prefix=` in `rulesync.cfg` to something of your own, put your rule files in
`rules/` and your skill folders in `skills/`, and run install. Every name the scripts produce follows
that prefix — installed files, installed skill folders, the machine registry and the backup — so
nothing needs editing in `scripts/`, and several of these repos can be installed on one machine
without ever touching each other's items.

Keep `scripts/` and the `skills/rules_manager/` skill: they are the mechanism, and `rules_manager` is
what tells an agent how to run both directions for you. Everything else in `rules/` and `skills/` is
this repo's own content — delete it freely and put yours there. Any rule frontmatter you write should
carry the same prefixed name (`name: <prefix>-<rule>`); the scripts only rename, they never edit
content.
