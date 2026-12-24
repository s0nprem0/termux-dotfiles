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
    ├── tmux/               # tmux config
    ├── git/                # shared git config + hosts/termux.gitconfig
    ├── nvim/               # LazyVim-based Neovim config
    └── termux/             # colors.properties + termux.properties (~/.termux)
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
| Clipboard | `clip.exe` / PowerShell | Termux:API `termux-clipboard-set` / `termux-clipboard-get` |
| Tmux yank | `clip.exe` | `termux-clipboard-set` when available |
| Neovim clipboard | WSL clipboard bridge | Termux:API clipboard when available |
| Neovim Discord RPC | enabled | disabled (no value on tablet) |
| Neovim image previews | enabled | disabled (unreliable in Termux) |
| Lua LSP | Mason `lua_ls` | Termux `pkg install lua-language-server` (avoids glibc binary) |
| Git credentials | libsecret / Windows GCM | in-memory `cache --timeout=3600` + SSH keys |
| WSL interop | `explorer`, `wslpath`, etc. | removed; Termux `open`/`webopen` instead |
| Terminal font | kitty `GohuFont 11 Nerd Font Mono` | `~/.termux/font.ttf` downloaded by `install.sh` (no Termux:Styling app) |
| Terminal colors | kitty `colors.conf` | `~/.termux/colors.properties` with the same palette |
| Terminal keys/bell | tmux/kitty settings | `~/.termux/termux.properties` (extra keys bar, no bell, margins) |

## Manual steps after install

1. **Termux:API app** — install the add-on APK from the same source as Termux
   (F-Droid or GitHub; plugin APKs must match Termux's signature). This makes
   clipboard and `open` helpers work. The `termux-api` package is installed by
   `install.sh`, but the app is separate.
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

Useful aliases added when Termux:API is available: `pbcopy`, `pbpaste`, `open`,
`webopen`, `awake`, `asleep`.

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
`install.sh` (verified by its recorded SHA-256) are removed. Packages and cloned
zsh plugins are not uninstalled. Existing `~/.termux/font.ttf` files that were
not installed by this repo are left alone.
