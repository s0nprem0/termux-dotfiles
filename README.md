# termux-dotfiles

Termux dotfiles for the Huawei MatePad/T10 tablet, ported from the Arch/WSL
dotfiles. Everything runs natively in Termux — no proot required for the shell,
tmux, git, or Neovim.

## What's included

```text
.
├── install.sh              # pick fastest mirror, install packages, deploy symlinks, clone plugins
├── uninstall.sh            # remove managed symlinks, optionally restore backups
├── update.sh               # pull, update plugins, re-run install.sh, verify
├── backup.sh               # snapshot/restore ~/.config, ~/.termux, ~/.zshenv (optional $PREFIX backup)
├── .zshenv                 # sets ZDOTDIR=~/.config/zsh
└── .config/
    ├── zsh/                # shell config (zsh)
    ├── tmux/               # tmux config, yank.sh, status.sh (battery + clock)
    ├── git/                # shared git config + hosts/termux.gitconfig
    ├── nvim/               # LazyVim-based Neovim config
    ├── opencode/           # OpenCode config, agents, skills, commands, plugin
    └── termux/             # colors.properties, termux.properties, boot/start-sshd
```

## Terminal styling without Termux:Styling

`install.sh` styles Termux directly through files the app reads on startup, so
the Termux:Styling add-on APK is not needed (and should not be installed, since
it would overwrite `~/.termux/font.ttf`):

- **Nerd Font** — downloads GohuFont 11 Nerd Font Mono (same as kitty on Arch)
  from the pinned Nerd Fonts `v3.5.1` release, verifies the archive and font
  SHA-256, and installs it to `~/.termux/font.ttf`. This makes eza, tmux, and
  Neovim glyphs render correctly.
- **Colors** — symlinks `~/.termux/colors.properties` to
  `.config/termux/colors.properties`, matching the Arch kitty palette.
- **App settings** — symlinks `~/.termux/termux.properties` to
  `.config/termux/termux.properties` (no bell, margins, bar cursor, and a
  two-row extra-keys bar with ESC/CTRL/ALT, arrows, and popup punctuation).
- **Clipboard** — `termux-api` is installed, but the separate Termux:API
  add-on app is still required for clipboard. `pbcopy`/`pbpaste`, Neovim's
  clipboard provider, and tmux yanks probe/guard against the app being absent:
  tmux always copies to the tmux buffer and only adds the Android clipboard
  when it responds; zsh prints a clear hint instead of failing silently.
- **Reload** — runs `termux-reload-settings` at the end of install. To apply
  manual edits later, run `termux-reload-settings` yourself (or restart
  Termux).

The font download is about 17 MB once; it is skipped when the same font is
already installed. To skip it entirely (offline install), run:

```bash
./install.sh --no-font
```

If you bump `NERD_FONT_VERSION` in `install.sh`, update the archive and font
SHA-256 values next to it.

## Package mirror selection

Before refreshing package lists, `install.sh` benchmarks the Termux mirrors
bundled in `$PREFIX/etc/termux/mirrors` (12 in parallel, 5 s timeout each),
pinging each mirror's `dists/stable/Release`. It pins the fastest reachable
mirror in `$PREFIX/etc/termux/chosen_mirrors` and rewrites the apt sources
(`sources.list` or `sources.list.d/*.sources`, including `root`/`x11` when
present) to match. This avoids the slow or blocked default mirror and also
works when `termux-change-repo` is not installed yet.

- Skip it with `./install.sh --no-mirror` (for example, if you prefer
  `termux-change-repo`'s rotating mirror group).
- `./install.sh --check` verifies the selected mirror responds and reports the
  pinned mirror.
- The `mirror` helper is available in zsh on Termux:
  `mirror status` (current mirror + latency), `mirror auto` (re-benchmark and
  pin the fastest, same as `./install.sh --mirror-only`), and
  `mirror group [name]` to switch to a rotating group (`all`, `asia`,
  `chinese_mainland`, `europe`, `north_america`, `oceania`, `russia`, or
  `south_america`).
- If the pinned mirror later becomes unreachable, run `mirror auto` or rerun
  `./install.sh` (or `./update.sh`, which re-benchmarks) to pick a new fastest
  mirror, or use `mirror group` / `termux-change-repo` for automatic failover.

## OpenCode

`install.sh` symlinks `~/.config/opencode` to `.config/opencode`, importing the
agents, skills, commands, instructions, and plugins from the Arch dotfiles.
Local state such as `.config/opencode/service.json` stays ignored. The
`opencode.jsonc` provider config still expects its own secrets on the machine
(for example `CONTEXT7_API_KEY` and `~/.secrets/freellmapi-key`).

## Install on the tablet

In Termux (install the APK from F-Droid or GitHub, not the Play Store build):

```bash
pkg install -y git
git clone https://github.com/s0nprem0/termux-dotfiles ~/termux-dotfiles
cd ~/termux-dotfiles
./install.sh --dry-run
./install.sh
./install.sh --check      # read-only verification
exec zsh
```

`<your-repo-url>` is this repo after you push it to your Git host. If you only
want the config links without installing packages:

```bash
./install.sh --no-packages
```

`./install.sh --check` is a read-only doctor: it verifies the managed symlinks,
`host.gitconfig`, the Nerd Font checksum, required commands, zsh plugins, and
reports warnings for manual steps (Termux:API app, Neovim bootstrap, default
shell, sshd listening on 8022). It exits non-zero if any hard check fails, so
it is safe to run after reboots or updates.

The installer is idempotent and backs up existing real config files/dirs to
`*.bak` before linking. `~/.config/git/host.gitconfig` is copied from
`.config/git/hosts/termux.gitconfig` (with the same `.bak` rotation when it
differs) rather than symlinked, so machine-local overrides are not tracked by
git.

## Termux-specific adaptations

These are the only differences from the Arch dotfiles:

| Area                  | Arch/WSL                           | Termux                                                                                       |
| --------------------- | ---------------------------------- | -------------------------------------------------------------------------------------------- |
| Runtime dir           | `/run/user/$UID`                   | `$TMPDIR/xdg-runtime-$UID` (Termux has no `/tmp` or `/run/user`)                             |
| Clipboard             | `clip.exe` / PowerShell            | Termux:API `termux-clipboard-set` / `termux-clipboard-get`, guarded by an app-responds probe |
| Tmux yank             | `clip.exe`                         | `yank.sh` copies to tmux buffer and best-effort to Termux:API clipboard                      |
| Neovim clipboard      | WSL clipboard bridge               | Termux:API clipboard when the add-on app responds                                            |
| Neovim Discord RPC    | enabled                            | disabled (no value on tablet)                                                                |
| Neovim image previews | enabled                            | disabled (unreliable in Termux)                                                              |
| Lua LSP               | Mason `lua_ls`                     | Termux `pkg install lua-language-server` (avoids glibc binary)                               |
| Git credentials       | libsecret / Windows GCM            | in-memory `cache --timeout=3600` + SSH keys                                                  |
| WSL interop           | `explorer`, `wslpath`, etc.        | removed; Termux `open`/`webopen` instead                                                     |
| Terminal font         | kitty `GohuFont 11 Nerd Font Mono` | `~/.termux/font.ttf` downloaded by `install.sh` (no Termux:Styling app)                      |
| Terminal colors       | kitty `colors.conf`                | `~/.termux/colors.properties` with Matugen base + Catppuccin-aligned ANSI hues |
| Terminal keys/bell    | tmux/kitty settings                | `~/.termux/termux.properties` (extra keys bar, no bell, margins)                             |
| Shell prompt          | one-line with path                 | same one-line path-only prompt (Alt+P toggles two-line; no user@host)                        |
| Tablet SSH server     | not applicable                     | `termux-services` (runit) `sshd` service (port 8022) + Termux:Boot script to start it         |

## Connect to the tablet from Arch (SSH)

`install.sh` installs `termux-services`, enables `sshd` as a runit service
(`sv-enable sshd`), and links a Termux:Boot script to
`~/.termux/boot/start-sshd`, which runs `termux-wake-lock` and starts the
service at device boot. The service auto-restarts `sshd` if it dies. The
Termux:Boot add-on app is a manual install from the same source as Termux.

1. Install **Termux:Boot** on the tablet and launch it once so Android
   registers the boot receiver.
2. Start the service immediately (or reboot the tablet to have the boot script
   start it):
   ```bash
   termux-wake-lock
   sv-enable sshd        # enable auto-start; ./install.sh already does this
   sv status sshd
   ```
   `sshd` listens on port `8022`. Find the tablet's IP in Android Wi-Fi
   details (or run `termux-wifi-connectioninfo` in Termux); the Termux user is
   printed by `whoami`.
3. Authorize Arch's public key on the tablet. Generate one on Arch if needed
   (`ssh-keygen -t ed25519`), then from the tablet (which already has SSH
   access to Arch from the step below):
   ```bash
   mkdir -p ~/.ssh && chmod 700 ~/.ssh
   ssh son@192.168.254.152 'cat ~/.ssh/id_ed25519.pub' >> ~/.ssh/authorized_keys
   chmod 600 ~/.ssh/authorized_keys
   ```
4. From Arch:
   ```bash
   ssh -p 8022 <termux-user>@<tablet-ip>
   ```
   Or add to Arch's `~/.ssh/config`:
   ```sshconfig
   Host tablet
     HostName <tablet-ip>
     Port 8022
     User <termux-user>
     IdentityFile ~/.ssh/id_ed25519
   ```

Exclude Termux from Android battery optimization and keep `termux-wake-lock`
active, otherwise Android may kill `sshd` in the background. Only expose port
8022 on your LAN; use Tailscale/WireGuard for remote access.

## Manual steps after install

1. **Termux:API app** — install the add-on APK from the same source as Termux
   (F-Droid or GitHub; plugin APKs must match Termux's signature). This makes
   clipboard helpers work. The `termux-api` package is installed by
   `install.sh`, but the app is separate; without it `pbcopy`/`pbpaste` print a
   hint and Neovim falls back to its native clipboard provider.
2. **Neovim** — first launch downloads LazyVim and plugins:
   ```bash
   nvim
   ```
   Run `termux-wake-lock` first if it takes a while.
3. **SSH key to Arch WSL** — generate a key and add it to Arch:
   ```bash
   ssh-keygen -t ed25519 -C "huawei-tablet"
   ssh-copy-id son@192.168.254.152
   ```
   Then connect with:
   ```bash
   ssh son@192.168.254.152
   # or, with mosh + tmux:
   mosh son@192.168.254.152 -- tmux new -As dev
   ```
4. **Keep working files in `~/projects`**, not `/sdcard`. Shared storage is
   slow and mounted noexec.

## Backup and restore

`backup.sh` snapshots `~/.config`, `~/.termux`, and `~/.zshenv` into
`$XDG_STATE_HOME/termux-dotfiles/backups` (default
`~/.local/state/termux-dotfiles/backups`), keeping the newest 5 snapshots:

```bash
./backup.sh                      # snapshot dotfiles
./backup.sh --full               # also run termux-backup for $PREFIX
./backup.sh --list               # show available snapshots
./backup.sh --restore            # restore newest, saving current state first
./backup.sh --restore FILE       # restore a specific snapshot
```

`./install.sh --backup` and `./update.sh --backup` create a snapshot before
deploying. Restore only touches the three managed dotfiles paths and writes a
safety snapshot of the current state first.

## Useful commands

```bash
termux-wake-lock       # keep Termux alive during builds/downloads
termux-wake-unlock
tmux new -As dev       # persistent local dev session
notify pkg upgrade     # notify (and vibrate) when a command finishes
mirror status          # show current Termux mirror and latency
mirror auto            # benchmark and pin the fastest mirror
sv status sshd         # check the sshd runit service
```

Useful helpers added when their commands exist: `pbcopy`, `pbpaste`, `open`,
`webopen`, `awake`, `asleep`, `notify`, `mirror`. `pbcopy`/`pbpaste` and
`notify` check on first use that the Termux:API add-on app is installed and
responding; `notify` falls back to printing the result if not.

## Updating

```bash
cd ~/termux-dotfiles
./update.sh --dry-run
./update.sh
```

`update.sh` runs `git pull --ff-only`, updates the cloned zsh plugins, syncs
Neovim plugins headlessly (`nvim --headless "+Lazy! sync" +qa`), re-runs
`install.sh` (which also re-benchmarks the package mirror), and finishes with
`./install.sh --check`. Set `SKIP_UPGRADE=1` to skip `pkg upgrade` during the
install step. Use `--backup` to snapshot dotfiles first, or `--no-pull`,
`--no-mirror`, `--no-plugins`, `--no-nvim`, or `--no-install` to skip
individual steps.

## Rollback

```bash
./uninstall.sh --dry-run
./uninstall.sh
./uninstall.sh --restore-backups
```

Only symlinks that point into this repo, a generated
`~/.config/git/host.gitconfig` that still matches the repo source, and a Nerd
Font installed by `install.sh` (verified by its recorded SHA-256) are removed.
This includes the `~/.termux/boot/start-sshd` boot script; the Termux:Boot app
and `openssh` package remain installed. A `host.gitconfig` you edited locally is
left alone. Packages and cloned zsh plugins are not uninstalled. Existing
`~/.termux/font.ttf` files that were not installed by this repo are left alone.
The pinned package mirror (`$PREFIX/etc/termux/chosen_mirrors` and the apt
sources rewritten by `install.sh`) is system config and is not reverted.
