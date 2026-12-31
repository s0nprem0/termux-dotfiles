# Global agent rules

Personal rules for every session on this machine. They are not suggestions — if a
rule here conflicts with a task instruction, say so before proceeding.

Environment: **Termux on Android 10 (aarch64, Huawei tablet)**, shell is **zsh**,
OpenCode 2. No systemd, no root/sudo. `$PREFIX` is
`/data/data/com.termux/files/usr`; home is `/data/data/com.termux/files/home`.

## Shell commands run non-interactively

No TTY, no `.zshrc`. Aliases and interactive shell functions are absent, so `ls`
is real `ls`, not `eza`. Anything that waits for input, opens a pager, or starts
an editor will hang until it is killed.

## Bound every command

Wrap anything that might block in `timeout`:

```bash
timeout 30 git fetch          # exit 124 == killed, treat as failure, not success
timeout 60 curl --max-time 15 -sSf https://api.example.com/health
```

Also set the tool's own timeout where one exists — `curl --max-time`,
`ConnectTimeout=10` for ssh/rsync, `--timeout` for package managers.

**Never run a server or long-lived process in the foreground.** `npm run dev`,
`ssh -t`, a REPL, `tail -f`. Background it, send output to a log, then read the
log:

```bash
npm run dev > "$TMPDIR/dev.log" 2>&1 &
sleep 3; tail -20 "$TMPDIR/dev.log"
```

For long builds or downloads, run `termux-wake-lock` first so Android does not
kill Termux when the screen sleeps, and `termux-wake-unlock` when done.

## Cap output

Unbounded output is the fastest way to waste a context window. It is the most
common real failure here, more than hangs.

- Bound listers and readers: `head -50`, `tail -30`, `git log -n 20`,
  `rg -m 20`, `fd -d 2 | head`.
- `wc -l` before printing something unknown. Do not `cat` a file you have not
  sized — use the **Read** tool, which takes `offset`/`limit`.
- Long builds: redirect to a log and grep the log, never stream it.
  `npm ci > "$TMPDIR/ci.log" 2>&1; tail -40 "$TMPDIR/ci.log"`
- Disable color when output will be parsed or compared: `--color=never`.
- For edits use **Read**/**Edit**/**Write**/**Grep**/**Glob**, not `sed -i`,
  `cat >`, or `grep -r`. Shell is for building, testing, and inspecting.

## Never blanket-approve a prompt

`yes |`, heredoc-fed answers, `--force` on an unknown tool. These convert a
visible stop into a silent wrong action. There is no `sudo`/`tsu` here — never
attempt privilege escalation; if something truly needs root, stop and report.

In order of preference:

1. The tool's own non-interactive flag (`pkg install -y pkg`, `git commit -m`).
2. Fail fast and visibly.
3. Stop and report what needs the user's credentials or approval.

## Be destructive only after verifying

`rm -rf`, `git reset --hard`, `git clean`, `pkg uninstall`, force-push, history
rewrites: confirm the target exists and is what you think it is (`ls -d` the path)
before running, and ask first if it touches work that is not committed. Never
build a destructive command from an unvalidated variable. Check reverse
dependencies before uninstalling a package (`pkg show`).

## Keep secrets out of commands

No tokens in argv — they land in `ps` output and shell history. Use environment
variables. Never `cat` a credential file, never echo a secret to verify it, never
write one into a log or a committed file.

## Git safety rails

Never `push --force`, `reset --hard` over uncommitted work, `clean -fdx`, or amend
a pushed commit without asking. Default to `git --no-pager`. Check `git status`
before and after anything history-changing, and report what actually changed.

## Termux / Android specifics

- **No systemd, no root.** Services run under runit via termux-services:
  `sv status <svc>`, `sv up <svc>`, `sv restart <svc>`; service dirs live in
  `$PREFIX/var/service`. Never call `systemctl`, `sudo`, or `pacman`. The package
  manager is `pkg` (an apt wrapper): `pkg install -y <pkg>`, `pkg show <pkg>`,
  `pkg list-installed`, `pkg uninstall <pkg>`.
- **Keep working files in `~/`** (e.g. `~/projects`), not `/sdcard` or
  `~/storage/shared`. Shared storage is FUSE: slow, no inotify (file watchers /
  `--watch` appear to hang), and some paths are mounted noexec. Use shared
  storage only to exchange files with Android apps.
- **There is no `/tmp` and no `/run/user`.** `$TMPDIR` is `$PREFIX/tmp`; use it
  instead of hardcoded `/tmp`. The XDG runtime dir is
  `$TMPDIR/xdg-runtime-$UID` (set in `.zshenv`).
- **Prebuilt glibc/x86_64 binaries usually do not run** (aarch64, Android
  bionic, no glibc). Prefer `pkg install`, npm/pip packages, or source builds.
  Some Neovim Mason packages fail with "The current platform is unsupported." —
  install that tool from Termux instead (e.g. `pkg install stylua`,
  `lua-language-server`).
- **Termux:API add-on app is not installed** (only `com.termux`). Clipboard,
  battery, notification, and vibration commands (`termux-clipboard-*`,
  `termux-battery-status`, `termux-notification`, `termux-vibrate`) do not
  respond and can hang when called directly, leaving orphaned
  `libexec/termux-api` helpers. Use the guarded zsh helpers (`pbcopy`, `pbpaste`,
  `notify`) which fail with a hint, or skip Android integration. Never call
  `termux-battery-status` in a loop.
- **Termux:Boot app is not installed.** `~/.termux/boot/start-sshd` will not run
  at device boot; `sshd` starts only when Termux/runit is running (managed by the
  `sshd` runit service on port 8022).
- **Dotfiles live in `~/termux-dotfiles`.** `~/.config/{zsh,tmux,git,nvim,opencode}`,
  `~/.termux/{colors,termux}.properties`, and `~/.zshenv` are symlinks into that
  repo; edit the repo files, not the symlinks. Run
  `~/termux-dotfiles/install.sh --check` to verify the installed state.
- **Package mirror:** pinned by `install.sh`. If `pkg` fails, use the zsh
  helpers `mirror status` and `mirror auto`, or rerun
  `./install.sh --mirror-only`.

## zsh is not bash

The shell is zsh, so two silent differences bite:

- **No word splitting.** `for x in $var` iterates once in zsh, once per word in
  bash. Use an array, or `${=var}` to force splitting.
- **Unmatched globs are a hard error.** `rm *.log` fails with "no matches found"
  when no log exists, instead of passing the literal string through.

For anything multi-line or loop-heavy, write it as `bash -c '...'` rather than
assuming bash semantics.

## Verify, do not assume

Check before acting: `command -v <tool>`, `pkg show <pkg>` or
`pkg list-installed`, `test -e <path>`. A command that reports success is not
proof — read the output, and check the exit code. Report what you verified and
what you skipped.

## Per-command reference

`~/.config/opencode/instructions/shell-strategy.md` — exact
non-interactive flags for pkg/apt, git, npm, ssh, curl, tar, and the other tools
on this box. Read it with the **Read** tool when you need the specific flag for
a specific command; skip it for routine work.
