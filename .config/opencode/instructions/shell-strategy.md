# Shell strategy reference

Lookup tables for non-interactive command forms on this machine (Termux on
Android 10, aarch64, zsh). Loaded on demand — the always-on rules live in
`~/.config/opencode/AGENTS.md`.

Use the exact flag from the right-hand column. When a command has no
non-interactive form, stop and report rather than forcing it.

## Package managers

`pkg` is Termux's apt wrapper. There is no `sudo` here; `pkg` runs as the
current (unprivileged) user.

| Task | Command | Notes |
|------|---------|-------|
| Install | `pkg install -y pkg` | `-y` answers apt prompts |
| Refresh lists | `pkg update` | |
| Full upgrade | `pkg upgrade -y` | Upgrades everything — ask first, never routine |
| Installed? | `pkg show pkg` | Metadata; `dpkg -s pkg` also works |
| Search | `pkg search query` | |
| Installed list | `pkg list-installed` | |
| Remove | `pkg uninstall pkg` | Config files left; check dependents first |
| Mirror | `mirror status` / `mirror auto` (zsh) | Or `./install.sh --mirror-only` |
| npm install | `npm ci` | Use in a repo with a lockfile, for reproducibility |
| npm publish | `npm publish --provenance` | |
| pip | `pip install --no-input pkg` | Or set `PIP_NO_INPUT=1` |
| cargo | `cargo build --quiet` | Only if installed (`pkg install rust`) |
| go | `go build ./...` | Only if installed (`pkg install golang`) |

Prebuilt glibc binaries (including many Neovim Mason packages) do not run on
Termux; use Termux packages or build from source when available.

## Git

| Action | Command | Notes |
|--------|---------|-------|
| Status | `git status --porcelain=v1 -b` | Machine-readable, no color |
| Diff | `git --no-pager diff --stat` | `--stat` first; full diff only if small |
| Log | `git --no-pager log --oneline -n 20` | |
| Stage | `git add <path>` | Never `-p`, `-i`, or `-A` blindly |
| Commit | `git commit -m "msg"` | Never bare `git commit` (opens editor) |
| Merge | `git merge --no-edit branch` | |
| Pull | `git pull --no-edit --ff-only` | `--ff-only` avoids a surprise merge commit |
| Push | `git push` | Never `--force` without explicit approval |
| Clone | `GIT_TERMINAL_PROMPT=0 git clone <url>` | Fails instead of prompting for credentials |
| Credential input | `git config --global credential.helper` | Never pipe a password into a prompt |
| Undo | `git restore --staged <path>` | Safer than `reset` for staging |

Never: `push --force`, `reset --hard` with uncommitted work, `clean -fdx`,
`rebase -i`, `commit --amend` on a pushed commit.

## Privileged access and services

Termux runs as an unprivileged Android app user. `sudo`, `su`, and `tsu` are not
installed — do not attempt privilege escalation; stop and report if a task
needs root.

Services use runit via termux-services, not systemd:

```bash
sv status sshd          # r: run, down: ..., "normally up, want up" = enabled
sv up sshd
sv restart sshd
```

Service directories live in `$PREFIX/var/service`; `sv-enable <name>` removes the
`down` file so the service starts with the runit daemon (`service-daemon`).

## Network and SSH

```bash
curl --max-time 15 -sSf https://example.com/api      # -f fails on HTTP errors
ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10 user@host
```

`rsync` is not installed by default (`pkg install rsync`); `scp` and `tar` over
ssh work out of the box.

Never `StrictHostKeyChecking=no` — it silently accepts a changed host key.
`accept-new` accepts only unknown keys and refuses changed ones.

## File operations

| Tool | Use | Avoid |
|------|-----|-------|
| `rm` | `rm file`, `rm -r dir` | `-i` prompts; never `rm -rf` on an unverified path |
| `cp` / `mv` | `cp -a src dst` | `-i` prompts; `-n` is the safe overwrite guard |
| `mkdir` | `mkdir -p a/b/c` | |
| `tar` | `tar -xzf f.tgz -C dir` | Extraction is non-interactive by default |
| `unzip` | `unzip -o f.zip -d dir` | `-o` overwrites without prompting |
| `chmod` | `chmod +x script` | No-op on `/sdcard` / `~/storage/shared`; keep scripts in `~/` |
| Disk check | `df -h .`, `du -sh dir` | Before large downloads or builds |

Prefer the **Read/Edit/Write** tools over `sed -i`, `cat > file`, or `tr`.

## Android helpers

| Task | Command | Notes |
|------|---------|-------|
| Wake lock | `termux-wake-lock` / `termux-wake-unlock` | Hold only while long work runs |
| Clipboard | `pbcopy` / `pbpaste` (zsh helpers) | Need Termux:API app (not installed); they print a hint and fail |
| Open file/URL | `open` / `webopen` | From termux-tools |
| Reload terminal settings | `termux-reload-settings` | |

Do not call `termux-battery-status`, `termux-clipboard-*`, or
`termux-notification` directly without the Termux:API add-on app installed —
they hang and leave orphaned `libexec/termux-api` helpers.

## Searching and inspecting

| Instead of | Use | Cap with |
|------------|-----|---------|
| `grep -r` | `rg pattern` (respects `.gitignore`) | `rg -m 20` |
| `find` | `fd pattern` | `fd -d 2` |
| `cat bigfile` | **Read** tool | `offset` / `limit` |
| `less` | `head` / `tail` / `bat --plain` | `head -50` |
| `python` REPL | `python -c "code"` | |
| `node` REPL | `node -e "code"` | |

`bat` and `eza` add headers, line numbers, and ANSI color; use `--plain` /
`--color=never` when the output is parsed or compared.

## Never run

Editors (`vim`, `nano`, `emacs`), pagers (`less`, `more`, `man`), REPLs without
`-c`/`-e`, interactive modes (`git add -p`, `git rebase -i`), interactive shells
(`bash -i`, `zsh -i`), and anything reading stdin indefinitely.

## Per-command environment variables

Set for one command only; never globally as a hang workaround.

| Variable | Value | Effect |
|----------|-------|--------|
| `GIT_TERMINAL_PROMPT` | `0` | git fails instead of prompting for credentials |
| `PIP_NO_INPUT` | `1` | pip fails instead of prompting |
| `DEBIAN_FRONTEND` | `noninteractive` | apt/dpkg UI |
| `CI` | `1` | many tools self-suppress progress UI |
| `NO_COLOR` | `1` | disables ANSI color everywhere |

## Sources

- git: `--no-edit`, `--no-pager`, `--ff-only`, `-m`, `GIT_TERMINAL_PROMPT`
- pkg/apt: `-y`, `pkg show`, `pkg list-installed`
- runit: `sv status|up|restart`, `sv-enable`
- ssh_config(5): `BatchMode`, `StrictHostKeyChecking=accept-new`, `ConnectTimeout`
- curl: `--max-time`, `-sSf`
