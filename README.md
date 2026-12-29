# Shell-Setup

A modular, cross-platform Zsh and development environment configuration for **Termux (Android)**, **macOS**, **Linux**, and **iSH (Alpine on iOS)**.

## Features

- **Selectable modules**: Shell environment, Neovim, Git accounts & SSH, Extensions, and Uninstall — plus an optional Ubuntu/Debian proot-distro bootstrap. Install only what you need; each module is self-sufficient.
- **Change-aware updates**: every file copied into `$HOME` is checked first. Missing files are installed, identical files are skipped, and files that differ from the setup are only patched after confirmation — your current copy is always kept as `<file>.bak.<timestamp>` (`--yes` auto-accepts).
- **Modular Zsh**: Core shell modules are maintained in `zsh/` (`aliases.zsh`, `git-aliases.zsh`, `git-functions.zsh`, `prompt.zsh`), copied to `~/.zsh/`, and sourced dynamically by `~/.zshrc`.
- **Environment Base Configs**: Platform-specific shortcuts (`base.sh`) installed as `~/.zsh/base.zsh` (e.g., Homebrew aliases on macOS, pkg/storage aliases on Termux, sudo-aware apt aliases on Ubuntu/Debian, and apk aliases on iSH/Alpine).
- **Neovim as the default editor**: Config from `.config/nvim/` is installed to `~/.config/nvim`, with an `EDITOR`/`VISUAL` block appended to `~/.zshrc` and `git core.editor` set. Owned exclusively by Option 2.
- **Unified Git Utilities & Submodule Shortcuts**: Comprehensive Git aliases and submodule commands merged into `zsh/git-aliases.zsh` with descriptions, example usages, safety indicators (`[DESTRUCTIVE]`), and auto-resetting author overrides (`gcase`).
- **Git accounts without leaking data**: `customizeGit.sh` writes accounts and generated wrappers only under `$HOME`. The repository ships no usernames, emails, or private wrappers.
- **SSH key audit**: existing keys in `~/.ssh` are inspected and can be mapped to a Git account or to commit signing without regenerating them. New `ed25519` keys, `allowed_signers`, and host aliases are handled by `ssh-setup`.
- **Termux SSH backup**: `Termux/ssh-backup.sh` backs up `~/.ssh` plus `~/.config/git/{allowed_signers,accountList}` from Termux native and every proot-distro container as a single passphrase-encrypted GPG archive (`Termux-SSH-Backup.tar.gpg`) in Android shared storage, with a matching restore flow, local safety copies, and automatic cleanup after a successful restore. No key file is used.
- **Selectable extensions**: a multi-select picker (Space to toggle, Enter to install) for individual languages (Python, Node.js, PHP, Go, Rust, Java), CLI tooling (ripgrep, fd, fzf, jq, tmux, gh, …; installing **eza** offers a Nerd Font for its icons), Markdown previewers (**leaf**, **glow**), the Flutter SDK on Linux/macOS, and AI coding tools (Antigravity, plus OpenCode inside proot-distro and experimentally on the ARM64 iSH fork) instead of everything at once. On iSH, the catalog is limited to Alpine `apk` packages, plus experimental OpenCode on the ARM64 fork.
- **Extension uninstall**: Option 6 lists only tools that are currently installed and removes the selected ones — OS packages through `apt`/`brew`/`pkg`/`apk`, and upstream-installed tools (uv, Bun, pnpm, Deno, Flutter, OpenCode, Antigravity, leaf, glow) from their `$HOME` directories.
- **System Cleanup & Storage Inspection**: Tailored storage usage inspection aliases (`hdu`, `pdu`, `sdu`, etc.) and cache cleanup scripts for macOS (`Mac/clean-up.sh`, `Mac/chrclean.sh`) and Termux (`Termux/clean-up.sh`).

---

## Quick Start

### One-liner (no clone required)

```bash
curl -fsSL https://raw.githubusercontent.com/Qiupi3/Shell-Setup/main/install.sh | bash
```

The script downloads the current `main` tarball to a temporary directory,
re-runs the installer from there, and removes it afterwards. It attaches the
controlling terminal, so the interactive menu and the extension picker work
even though stdin is a pipe. It also drains the remaining script bytes before
exiting, so curl never ends with `(23) Failure writing output to destination`.

On a fresh **iSH** install (which may only have BusyBox `ash`), save the script
and run it with `sh` instead; see the [iSH section](#ish-alpine-on-ios).

Pass flags with `bash -s --`:

```bash
curl -fsSL https://raw.githubusercontent.com/Qiupi3/Shell-Setup/main/install.sh \
  | bash -s -- --all
```

### After installation: load zsh correctly

`~/.zshrc` is a **zsh** file. If the installer was launched from bash (the
normal case for `curl | bash`), `source ~/.zshrc` will fail with
`setopt: command not found` or `parse error near '('`. Start zsh instead:

```bash
exec zsh
```

`exec zsh` replaces the current bash process, so aliases, generated Git
functions, the prompt, and the tool `PATH` are available immediately — no need
to close Termux or re-enter proot-distro. A new terminal will use zsh
automatically after Option 1 sets it as the default shell.

### From a clone

Run the universal installer from the repository root:

```bash
cd ~/Shell-Setup
./install.sh
```

Running without arguments launches an interactive menu:

```text
=== Shell-Setup Installer (linux) ===

  What would you like to set up?

    1) Shell environment   — Zsh, aliases, plugins, ~/.zshrc (offers Neovim)
    2) Neovim editor       — config, EDITOR/VISUAL, git core.editor
    3) Git accounts & SSH  — accounts, SSH keys, clone wrappers
    4) Proot-distro        — Termux only: install Ubuntu/Debian + Option 1
    5) Extensions          — multi-select languages and CLI tools
    6) Uninstall           — remove installed extensions
    7) Everything          — run 1 → 2 → 3 → 5
    q) Quit (or press Esc)
```

### What each module installs

| Option | Packages | Files |
|---|---|---|
| 1. Shell | `zsh`, `git`, `ca-certificates`; optional QoL tools | `zsh/*.zsh` → `~/.zsh/`, `base.sh` → `~/.zsh/base.zsh`, `ENV/.zshrc` → `~/.zshrc`, syntax-highlighting plugin |
| 2. Neovim | `neovim` | `.config/nvim/` → `~/.config/nvim/`, editor block in `~/.zshrc`, `git core.editor` |
| 3. Git & SSH | `openssh-client` (Linux), `openssh-client-default` (iSH) | `~/.ssh/config`, `~/.ssh/setup.sh`, `~/.config/git/accountList`, `~/.zsh/git-functions.zsh`, generated `~/.zsh/git-custom.zsh` |
| 4. Proot-distro (Termux) | `proot-distro`, chosen Ubuntu/Debian image | Option 1 applied inside the selected container |
| 5. Extensions | selected only | none |
| 6. Uninstall | none (removes selected) | Removes selected extensions: OS packages via the package manager, upstream tools from their `$HOME` directories |

**Essentials are not a separate option.** Each module installs the packages it
needs. The recommended CLI tools (`tree`, `which`, `man`, `less`, `curl`,
`wget`, `unzip`, `file`, `ps`) are offered at the end of Option 1, defaulting to
**no**, and the installer lists exactly which features will not work if skipped.

### Updating an existing installation (patch prompts)

Nothing under `$HOME` is overwritten blindly. For every file the installer
copies out of the repository it first checks the destination:

- **missing** → installed;
- **identical content** → reported as `already up to date`;
- **different content** (the setup ships a newer version, or you customized
  the file) → the file is listed with a unified diff preview and you are asked
  before it is patched. The preview is `delta`-styled when `git-delta` is
  available on a terminal, and plain otherwise; `~/.ssh` diffs are skipped.
  Accepting keeps your current copy next to the new one as
  `<file>.bak.<timestamp>`; declining leaves your file untouched.

Directory trees (`~/.config/nvim/`, `~/.termux/`, `~/.zsh/*.zsh`) ask once for
the whole list of differing files instead of prompting per file. Prompts
default to **yes** for setup-owned files and to **no** for `~/.ssh/config`,
which usually holds personal host entries. `~/.config/git/accountList` is only
created when missing (your accounts are never replaced), and `~/.gitconfig`
is only copied when missing — afterwards setup settings are applied through
`git config --global` so your customizations survive.

Non-interactive runs (no terminal, EOF at a prompt) keep your files. Pass
`--yes` (or set `SHELL_SETUP_ASSUME_YES=1`) to accept the patches
automatically — the backups are still written.

### Nerd Font icons (eza)

Option 5's **eza** installer offers to add a Nerd Font, because eza's `--icons`
output needs one. Accepting installs:

- **Linux** → `SymbolsNerdFont*.ttf` in `~/.local/share/fonts/`, plus the
  bundled `10-nerd-font-symbols.conf` in `~/.config/fontconfig/conf.d/`, then
  refreshes the fontconfig cache. Terminals use them as fallback glyphs, so
  your current terminal font stays in place. Fontconfig must be installed
  (`fc-cache`); the installer warns when it is missing.
- **macOS** → the same symbols fonts in `~/Library/Fonts/`.
- **Termux** → `Inconsolata Nerd Font` as `~/.termux/font.ttf` (Termux can load
  only one font). An existing `font.ttf` is kept as
  `font.ttf.bak.<timestamp>`.
- **iSH** → skipped: iSH fonts are chosen in the iOS app settings, not from
  fontconfig or a terminal font file.

A Nerd Font that is already available (detected through `fc-list` or the font
directories) is never installed again. Inside proot-distro the font is written
to Termux's own home (`/data/data/com.termux/files/home/.termux/font.ttf`),
because the container's font directories are invisible to the Android terminal;
run `termux-reload-settings` in Termux (or reopen Termux) to load it. The
prompt defaults to **yes**, is skipped when stdin is closed, and is
auto-accepted by `--yes` / `SHELL_SETUP_ASSUME_YES=1`. Restart the terminal (or
reopen Termux) afterwards so the new glyphs load.

### Option 3 flow (Git accounts & SSH)

Option 3 runs in two orders that match the generated files:

1. **Accounts and wrappers** — opens the account manager so you define
   `USERNAME:EMAIL:SHORTNAME` first. On a fresh setup it goes straight to the
   first "Add account" prompt; when accounts already exist the manager is
   optional (default: skip). Saving regenerates `~/.zsh/git-custom.zsh` with
   `<short>GClone`, `<short>goa`, `<short>goan`, `<short>_gConfig`, and
   `<short>_vConfig`.
2. **SSH keys and signing** — runs `ssh-setup` once. Keys are named after the
   accounts, added to `~/.ssh/config` / `allowed_signers`, and the wrappers are
   regenerated afterwards. A single configured account is selected
   automatically instead of asking you to pick "1" from a one-item menu.

`<short>_vConfig` looks for `<Username>_Signing.pub`, then `<Username>.pub`, so
it works with both separate signing keys and unified/auth-only keys. It fails
with a clear message instead of silently using an unrelated default key.

### Android proot-distro (Ubuntu or Debian)

Both `ubuntu` and `debian` proot-distro images are supported. On Termux, Option
4 automates the whole flow: it installs `proot-distro` if needed, lets you
choose Ubuntu or Debian, installs the image when it is missing, enters the
container, and runs Option 1 (Shell environment) inside it.

Convenience aliases: `pd` (`proot-distro`), `pdls` (list distros), `pdi`
(install), `pdl` (login), and `pdrm` (remove).

You can also do the steps manually: install the image once, log in, and run the
installer from inside the container:

```bash
proot-distro install ubuntu        # or: proot-distro install debian
proot-distro login ubuntu          # or: proot-distro login debian

# Inside the container — one-liner:
curl -fsSL https://raw.githubusercontent.com/Qiupi3/Shell-Setup/main/install.sh | bash

# Or from a clone:
git clone https://github.com/<your-user>/Shell-Setup.git
cd Shell-Setup
./install.sh              # interactive: pick modules
# or
./install.sh --all        # Shell + Neovim + Git/SSH
```

The installer detects the proot container, re-executes itself with the
container's native `/bin/bash`, clears inherited Termux/Android environment
variables, and puts the guest's binaries ahead of the bind-mounted Termux ones.
Termux's `curl` and `tar` remain available as a fallback for the self-bootstrap
download, but Git, SSH, and zsh use the guest tools. Option 1 installs the guest
`zsh` and Option 3 installs the guest `openssh-client`: Termux's `ssh` resolves
`~/.ssh` through Android's home and cannot see keys stored in the container's
`$HOME/.ssh`.

If your login shell resolves `bash` to Termux's Android binary, run the
one-liner with the container's shell explicitly:

```bash
curl -fsSL https://raw.githubusercontent.com/Qiupi3/Shell-Setup/main/install.sh | /bin/bash
```

After installation, run `exec zsh` **inside the same proot-distro session** to
load the aliases, Git functions, prompt, and tool paths immediately. `sudo` is
not required inside proot-distro because the login user is root; on a normal
Debian/Ubuntu desktop the installer uses `sudo` when needed.

#### `Permission denied (publickey)` inside proot-distro

1. Confirm the client is the guest one, not Termux's:

   ```bash
   command -v ssh          # must be /usr/bin/ssh, not /data/data/com.termux/...
   ssh -T git@github.com-<Username>
   ```

   If it points at Termux, install the guest client and try again:

   ```bash
   apt-get update && apt-get install -y openssh-client
   ```

2. Compare the local fingerprint with GitHub → **Settings → SSH and GPG keys**:

   ```bash
   ssh-keygen -lf ~/.ssh/<Username>.pub
   ```

3. The key must be added to the GitHub account that owns the repository as an
   **Authentication Key**. An SSH **Signing Key** alone cannot clone or push.
   Re-running the setup with a new key means the new public key must be added
   again; the fingerprint printed here is the one GitHub must show.

SSH error messages always print the real `HostName` (`git@github.com`), even
when the remote uses the `github.com-<Username>` alias. That text does not mean
the alias was ignored.

### iSH (Alpine on iOS)

Shell-Setup supports the **iSH** terminal app and its Alpine rootfs:

- **App Store iSH** is a 32-bit x86 guest (`i686`) using an i386 Alpine
  userland.
- **iSH-ARM64 forks** (for example `OpenMinis/ish-arm64`) use an `aarch64`
  Alpine userland. The installer detects both through `/proc/ish` / the
  `-ish` kernel release and records the guest architecture. The ARM64 fork is
  distributed outside the App Store (TestFlight, re-signed IPA, or a custom
  Xcode build) and installs alongside App Store iSH; see
  [`iSH/README.md`](iSH/README.md). Run `uname -m` inside it to confirm
  `aarch64`.

A fresh iSH install may have only BusyBox `ash` and `apk`. Download the
installer to a file and run it with `sh` (the trampoline installs `bash`
through `apk` before switching to it; using a file avoids losing piped input
when BusyBox `ash` re-execs into `bash`):

```sh
apk add curl
curl -fsSL https://raw.githubusercontent.com/Qiupi3/Shell-Setup/main/install.sh -o /tmp/shell-setup-install.sh
sh /tmp/shell-setup-install.sh
```

Or from a clone (install `git` first if needed: `apk add git`):

```sh
git clone https://github.com/<your-user>/Shell-Setup.git
cd Shell-Setup
./install.sh
```

The iSH environment uses:

- **`apk` package management**: `apk add` for installs, `apk del` for
  uninstalls, and `apk info -e` for install detection. The installer uses the
  repositories already configured in `/etc/apk/repositories`; it never
  rewrites that file and never runs `apk update` or `apk upgrade`
  automatically. `iSH/base.sh` provides `apkin`, `apkrm`, `apkse`, and `apkls`
  shortcuts without an automatic update/upgrade alias.
- **Shell setup**: installs `zsh`, `git`, `ca-certificates`, and optional
  Alpine QoL packages (`tree`, `which`, `mandoc`, `less`, `curl`, `wget`,
  `unzip`, `file`, `procps-ng`). It sets the default shell by patching
  `/etc/passwd` directly (iSH may not provide a usable `chsh`), then use
  `exec zsh`.
- **Neovim**: installs Alpine's `neovim` package and the shared config.
- **Git & SSH**: installs `openssh-client-default`; account, signing,
  `allowed_signers`, and SSH config flows are the shared ones.
- **Extensions**: Alpine package-based extensions are offered on iSH
  (Python, Ruby, Node.js, PHP 8.3, build tools, bat, eza, HTTPie, zoxide,
  ripgrep, fd, fzf, jq, tmux, direnv, Git LFS, SQLite, GitHub CLI, FFmpeg,
  ImageMagick; Go and Rust are offered on `aarch64` builds). PHP installs
  Alpine's `php83` and adds a `~/.local/bin/php` symlink to `php83`.
  **OpenCode** is offered as an experimental extension on `aarch64` iSH forks
  only; it uses the official ARM64 musl installer and is unsupported on App
  Store iSH (i686). Other upstream binary installers (uv, Bun, pnpm, Deno,
  leaf, glow, Antigravity, Flutter) are not offered on iSH.
- **Limitations**: Option 4 (proot-distro) is Termux-only. Nerd Font
  installation is skipped because iSH selects fonts in the app settings, not
  through fontconfig or `~/.termux`.

See [`iSH/README.md`](iSH/README.md) for the detailed iSH guide.

### Command-Line Flags

```bash
# Modules
./install.sh --shell            # Option 1 (offers Option 2 at the end)
./install.sh --nvim             # Option 2
./install.sh --git              # Option 3
./install.sh --proot ubuntu     # Option 4: install Ubuntu + set up Option 1 inside
./install.sh --proot debian     # Option 4: install Debian + set up Option 1 inside
./install.sh --ext              # Option 5 (interactive picker)
./install.sh --ext python,node,ripgrep   # Option 5 (non-interactive)
./install.sh --ext antigravity  # Antigravity CLI (agy)
./install.sh --ext opencode     # OpenCode (proot-distro; experimental on ARM64 iSH)
./install.sh --ext flutter      # Flutter SDK (Linux/macOS)
./install.sh --ext leaf,glow    # Markdown previewers
./install.sh --uninstall        # Option 6 (interactive uninstall picker)
./install.sh --all              # Options 1 + 2 + 3
./install.sh --everything       # Options 1 + 2 + 3 + 5
./install.sh --yes              # auto-accept "patch existing file" prompts
                                 # (same as SHELL_SETUP_ASSUME_YES=1; position
                                 #  in the command line does not matter)

# Legacy flags (still supported)
./install.sh --modules          # Copy shell configs only (no packages, no chsh)
./install.sh --essentials       # Union of module dependencies + QoL tools
./install.sh --zsh              # Install zsh and set it as default shell
./install.sh --ssh              # Alias for --git
./install.sh --gitconfig        # Only write ~/.gitconfig and allowed_signers
./install.sh --git-accounts     # Only run customizeGit.sh
./install.sh --git-aliases      # Only install/update unified git aliases
./install.sh --extensions       # Alias for --ext
./install.sh --node --php --antigravity
./install.sh --help             # Show help message
```

### Extension picker keys

Option 5 (`--ext` without a list) and Option 6 (`--uninstall`) open the same
style of multi-select UI as the cleanup scripts in `Mac/` and `Termux/`:

```text
↑/↓ or j/k   move the cursor
Space        toggle the highlighted tool
a            select all (or clear all when everything is selected)
i            invert the selection
Enter        install or remove the selected tools
q or Esc     skip
```

Already-installed tools are marked `[installed]` and can still be selected to
re-check them. Option 6 lists only installed extensions, since its selections
are removed. When stdin is not a terminal (pipes, `</dev/null`, CI), the
picker falls back to the numbered prompt: space-separated numbers, `a` for all,
`n` to skip.

### AI coding tools

The picker includes an **AI coding tools** group:

| Tool | Availability | Installer |
|---|---|---|
| **Antigravity CLI** (`agy`) | Termux, Linux (including proot-distro), macOS | Termux uses [wallentx/antigravity-cli-termux](https://github.com/wallentx/antigravity-cli-termux); Linux/macOS use the official `https://antigravity.google/cli/install.sh` |
| **OpenCode** (`opencode`) | **Linux proot-distro; experimental on ARM64 iSH** | Official v2 installer: `https://opencode.ai/v2/install` |

Antigravity on Termux installs the `glibc-repo`/`glibc` dependencies first. On
Linux and macOS the official installer places `agy` in `~/.local/bin` (make
sure that directory is on your `PATH`). Antigravity is not offered on iSH.
OpenCode is not offered on App Store iSH (i686); it is available experimentally
on the `aarch64` iSH fork only. The installer checks the environment and stops
with an error where OpenCode is unsupported.

In proot-distro, log in to the container first:

```bash
proot-distro login ubuntu      # or: proot-distro login debian
curl -fsSL https://raw.githubusercontent.com/Qiupi3/Shell-Setup/main/install.sh | bash -s -- --ext opencode
```

On the ARM64 iSH fork, OpenCode is experimental. The installer uses the
official ARM64 musl build (no Node install is needed) and passes
`--no-modify-path` because `~/.zsh/paths.zsh` already manages
`~/.opencode/bin`. It installs `curl`, `tar`, and Alpine's `libstdc++` runtime
via `apk` if they are missing. On-device it can run, but it is large and may
exhaust memory or leave iSH unstable/segfaulting after exit; save work and
restart the iSH app if needed. See [`iSH/README.md`](iSH/README.md) for
obtaining the fork and current limitations.

The OpenCode installer writes `~/.opencode/bin`; the path is added to
`~/.zsh/paths.zsh`, so it is available after `exec zsh` (or a new zsh session).

### Flutter

The picker includes a **Mobile** group with the **Flutter SDK** on Linux and
macOS. The installer clones the `stable` channel into `~/flutter`, runs the
first-launch bootstrap (which downloads the matching Dart SDK and engine
artifacts), disables analytics, and adds `~/flutter/bin` to `~/.zsh/paths.zsh`
so new shells find `flutter` and `dart`.

Native Termux and iSH are not supported because the SDK needs the Linux
toolchain; use a proot-distro container on Termux instead (the picker offers
Flutter there):

```bash
./install.sh --ext flutter
```

### Markdown previewers

The picker includes a **Markdown** group with two terminal viewers:

| Tool | Availability | Installer |
|---|---|---|
| **leaf** (`leaf README.md`) | Termux, Linux (including proot-distro), macOS | Official [RivoLink/leaf](https://github.com/RivoLink/leaf) installer → `~/.local/bin/leaf` |
| **glow** (`glow README.md`) | Termux, Linux (including proot-distro), macOS | Termux uses `pkg install glow`; Linux/macOS download the checksum-verified [Charm release archive](https://github.com/charmbracelet/glow/releases) → `~/.local/bin/glow` |

Both are in `~/.local/bin`, which is added to `~/.zsh/paths.zsh`, so `exec zsh`
(or a new shell) finds them immediately. They are not offered on iSH yet
because their upstream installers do not publish iSH-compatible builds:

```bash
./install.sh --ext leaf,glow
```

### Uninstalling extensions

Option 6 (`--uninstall`) opens the picker with only currently installed
extensions, marked `[installed]`. Select what to remove and confirm. OS packages
are removed with the platform package manager (`apt-get remove`,
`brew uninstall`, `pkg uninstall`, `apk del`); tools installed by their own
upstream scripts are removed from their `$HOME` directories:

| Tool | Removed |
|---|---|
| uv | `~/.local/bin/uv`, `~/.local/bin/uvx`, `~/.local/share/uv` |
| Bun | `~/.bun` |
| pnpm | `~/.local/share/pnpm` (corepack shim if corepack-managed) |
| Deno | `~/.deno`, `~/.local/bin/deno` |
| Flutter | `~/flutter` |
| OpenCode | `~/.opencode`, `~/.local/bin/opencode` |
| Antigravity CLI | `~/.local/bin/agy`, `~/.antigravity*` |
| leaf | `~/.local/bin/leaf` |
| glow | `~/.local/bin/glow` (Termux: package via `pkg uninstall glow`) |

User configuration and caches are intentionally not purged, and package
managers may leave orphaned dependencies behind.

---

## Repository Structure

```text
Shell-Setup/
├── .config/                    # Shared configurations (installed only by their module)
│   ├── git/                    # Account list template (no real accounts)
│   │   └── accountList
│   └── nvim/                   # Universal Neovim configuration (installed to ~/.config/nvim)
│       ├── init.lua
│       ├── lazy-lock.json
│       ├── tailwind-classes.txt
│       ├── README.md
│       └── lua/
│           ├── config/         # LSP and autocompletion configs
│           └── plugins/        # Plugin definitions managed by lazy.nvim
├── .gitconfig                  # Global Git config template (SSH allowed signers)
├── .gitignore
├── install.sh                  # Root universal installer
├── nvim-cheatsheet.md          # Neovim keymaps reference
├── README.md                   # Main documentation
├── .ssh/
│   ├── config                  # Sample SSH host config (multi-account mapping)
│   ├── setup.sh                # Key audit, generator & Git signing setup
│   └── README.md               # Detailed SSH and signing guide
├── zsh/                        # Universal Zsh configuration modules (installed to ~/.zsh/)
│   ├── aliases.zsh             # General shell aliases & ssh-setup shortcut
│   ├── git-aliases.zsh         # Unified Git & submodule aliases with safety indicators
│   ├── git-functions.zsh       # Generic gClone / reset_vConfig helpers (no accounts)
│   ├── paths.zsh               # Adds ~/.local/bin, OpenCode, Bun, Cargo, Deno, pnpm, Flutter to PATH
│   ├── customizeGit.sh         # Generates ~/.zsh/git-custom.zsh from your account list
│   └── prompt.zsh              # Dynamic Git-aware prompt
├── Mac/
│   ├── base.sh                 # macOS-specific aliases (Homebrew: bcu, bcc)
│   ├── clean-up.sh             # Unified macOS smart cleanup editor & storage analysis
│   ├── .zshrc                  # Modular macOS .zshrc
│   └── README.md               # macOS guide
├── iSH/
│   ├── base.sh                 # iSH/Alpine apk aliases and BusyBox ls compat
│   ├── .zshrc                  # Modular iSH .zshrc (history, Alpine completion, modules)
│   └── README.md               # iSH guide and limitations
├── Linux/
│   ├── base.sh                 # Ubuntu/Debian (and proot-distro) apt aliases
│   └── .zshrc                  # Modular Linux .zshrc (history, completion, modules)
└── Termux/
    ├── base.sh                 # Termux-specific aliases (pkgup, pkgin, storage shortcuts)
    ├── clean-up.sh             # Unified Termux smart cleanup editor & storage analysis
    ├── ssh-backup.sh           # Encrypted GPG backup/restore of ~/.ssh + ~/.config/git
    ├── .termux/                # Color scheme & termux.properties (installed to ~/.termux/)
    ├── .zshrc                  # Modular Termux .zshrc
    └── README.md               # Termux guide
```

---

## Unified Git Aliases & Submodule Management

All Git and submodule utilities are consolidated in `zsh/git-aliases.zsh`. Each alias has a concise description, and complex/destructive commands include interactive help/usage when called with `-h` or `--help`.

Useful inspection shortcuts: `gbv` (`git branch -v`), `gbvv` (`git branch -vv`), `gos` (`git remote show <remote>`), and `goso` (`git remote show origin`).

### Git Submodule Shortcuts

| Alias | Command | Description |
|---|---|---|
| `gsm` | `git submodule` | Base submodule command |
| `gsmi` | `git submodule init` | Initialize submodules in `.git/config` |
| `gsmu` | `git submodule update` | Update registered submodules |
| `gsmui` | `git submodule update --init` | Initialize and update in one step |
| `gsmuir` | `git submodule update --init --recursive` | Recursively initialize and update all nested submodules |
| `gsmur` | `git submodule update --remote` | Update submodules to latest remote HEAD |
| `gsmurm` | `git submodule update --remote --merge` | Update submodules to remote HEAD and merge |
| `gsma <repo>` | `git submodule add <repo>` | Add a new repository as a submodule |
| `gsmd <path>` | `git submodule deinit <path>` | Unregister a submodule |
| `gsmdf <path>` | `git submodule deinit -f <path>` | `[DESTRUCTIVE]` Force unregister and discard submodule changes |
| `gsmrm <path>` | `gsmrm <path>` | `[DESTRUCTIVE]` Completely deinitialize, remove submodule, and clean `.git/modules` |
| `gsms` | `git submodule status` | Show commit SHA and status of submodules |
| `gsmsr` | `git submodule status --recursive` | Show status of submodules recursively |
| `gsmfe '<cmd>'` | `git submodule foreach '<cmd>'` | Execute command in each submodule |
| `gsmfer '<cmd>'` | `git submodule foreach --recursive` | Recursively execute command in each submodule |
| `gsmsync` | `git submodule sync` | Synchronize submodules' remote URL configuration |
| `gsmsyncr` | `git submodule sync --recursive` | Recursively sync submodule URLs |
| `gsmpl` | `gsmpl` | Pull latest commits for all submodules on main/master |
| `gsmch <branch>` | `gsmch <branch>` | Checkout specified branch across all submodules |
| `gsmdiff` | `git diff --submodule` | View diff of submodule changes |

### Committing & Identity Reset

- `gcase`: Commits staged changes under a temporary author/committer identity, and **automatically resets** the environment afterwards (`gcclear`):
  ```bash
  gcase "Jane Doe" "jane@example.com" "feat: add user authentication"
  ```
  If called without arguments or with `--help`, `gcase` outputs usage examples.

### Safety Indicators

Commands that can overwrite history or permanently discard uncommitted changes are explicitly tagged:
- `glfh` (`git fetch origin && git reset --hard origin/main`): `[DESTRUCTIVE]` Discards local changes to match remote.
- `gpf` (`git push --force`): `[DESTRUCTIVE]` Force pushes and rewrites remote history.
- `grl` (`git restore .`): `[DESTRUCTIVE]` Discards unstaged modifications in current directory.
- `grth` (`git reset --hard`): `[DESTRUCTIVE]` Deletes uncommitted changes and resets branch HEAD.
- `gbdf` (`git branch -D`): `[DESTRUCTIVE]` Force deletes a local branch.
- `gbdr <remote> <branch>`: `[DESTRUCTIVE]` Deletes a remote branch.
- `gasd` (`git stash drop`): `[DESTRUCTIVE]` Permanently deletes a stash entry.

---

## Git Multi-Account Customizer

Manage multiple Git accounts and custom clone/config functions using `zsh/customizeGit.sh` (installed to `~/.zsh/customizeGit.sh`). Run it anytime with:

```bash
git-accounts
# or
custom-git
```

### Features
1. **Interactive TUI**: View all configured accounts, add new accounts, edit existing accounts, or delete accounts.
2. **Auto-Generates Custom Functions**: Dynamically writes `~/.zsh/git-custom.zsh` for each account:
   - `<short>GClone`: Multi-account SSH-based clone wrapper (e.g. `workGClone`)
   - `<short>goan`: Adds `origin` with the account's SSH host alias (e.g. `workgoan Owner/Repo`)
   - `<short>goa`: Adds a named remote with the account's SSH host alias (e.g. `workgoa upstream Owner/Repo`)
   - `<short>_gConfig`: Configures repo-local user name and email
   - `<short>_vConfig`: Configures repo-local SSH commit signing key
3. **Structured Account List**: Records accounts in `~/.config/git/accountList` (format: `USERNAME:EMAIL:SHORTNAME`). The repo template contains no real accounts.
4. **Repository stays clean**: every write goes to `$HOME`. `customizeGit.sh` never modifies the cloned repository, so account data cannot leak to another user or the next `git pull`.
5. **Generic helpers**: `gClone`, `gAddRemote`, and `reset_vConfig` live in `~/.zsh/git-functions.zsh` and contain no account data.
6. **Seamless SSH transition**: when run from Option 3, the installer handles SSH setup right after the account list, so keys are always attached to a known account. Standalone `git-accounts` still offers SSH setup on exit (set `SHELL_SETUP_NO_SSH_PROMPT=1` to suppress it).
7. **Path setup**: `~/.zsh/paths.zsh` adds per-user tool directories (`~/.local/bin`, OpenCode, Bun, Cargo, Deno, pnpm, Flutter, Antigravity) so new zsh sessions find them.

---

## SSH Key & Git Commit Signing Setup

An interactive setup utility is provided at `.ssh/setup.sh` and installed to `~/.ssh/setup.sh`. You can invoke it anytime with the alias:

```bash
ssh-setup
```

### What It Does

1. **Creates `~/.ssh`** if it does not already exist, applying secure permissions (`700`).
2. **Audits existing keys first**: every private key in `~/.ssh` is listed with its fingerprint and whether it is mapped to a host (`~/.ssh/config`), an account (`accountList`), or commit signing (`allowed_signers`). Unmapped keys can be mapped to an existing/new account or added as a signing key **without regenerating them**. Auth-only keys are not treated as broken just because they are absent from `allowed_signers`.
3. **Detects Git Accounts**: Reads `~/.config/git/accountList` and shows the current status of Auth keys, Signing keys, and SSH host aliases. A single account is selected automatically; multiple accounts can be set up individually, all at once, selectively, or by manual input.
4. **4 Key Type Choices**:
   - **Authentication key only [Default]**: Saves key as `~/.ssh/<Username>` (as-is), configures `~/.ssh/config` host alias for custom accounts (`Host github.com-<Username>`), and does NOT add to `allowed_signers` or touch `~/.gitconfig`.
   - **Commit signing key only**: Saves key as `~/.ssh/<Username>_Signing`, adds to `~/.config/git/allowed_signers`, and does NOT add to `~/.ssh/config` or set global `user.signingkey`.
   - **Both as one (unified)**: ONE key used for both authentication (`~/.ssh/config`) and commit signing (`allowed_signers`).
   - **Generate both keys (separate)**: Generates two distinct keys (`<Username>` for Auth and `<Username>_Signing` for commit signing).
5. **Automated Keypair Generation**: Generates modern `ed25519` key pairs with prompted email and username (or pre-filled from account list).
6. **Git Commit Signing Configuration**: When generating a signing key, ensures `~/.config/git/allowed_signers` is updated and global `gpg.format = ssh`, `commit.gpgsign = true`, and `gpg.ssh.allowedSignersFile` are configured. Existing signing keys are reconciled automatically at install time and via `bash ~/.ssh/setup.sh --sync-signers`; the audit also offers to add `*_Signing` keys that are missing from `allowed_signers`.
7. **Multi-Account SSH Host Alias**: Automatically creates host entries in `~/.ssh/config` for custom accounts (e.g., `Host github.com-Work`).
8. **GitHub Ready**: Prints formatted public key blocks with instructions for adding them to GitHub.

---

## Storage Inspection & Cleanup

Both macOS and Termux include storage usage inspection aliases and cleanup functions:

### Storage Inspection Aliases

| Alias | Description | Platform |
|---|---|---|
| `hdu` | Home directory usage (`~`) | All |
| `pdu` | Termux prefix/system usage (`$PREFIX`) | Termux |
| `sdu` | Root usage (`/`) on Mac / SDCard usage (`/sdcard`) on Termux | Mac / Termux |
| `cdu` | User cache directory usage (`~/.cache`) | Termux |
| `apdu` | Package manager deb archive cache usage | Termux |
| `tdu` | Temporary folder usage (`$PREFIX/tmp`) | Termux |
| `ldu`, `lcdu` | macOS `~/Library` and `~/Library/Caches` usage | Mac |
| `gdu`, `ndu`, `pldu` | Gradle (`~/.gradle`), NPM (`~/.npm`), and Pip (`~/.cache/pip`) cache usage | All |

### Smart Cleanup & System Analyzers

Both macOS and Termux include a unified cleanup utility and system analyzer (`clean-up.sh`) featuring:
1. **Interactive Cache & Temp TUI**: Checklist editor for browser, IDE, and app caches with arrow key navigation, Space to toggle, category badges, and human-readable sizes.
2. **Package & Project Usage Analyzer**:
   - Scans installed packages (Homebrew on macOS, APT/dpkg on Termux), installed sizes, and dependencies/reverse dependencies.
   - Scans projects in a user-chosen directory (prompts for scan folder, defaulting to root `/`).
   - Correlates packages to active project folders (e.g. PHP, Node.js, Python, Rust, Go, Java/Kotlin, C/C++, Ruby).
   - Identifies whether packages are currently in use or potentially unused.
   - Displays project folder size and supports **Full Cleanup** (deleting the project folder AND uninstalling the package bundle together).
   - **Git Status & Unsaved Changes Detection**: Inspects every detected project for uncommitted modifications, untracked files, and unpushed commits to remote. Warns prominently before any deletion to prevent accidental loss of work!
3. **Strict Safety & Path Confirmation**:
   - Shows the exact filesystem paths to be cleared before every deletion.
   - Asks for explicit confirmation for every item (`[Y/n/a(all)/q(quit)]`).

- **Command-Line Options**:
  - `./clean-up.sh` : Launch interactive main menu.
  - `./clean-up.sh --cache` : Launch cache & temp TUI editor directly.
  - `./clean-up.sh --packages` (or `--pkg`) : Launch package & project analyzer directly.
  - `./clean-up.sh --scan` : Scan and report all cleanable sizes without deleting.
  - `./clean-up.sh --dry-run` : Simulate cleanup and preview files/packages to be removed.
  - `./clean-up.sh --all` : Clean all detected cache targets (with per-item confirmation).
