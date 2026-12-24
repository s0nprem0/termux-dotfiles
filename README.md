# termux-dotfiles

Termux dotfiles for the Huawei MatePad/T10 tablet, ported from the Arch/WSL
dotfiles. Everything runs natively in Termux — no proot required for the shell,
tmux, git, or Neovim.

## What's included

```text
.
├── install.sh              # install packages, deploy symlinks, clone plugins
├── uninstall.sh            # remove managed symlinks, optionally restore backups
├── .zshenv                 # sets ZDOTDIR=~/.config/zsh
└── .config/
    ├── zsh/                # shell config (zsh)
    ├── tmux/               # tmux config + yank.sh clipboard helper
    ├── git/                # shared git config + hosts/termux.gitconfig
    ├── nvim/               # LazyVim-based Neovim config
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

## Install on the tablet

In Termux (install the APK from F-Droid or GitHub, not the Play Store build):

```bash
pkg install -y git
git clone <your-repo-url> ~/termux-dotfiles
cd ~/termux-dotfiles
./install.sh --dry-run
./install.sh
exec zsh
```

`<your-repo-url>` is this repo after you push it to your Git host. If you only
want the config links without installing packages:

```bash
./install.sh --no-packages
```

The installer is idempotent and backs up existing real config files/dirs to
`*.bak` before linking.

## Termux-specific adaptations

These are the only differences from the Arch dotfiles:

| Area | Arch/WSL | Termux |
|------|----------|--------|
| Runtime dir | `/run/user/$UID` | `$TMPDIR/xdg-runtime-$UID` (Termux has no `/tmp` or `/run/user`) |
| Clipboard | `clip.exe` / PowerShell | Termux:API `termux-clipboard-set` / `termux-clipboard-get`, guarded by an app-responds probe |
| Tmux yank | `clip.exe` | `yank.sh` copies to tmux buffer and best-effort to Termux:API clipboard |
| Neovim clipboard | WSL clipboard bridge | Termux:API clipboard when the add-on app responds |
| Neovim Discord RPC | enabled | disabled (no value on tablet) |
| Neovim image previews | enabled | disabled (unreliable in Termux) |
| Lua LSP | Mason `lua_ls` | Termux `pkg install lua-language-server` (avoids glibc binary) |
| Git credentials | libsecret / Windows GCM | in-memory `cache --timeout=3600` + SSH keys |
| WSL interop | `explorer`, `wslpath`, etc. | removed; Termux `open`/`webopen` instead |
| Terminal font | kitty `GohuFont 11 Nerd Font Mono` | `~/.termux/font.ttf` downloaded by `install.sh` (no Termux:Styling app) |
| Terminal colors | kitty `colors.conf` | `~/.termux/colors.properties` with the same palette |
| Terminal keys/bell | tmux/kitty settings | `~/.termux/termux.properties` (extra keys bar, no bell, margins) |
| Tablet SSH server | not applicable | Termux:Boot script `~/.termux/boot/start-sshd` (port 8022) |

## Connect to the tablet from Arch (SSH)

`install.sh` links a Termux:Boot script to
`~/.termux/boot/start-sshd`, which runs `termux-wake-lock` and `sshd` at device
boot. The Termux:Boot add-on app is a manual install from the same source as
Termux.

1. Install **Termux:Boot** on the tablet and launch it once so Android
   registers the boot receiver.
2. Start the server immediately (or reboot the tablet to have the boot script
   start it):
   ```bash
   sshd
   termux-wake-lock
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

## Useful commands

```bash
termux-wake-lock       # keep Termux alive during builds/downloads
termux-wake-unlock
tmux new -As dev       # persistent local dev session
```

Useful helpers added when their commands exist: `pbcopy`, `pbpaste`, `open`,
`webopen`, `awake`, `asleep`. `pbcopy`/`pbpaste` check on first use that the
Termux:API add-on app is installed and responding.

## Updating

```bash
cd ~/termux-dotfiles
git pull
./install.sh --dry-run
./install.sh
```

## Rollback

```bash
./uninstall.sh --dry-run
./uninstall.sh
./uninstall.sh --restore-backups
```

Only symlinks that point into this repo and a Nerd Font installed by
`install.sh` (verified by its recorded SHA-256) are removed. This includes the
`~/.termux/boot/start-sshd` boot script; the Termux:Boot app and `openssh`
package remain installed. Packages and cloned zsh plugins are not uninstalled.
Existing `~/.termux/font.ttf` files that were not installed by this repo are
left alone.
