# iSH Shell Setup Guide (Alpine on iOS)

This folder contains the iSH-specific Zsh configuration and Alpine `apk` base
aliases used by the universal installer.

## Supported iSH variants

- **App Store iSH** — emulates 32-bit x86 (`uname -m` reports `i686`) and uses
  an i386 Alpine userland. Native 64-bit binaries cannot run here.
- **iSH-ARM64 fork** (for example [`OpenMinis/ish-arm64`](https://github.com/OpenMinis/ish-arm64))
  — runs an `aarch64` Alpine userland. It uses the same installer detection
  and `apk` flow. The standalone fork app is distributed outside the App Store
  via [TestFlight](https://testflight.apple.com/join/ZtGfhNkH), a release IPA
  that must be re-signed for your device, or a custom Xcode build (scheme
  `iSH-ARM64`). It installs alongside App Store iSH as a separate app.

The installer distinguishes iSH from generic Linux by `/proc/ish` and/or an
`-ish` kernel release (`4.20.69-ish` on upstream iSH). Run `uname -m` inside
iSH to confirm which architecture you are in: `i686` is App Store iSH,
`aarch64` is the ARM64 fork.

## Quick start

A fresh iSH install may only have BusyBox `ash` and `apk`. Download the
installer to a file and run it with `sh` instead of piping into a 64-bit
`bash` that is not there yet:

```sh
apk add curl
curl -fsSL https://raw.githubusercontent.com/Qiupi3/Shell-Setup/main/install.sh -o /tmp/shell-setup-install.sh
sh /tmp/shell-setup-install.sh
```

The `sh` trampoline detects iSH, installs `bash` with `apk add bash`, and
re-executes the script with bash. Using a saved file (rather than
`curl ... | sh`) ensures BusyBox `ash` does not lose buffered script input when
it re-execs.

Or from a clone (install `git` first if needed: `apk add git`):

```sh
git clone https://github.com/<your-user>/Shell-Setup.git
cd Shell-Setup
./install.sh
```

If `bash` is missing, the installer bootstraps it with `apk add bash` before
continuing. It uses the repositories already configured in
`/etc/apk/repositories`; it does **not** rewrite that file and does **not** run
`apk upgrade` automatically.

## What the installer sets up

- **Option 1 — Shell**: installs `zsh`, `git`, and `ca-certificates`, writes the
  iSH `~/.zshrc`, copies the shared `zsh/` modules, and sets the default shell
  by patching `/etc/passwd` directly (iSH may not provide a usable `chsh`). Run
  `exec zsh` afterwards or open a new iSH session.
- **Option 2 — Neovim**: installs Alpine's `neovim`, then applies the shared
  `~/.config/nvim` configuration and editor settings.
- **Option 3 — Git & SSH**: installs `openssh-client-default`, then uses the
  same account, key, signing, `allowed_signers`, and SSH host setup as other
  environments.
- **Option 4 — Proot-distro**: unavailable on iSH (Termux only).
- **Option 5 — Extensions**: offers Alpine `apk` package-based tools.
  Package names are mapped for Alpine (`ripgrep`, `fd`, `github-cli`,
  `php83`, `py3-pip`, `build-base`, …). Because Alpine's `php83` package only
  provides `/usr/bin/php83`, the installer creates a `~/.local/bin/php`
  symlink to it. On `aarch64` builds, **OpenCode** is also offered as an
  experimental extension; it is installed with the official ARM64 musl
  installer rather than `apk`. Other upstream binary installers (uv, Bun,
  pnpm, Deno, leaf, glow, Antigravity) are intentionally not offered on iSH.
- **Option 6 — Uninstall**: removes selected extension packages with
  `apk del` and leaves configuration/caches in place.

`apkin`, `apkrm`, `apkse`, and `apkls` are installed as shortcuts through
`~/.zsh/base.zsh` (from `iSH/base.sh`). There is intentionally no
`apk update`/`apk upgrade` shortcut, since iSH manages its repositories.

## Limitations and notes

- **Nerd Fonts**: iSH renders with a font chosen in the iSH app settings, not
  through fontconfig or `~/.termux`. The installer skips Nerd Font setup; pick
  a Nerd Font in the iSH app if you want eza icons.
- **OpenCode (experimental, ARM64 fork only)**: available on `aarch64` iSH
  through the extension picker or `./install.sh --ext opencode`. It uses the
  official OpenCode v2 `linux-arm64-musl` installer and writes the binary to
  `~/.opencode/bin/opencode`; no Node install is needed. The installer passes
  `--no-modify-path` because `~/.zsh/paths.zsh` already adds
  `~/.opencode/bin`, and it installs `curl`, `tar`, and Alpine's `libstdc++`
  runtime via `apk` if they are missing. The binary dynamically links against
  `libstdc++.so.6`; if you see errors like
  `Error loading shared library libstdc++.so.6`, install the runtime with
  `apk add libstdc++` (or rerun `./install.sh --ext opencode`). It is **not
  available on App Store iSH (i686)**, which cannot run the official binary.
  On-device testing on ARM64 iSH shows that it can run, but the binary is
  large (about 265 MB unpacked) and may be slow, exhaust available memory, or
  leave iSH unstable and segfault after exiting. Save your work before running
  OpenCode and restart the iSH app if the shell becomes unstable. If
  `opencode --version` does not work, treat the extension as non-working and
  remove it with Option 6.
- **Go/Rust**: omitted from the App Store `i686` extension catalog because
  x86_32 emulation is known to be unreliable for those toolchains; they are
  offered on `aarch64` builds.
- **Slow software emulation**: language runtimes and compilers can be slow on
  App Store iSH. Package availability also depends on the Alpine repositories
  bundled with your iSH version.
- **iSH-managed `/etc/apk/repositories`**: if iSH offers to update that file,
  the installer leaves that behaviour to the app/system; it only calls
  `apk add`/`apk del`.

## Loading the configuration

```sh
exec zsh
```

Do not run `source ~/.zshrc` from bash/ash; `~/.zshrc` is zsh-only.
