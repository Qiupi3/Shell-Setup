#!/bin/sh
# Universal trampoline: ensure execution under bash on Termux, macOS, iSH, and Linux.
#
# IMPORTANT: proot-distro inherits Termux's environment ($PREFIX, $PATH, etc.)
# into the Linux container. We must detect this case and strip those vars,
# otherwise the script picks up Termux's Android binaries (wrong dynamic
# linker, wrong libraries) and fails inside the Linux container.
#
# Cleanup runs before the bash check on purpose: a fresh `proot-distro login`
# already starts a bash shell, so testing BASH_VERSION alone would skip the
# cleanup in exactly the case that needs it.
SHELL_SETUP_IN_PROOT=0
if [ -n "${PD_CONTAINER:-}" ] || [ "${container:-}" = "proot-distro" ]; then
    SHELL_SETUP_IN_PROOT=1
    # Proot bind-mounts the Termux prefix and leaks Android/Termux variables
    # (PREFIX, BOOTCLASSPATH, PATH, ...) into the guest. Remove them and use
    # the container's native Linux search path instead. TMPDIR and the TLS
    # variables can also point at Termux paths that do not exist in guest
    # tooling, so clear those as well.
    unset PREFIX TERMUX_VERSION TERMUX__HOME TERMUX__PREFIX
    unset TERMUX_APP__PACKAGE_NAME TERMUX_APP__PID TERMUX_APP__UID
    unset ANDROID_ROOT ANDROID_DATA ANDROID_ART_ROOT ANDROID_I18N_ROOT
    unset ANDROID_TZDATA_ROOT EXTERNAL_STORAGE
    unset BOOTCLASSPATH DEX2OATBOOTCLASSPATH LD_PRELOAD LD_LIBRARY_PATH
    unset TMPDIR SSL_CERT_FILE SSL_CERT_DIR CURL_CA_BUNDLE GIT_SSL_CAINFO
    export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
fi

# Re-run this script under the right bash. When the script arrives on stdin
# (`curl ... | sh`), $0 is a bare shell name and cannot be passed to bash as a
# filename; `-s` makes bash read the same stdin instead.
shell_setup_reexec_bash() {
    _bash_bin="$1"
    shift

    _script=""
    case "$0" in
        */*)  _script="$0" ;;
        bash|sh|dash|ash|zsh) _script="" ;;
        *)    _script="$(command -v "$0" 2>/dev/null || true)" ;;
    esac

    if [ -n "$_script" ] && [ -f "$_script" ]; then
        exec "$_bash_bin" "$_script" "$@"
    fi
    exec "$_bash_bin" -s -- "$@"
}

shell_setup_is_ish() {
    [ -e /proc/ish ] && return 0
    case "$(uname -r 2>/dev/null || true)" in
        *ish*) return 0 ;;
    esac
    return 1
}

# A proot-distro session can inherit Termux's Android bash. It sometimes starts,
# but its dynamic linker and libraries are the wrong ones for guest tooling, so
# switch to the container's native bash before doing any work.
if [ "$SHELL_SETUP_IN_PROOT" -eq 1 ] \
    && [ -n "${BASH_VERSION:-}" ] \
    && [ -x /bin/bash ] \
    && [ "${BASH:-}" != "/bin/bash" ] \
    && [ "${BASH:-}" != "/usr/bin/bash" ]; then
    shell_setup_reexec_bash /bin/bash "$@"
fi

if [ -z "${BASH_VERSION:-}" ] || [ -n "${POSIXLY_CORRECT:-}" ]; then
    # Do not let the re-exec inherit POSIX mode, otherwise bash would come
    # back with POSIXLY_CORRECT set and this block would loop forever.
    unset POSIXLY_CORRECT

    if [ -n "${PREFIX:-}" ] && [ -x "$PREFIX/bin/bash" ]; then
        shell_setup_reexec_bash "$PREFIX/bin/bash" "$@"
    elif [ -x /bin/bash ]; then
        shell_setup_reexec_bash /bin/bash "$@"
    elif command -v bash >/dev/null 2>&1; then
        shell_setup_reexec_bash "$(command -v bash)" "$@"
    elif shell_setup_is_ish; then
        # Fresh iSH (Alpine) images may only ship BusyBox ash. Install bash
        # through the existing apk repositories, then re-enter this script.
        if command -v apk >/dev/null 2>&1; then
            echo "  » iSH detected but bash is missing; installing bash with apk..." >&2
            if ! apk add bash; then
                echo "Error: failed to install bash with apk. Check your iSH network/repositories and retry." >&2
                exit 1
            fi
        fi
        if [ -x /bin/bash ]; then
            shell_setup_reexec_bash /bin/bash "$@"
        elif command -v bash >/dev/null 2>&1; then
            shell_setup_reexec_bash "$(command -v bash)" "$@"
        else
            echo "Error: bash is required to run this script (iSH could not install it with apk)." >&2
            exit 1
        fi
    else
        echo "Error: bash is required to run this script." >&2
        exit 1
    fi
fi

# Shell-Setup Universal Installer
#
# Auto-detects the environment (Termux, macOS, Debian/Ubuntu Linux, iSH/Alpine,
# including proot-distro containers) and installs one or more selectable modules:
#
#   Option 1  Shell environment  — Zsh as default shell, modular aliases,
#                                  git aliases, zsh-syntax-highlighting, ~/.zshrc
#   Option 2  Neovim editor      — ~/.config/nvim, EDITOR/VISUAL, core.editor
#   Option 3  Git accounts & SSH — key audit, key creation, commit signing,
#                                  account-specific clone wrappers
#   Option 4  Proot-distro       — install a choosable distro and set up
#                                  Option 1 inside it (Termux only)
#   Option 5  Extensions         — pick languages and CLI tooling individually
#   Option 6  Uninstall          — remove installed extensions
#
# User data is always written under $HOME (inside proot-distro, fonts also go to
# Termux's home because that is the side the terminal reads). The repository is
# never modified.
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/Qiupi3/Shell-Setup/main/install.sh | bash
#   ./install.sh                    # Interactive menu
#   ./install.sh --shell            # Option 1 (offers Option 2 at the end)
#   ./install.sh --nvim             # Option 2
#   ./install.sh --git              # Option 3
#   ./install.sh --proot [DISTRO]   # Option 4 (ubuntu or debian)
#   ./install.sh --ext              # Option 5 (interactive picker)
#   ./install.sh --ext python,node  # Option 5 (non-interactive)
#   ./install.sh --ext leaf,glow    # Markdown previewers
#   ./install.sh --uninstall        # Option 6 (interactive picker)
#   ./install.sh --all              # Options 1 + 2 + 3
#   ./install.sh --everything       # Options 1 + 2 + 3 + 5
#   ./install.sh --yes              # auto-accept "patch existing file" prompts
#
# Existing files under $HOME are never overwritten silently: when a destination
# differs from this checkout, the installer shows a diff preview, then asks
# before patching, keeping a <file>.bak.<timestamp> backup. --yes auto-accepts.
#
# Legacy flags (still supported):
#   --modules        Copy shell configs only (no package install, no chsh)
#   --essentials     Install the union of module dependencies + QoL tools
#   --zsh            Install zsh and set it as the default shell
#   --ssh            Alias for --git
#   --gitconfig      Only write ~/.gitconfig and allowed_signers
#   --git-accounts   Only run customizeGit.sh
#   --git-aliases    Only install/update unified git aliases
#   --extensions     Alias for --ext
#   --node --php --antigravity
#   --help, -h       Show usage help
# =============================================================================
set -euo pipefail

# ---------------------------------------------------------------------------
# Globals & Paths
# ---------------------------------------------------------------------------
REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
ZSH_DIR="$HOME/.zsh"
ZSHRC="$HOME/.zshrc"

ENV_NAME=""          # termux | mac | linux | ish
ENV_DIR=""           # $REPO_DIR/Termux | $REPO_DIR/Mac | $REPO_DIR/Linux | $REPO_DIR/iSH
PKG_MANAGER=""       # pkg | brew | apt | apk
LINUX_ID=""          # debian | ubuntu | ... (from /etc/os-release)
LINUX_VERSION=""     # 13 | 24.04 | ...
ISH_ARCH=""          # i686 (App Store iSH) | aarch64 (iSH-ARM64 fork) | ...
APT_UPDATED=0        # run apt-get update at most once per installer run
IS_PROOT_DISTRO=0    # 1 when running inside a proot-distro container
ASSUME_YES=0         # 1 = auto-accept the "patch existing file" prompts (--yes)

# Non-interactive installs can preset this instead of passing --yes.
if [[ "${SHELL_SETUP_ASSUME_YES:-0}" == "1" ]]; then
    ASSUME_YES=1
fi

MANAGED_BEGIN="# >>> Shell-Setup managed >>>"
MANAGED_END="# <<< Shell-Setup managed <<<"
EDITOR_BEGIN="# >>> Shell-Setup editor >>>"
EDITOR_END="# <<< Shell-Setup editor <<<"

# When 1, Option 1 offers to run Option 2 right after finishing. Disabled for
# --all/--everything so Neovim runs exactly once.
SHELL_OFFER_NVIM=1

# Set when the action happened inside a proot-distro container, so the final
# "exec zsh" hint is not shown for the Termux host shell.
SKIP_FINAL_HINTS=0

# ---------------------------------------------------------------------------
# Self-bootstrap (curl | bash)
# ---------------------------------------------------------------------------
# Running `curl .../install.sh | bash` leaves us without the rest of the
# repository. Download the current main tarball to a temporary directory,
# re-run the real installer from it, then remove the temporary copy.
# The `zsh/` directory is the marker: it is required by every module.
if [[ ! -d "$REPO_DIR/zsh" || ! -f "$REPO_DIR/install.sh" ]]; then
    set -o pipefail
    BOOTSTRAP_RC=0
    BOOTSTRAP_DIR=""

    # A proot-distro guest often has no curl of its own, while Termux's curl
    # is reachable through the bind mount. Use it as a fallback instead of
    # failing with "curl is required" after the trampoline sanitised PATH.
    BOOTSTRAP_CURL=""
    if command -v curl >/dev/null 2>&1; then
        BOOTSTRAP_CURL="$(command -v curl)"
    elif [[ -x /data/data/com.termux/files/usr/bin/curl ]]; then
        BOOTSTRAP_CURL="/data/data/com.termux/files/usr/bin/curl"
    fi

    BOOTSTRAP_TAR=""
    if command -v tar >/dev/null 2>&1; then
        BOOTSTRAP_TAR="$(command -v tar)"
    elif [[ -x /data/data/com.termux/files/usr/bin/tar ]]; then
        BOOTSTRAP_TAR="/data/data/com.termux/files/usr/bin/tar"
    fi

    if [[ -z "$BOOTSTRAP_CURL" ]]; then
        echo "  ✗ curl is required to bootstrap Shell-Setup." >&2
        echo "  Install it first (e.g. apt-get install -y curl, or apk add curl on iSH) or clone the repository." >&2
        exit 1
    fi
    if [[ -z "$BOOTSTRAP_TAR" ]]; then
        echo "  ✗ tar is required to bootstrap Shell-Setup." >&2
        exit 1
    fi

    BOOTSTRAP_DIR="$(mktemp -d 2>/dev/null || mktemp -d -t shell-setup)"
    trap 'rm -rf "$BOOTSTRAP_DIR"' EXIT

    echo "  » Downloading Shell-Setup..."
    BOOTSTRAP_ARCHIVE="$BOOTSTRAP_DIR/shell-setup.tar.gz"
    if ! "$BOOTSTRAP_CURL" -fsSL --retry 2 \
        -o "$BOOTSTRAP_ARCHIVE" \
        https://github.com/Qiupi3/Shell-Setup/archive/refs/heads/main.tar.gz; then
        echo "  ✗ Failed to download Shell-Setup." >&2
        exit 1
    fi
    if ! "$BOOTSTRAP_TAR" -xzf "$BOOTSTRAP_ARCHIVE" -C "$BOOTSTRAP_DIR"; then
        echo "  ✗ Failed to extract Shell-Setup." >&2
        exit 1
    fi
    rm -f "$BOOTSTRAP_ARCHIVE"

    BOOTSTRAP_REPO="$BOOTSTRAP_DIR/Shell-Setup-main"
    if [[ ! -f "$BOOTSTRAP_REPO/install.sh" ]]; then
        echo "  ✗ Downloaded archive is missing install.sh." >&2
        exit 1
    fi

    # A piped script has no usable stdin. Prefer the controlling terminal so
    # the interactive menu and the extension picker still work. Without a
    # terminal, use /dev/null so a prompt cannot consume the remaining bytes
    # of this very script from the pipe.
    if [[ -t 0 ]]; then
        bash "$BOOTSTRAP_REPO/install.sh" "$@" || BOOTSTRAP_RC=$?
    elif (exec </dev/tty) 2>/dev/null; then
        bash "$BOOTSTRAP_REPO/install.sh" "$@" </dev/tty || BOOTSTRAP_RC=$?
    else
        bash "$BOOTSTRAP_REPO/install.sh" "$@" </dev/null || BOOTSTRAP_RC=$?
    fi

    # The parent `curl` may still be writing the rest of this script into our
    # stdin. Read it to EOF before exiting; otherwise curl reports
    # "(23) Failure writing output to destination" on an otherwise successful
    # installation.
    if [[ ! -t 0 ]]; then
        cat >/dev/null 2>&1 || true
    fi

    exit "$BOOTSTRAP_RC"
fi

# ---------------------------------------------------------------------------
# Formatting Helpers
# ---------------------------------------------------------------------------
bold()   { printf '\033[1m%s\033[0m' "$*"; }
green()  { printf '\033[32m%s\033[0m' "$*"; }
yellow() { printf '\033[33m%s\033[0m' "$*"; }
red()    { printf '\033[31m%s\033[0m' "$*"; }
cyan()   { printf '\033[36m%s\033[0m' "$*"; }
dim()    { printf '\033[2m%s\033[0m' "$*"; }
info()   { echo "  $(green "»") $*"; }
warn()   { echo "  $(yellow "⚠") $*"; }
err()    { echo "  $(red "✗") $*" >&2; }
header() { echo; echo "$(bold "=== $* ===")"; echo; }

# Read one line while treating q or Esc as an explicit cancel.
# Returns 0 on submit, 1 on EOF, 2 on q/Esc.
read_line_or_cancel() {
    local prompt="$1" __var="$2" input="" key=""

    # Piped/non-interactive runs cannot report a bare Escape key; keep the
    # normal line-based behaviour and still honour a lone "q".
    if [[ ! -t 0 ]]; then
        if ! IFS= read -r -p "$prompt" input; then
            return 1
        fi
        printf -v "$__var" '%s' "$input"
        [[ "$input" == [qQ] ]] && return 2
        return 0
    fi

    printf '%s' "$prompt"
    while :; do
        if ! IFS= read -rsn1 key; then
            printf '\n'
            return 1
        fi
        case "$key" in
            $'\033')
                printf '\n'
                return 2
                ;;
            $'\n'|$'\r'|'')
                printf '\n'
                break
                ;;
            $'\177'|$'\b')
                if [[ -n "$input" ]]; then
                    input="${input%?}"
                    printf '\b \b'
                fi
                ;;
            *)
                input+="$key"
                printf '%s' "$key"
                ;;
        esac
    done

    printf -v "$__var" '%s' "$input"
    [[ "$input" == [qQ] ]] && return 2
    return 0
}

# ---------------------------------------------------------------------------
# Environment Detection
# ---------------------------------------------------------------------------
# Read a field from /etc/os-release without sourcing it.
linux_field() {
    local key="$1" file="${2:-/etc/os-release}"
    [[ -r "$file" ]] || return 0
    sed -n "s/^${key}=//p" "$file" | head -n1 | sed -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//"
}

detect_linux_distro() {
    LINUX_ID="$(linux_field ID)"
    LINUX_VERSION="$(linux_field VERSION_ID)"

    if [[ -z "$LINUX_ID" && -r /etc/debian_version ]]; then
        LINUX_ID="debian"
        LINUX_VERSION="$(cat /etc/debian_version 2>/dev/null || true)"
    fi

    LINUX_ID="${LINUX_ID:-linux}"
}

detect_env() {
    # Check for proot-distro Linux container FIRST — proot bind-mounts
    # /data/data/com.termux into the guest, so the Termux directory check
    # below would incorrectly match inside a proot container otherwise.
    if [[ -n "${PD_CONTAINER:-}" ]] || [[ "${container:-}" == "proot-distro" ]]; then
        IS_PROOT_DISTRO=1
        ENV_NAME="linux"
        ENV_DIR="$REPO_DIR/Linux"
        detect_linux_distro
        if cmd_exists apt-get && cmd_exists dpkg; then
            PKG_MANAGER="apt"
        else
            err "Unsupported proot-distro image: ${LINUX_ID} ${LINUX_VERSION} (apt/dpkg not found)"
            err "Supported images: ubuntu, debian"
            exit 1
        fi
    elif [[ -d /data/data/com.termux ]] || [[ -n "${TERMUX_VERSION:-}" ]]; then
        ENV_NAME="termux"
        ENV_DIR="$REPO_DIR/Termux"
        PKG_MANAGER="pkg"
    elif [[ "$(uname -s)" == "Darwin" ]]; then
        ENV_NAME="mac"
        ENV_DIR="$REPO_DIR/Mac"
        PKG_MANAGER="brew"
    elif [[ -e /proc/ish || "$(uname -r 2>/dev/null || true)" == *ish* ]]; then
        ENV_NAME="ish"
        ENV_DIR="$REPO_DIR/iSH"
        PKG_MANAGER="apk"
        ISH_ARCH="$(uname -m 2>/dev/null || echo unknown)"
    elif [[ "$(uname -s)" == "Linux" ]]; then
        ENV_NAME="linux"
        ENV_DIR="$REPO_DIR/Linux"
        detect_linux_distro
        # Prefer system apt-get over Termux-wrapped ones
        if [[ -x /usr/bin/apt-get && -x /usr/bin/dpkg ]]; then
            PKG_MANAGER="apt"
            export PATH="/usr/bin:/usr/sbin:/bin:/sbin:$PATH"
        elif cmd_exists apt-get && cmd_exists dpkg; then
            local _apt="$(command -v apt-get)"
            if [[ "$_apt" == *termux/* ]]; then
                if [[ -x /usr/bin/apt-get ]]; then
                    PKG_MANAGER="apt"
                    export PATH="/usr/bin:/usr/sbin:/bin:/sbin:$PATH"
                else
                    err "Unsupported Linux distribution: ${LINUX_ID} ${LINUX_VERSION}"
                    exit 1
                fi
            else
                PKG_MANAGER="apt"
            fi
        else
            err "Unsupported Linux distribution: ${LINUX_ID} ${LINUX_VERSION}"
            err "This installer supports Debian/Ubuntu-based systems (apt/dpkg)."
            exit 1
        fi
    else
        err "Unsupported operating system: $(uname -s)"
        exit 1
    fi

    if [[ "$ENV_NAME" == "linux" ]]; then
        info "Detected environment: $(bold "$ENV_NAME") — $(bold "$LINUX_ID ${LINUX_VERSION:-}") (Package manager: $(bold "$PKG_MANAGER"))"
    elif [[ "$ENV_NAME" == "ish" ]]; then
        info "Detected environment: $(bold ish) — $(bold "Alpine ${ISH_ARCH}") (Package manager: $(bold "$PKG_MANAGER"))"
    else
        info "Detected environment: $(bold "$ENV_NAME") (Package manager: $(bold "$PKG_MANAGER"))"
    fi
}

# ---------------------------------------------------------------------------
# Utilities
# ---------------------------------------------------------------------------
cmd_exists() { command -v "$1" &>/dev/null; }

# Like cmd_exists, but ignores the bind-mounted Termux binaries inside
# proot-distro. Those are Android executables: Termux's ssh reads
# /data/data/com.termux/files/home/.ssh instead of $HOME/.ssh, and most others
# cannot run against the guest's dynamic linker at all. They stay on PATH as a
# fallback for curl/tar during bootstrap, but must never count as installed
# guest tools.
native_cmd_exists() {
    local path
    path="$(command -v "$1" 2>/dev/null || true)"
    [[ -n "$path" ]] || return 1
    if [[ "${IS_PROOT_DISTRO:-0}" -eq 1 && "$path" == /data/data/com.termux/* ]]; then
        return 1
    fi
    return 0
}
http_get() {
    local url="$1"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL "$url"
    elif command -v wget >/dev/null 2>&1; then
        wget -qO- "$url"
    else
        return 1
    fi
}
http_get_pipe() {
    local url="$1"
    shift
    if command -v curl >/dev/null 2>&1 || [ -x /data/data/com.termux/files/usr/bin/curl ]; then
        local c="/data/data/com.termux/files/usr/bin/curl"
        command -v curl >/dev/null 2>&1 && c="$(command -v curl)"
        if (($# == 0)); then
            "$c" -fsSL "$url"
        elif (($# == 1)); then
            "$c" -fsSL "$url" | "$1"
        else
            "$c" -fsSL "$url" | "$@"
        fi
        return $?
    elif command -v wget >/dev/null 2>&1 || [ -x /data/data/com.termux/files/usr/bin/wget ]; then
        local w="/data/data/com.termux/files/usr/bin/wget"
        command -v wget >/dev/null 2>&1 && w="$(command -v wget)"
        if (($# == 0)); then
            "$w" -qO- "$url"
        elif (($# == 1)); then
            "$w" -qO- "$url" | "$1"
        else
            "$w" -qO- "$url" | "$@"
        fi
        return $?
    else
        return 1
    fi
}

# Run a command as root: directly when already root (proot-distro, containers),
# through sudo on a normal Linux desktop.
as_root() {
    if [[ "$(id -u)" -eq 0 ]]; then
        "$@"
    elif cmd_exists sudo; then
        sudo "$@"
    else
        "$@"
    fi
}

# Command shipped by a package whose name differs from the executable.
pkg_command() {
    case "$1" in
        man-db|mandoc)   echo "man" ;;
        openssh-client|openssh-client-default|openssh) echo "ssh" ;;
        gnu-which|which) echo "which" ;;
        neovim)          echo "nvim" ;;
        nodejs|node)     echo "node" ;;
        npm)             echo "npm" ;;
        ca-certificates) echo "update-ca-certificates" ;;
        python3-pip|py3-pip) echo "pip3" ;;
        py3-virtualenv)  echo "virtualenv" ;;
        python)          echo "python3" ;;
        golang|go)       echo "go" ;;
        rust)            echo "rustc" ;;
        cargo)           echo "cargo" ;;
        php83)           echo "php83" ;;
        sqlite)          echo "sqlite3" ;;
        github-cli)      echo "gh" ;;
        procps-ng)       echo "ps" ;;
        default-jdk|openjdk-17|openjdk|openjdk8-jdk) echo "java" ;;
        build-essential|build-base) echo "cc" ;;
        ripgrep)         echo "rg" ;;
        fd-find|fd)      echo "fd" ;;
        imagemagick)     echo "convert" ;;
        *)               echo "$1" ;;
    esac
}

pkg_install() {
    local pkg="$1"
    case "$PKG_MANAGER" in
        pkg)
            if [[ -x /data/data/com.termux/files/usr/bin/pkg ]]; then
                env PATH=/data/data/com.termux/files/usr/bin:$PATH /data/data/com.termux/files/usr/bin/pkg install -y "$pkg"
            elif command -v pkg >/dev/null 2>&1; then
                pkg install -y "$pkg"
            else
                err "pkg not found"
                return 1
            fi
            ;;
        brew)
            if ! cmd_exists brew; then
                warn "Homebrew not found. Installing Homebrew..."
                /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
            fi
            brew install "$pkg"
            ;;
        apt)
            local aptg="/usr/bin/apt-get"
            [[ -x "$aptg" ]] || aptg="$(command -v apt-get 2>/dev/null || echo apt-get)"
            if [[ "$aptg" == *termux/* ]]; then
                aptg="/usr/bin/apt-get"
            fi
            if [[ "$APT_UPDATED" -eq 0 ]]; then
                as_root env DEBIAN_FRONTEND=noninteractive "$aptg" update -y
                APT_UPDATED=1
            fi
            as_root env DEBIAN_FRONTEND=noninteractive "$aptg" install -y \
                -o Dpkg::Options::="--force-confold" "$pkg"
            ;;
        apk)
            # Use the repositories already configured by iSH/Alpine. Do not
            # rewrite /etc/apk/repositories or run a full upgrade here; iSH
            # manages its own repository list and upgrades are user-driven.
            if ! cmd_exists apk; then
                err "apk not found"
                return 1
            fi
            as_root apk add "$pkg"
            ;;
    esac
}

# Remove one OS package. User configuration and caches are intentionally kept
# (apt remove, not purge); package managers may also keep unused dependencies.
pkg_uninstall() {
    local pkg="$1"
    case "$PKG_MANAGER" in
        pkg)
            if [[ -x /data/data/com.termux/files/usr/bin/pkg ]]; then
                env PATH=/data/data/com.termux/files/usr/bin:$PATH /data/data/com.termux/files/usr/bin/pkg uninstall -y "$pkg"
            elif command -v pkg >/dev/null 2>&1; then
                pkg uninstall -y "$pkg"
            else
                err "pkg not found"
                return 1
            fi
            ;;
        brew)
            brew uninstall "$pkg"
            ;;
        apt)
            local aptg="/usr/bin/apt-get"
            [[ -x "$aptg" ]] || aptg="$(command -v apt-get 2>/dev/null || echo apt-get)"
            if [[ "$aptg" == *termux/* ]]; then
                aptg="/usr/bin/apt-get"
            fi
            as_root env DEBIAN_FRONTEND=noninteractive "$aptg" remove -y "$pkg"
            ;;
        apk)
            if ! cmd_exists apk; then
                err "apk not found"
                return 1
            fi
            as_root apk del "$pkg"
            ;;
    esac
}

confirm() {
    local prompt="${1:-Continue?}"
    local default="${2:-y}"
    local hint=" [Y/n] "
    [[ "$default" == "n" ]] && hint=" [y/N] "

    local answer rc=0
    # EOF (non-interactive run, e.g. installer invoked from a script) must not
    # be treated as "yes", otherwise console-driven setup steps would run blind.
    read_line_or_cancel "${prompt}${hint}" answer || rc=$?
    if (( rc == 2 )); then
        echo "  Exiting."
        exit 0
    elif (( rc == 1 )); then
        echo
        return 1
    fi

    if [[ -z "$answer" ]]; then
        [[ "$default" == "y" ]]
        return
    fi
    [[ "$answer" =~ ^[Yy] ]]
}

# ---------------------------------------------------------------------------
# Change-aware installation of files from this repository into $HOME
# ---------------------------------------------------------------------------
# True when the patch prompts should be answered automatically (--yes).
assume_yes() { [[ "$ASSUME_YES" == "1" ]]; }

# True when both paths hold the same content (symlinks compare by target).
files_equal() {
    local a="$1" b="$2"
    if [[ -L "$a" || -L "$b" ]]; then
        [[ "$(readlink "$a" 2>/dev/null || true)" == "$(readlink "$b" 2>/dev/null || true)" ]]
        return
    fi
    cmp -s "$a" "$b"
}

# Copy an existing file aside before it is replaced by the setup's version.
# Prints the backup path on stdout; returns 1 when no backup could be made.
backup_existing_file() {
    local dst="$1"
    [[ -e "$dst" || -L "$dst" ]] || return 1

    local bak="$dst.bak.$(date +%Y%m%d%H%M%S)"
    local n=0
    while [[ -e "$bak" || -L "$bak" ]]; do
        n=$((n + 1))
        bak="$dst.bak.$(date +%Y%m%d%H%M%S).$n"
    done
    cp -pP "$dst" "$bak" || return 1
    printf '%s\n' "$bak"
}

# Render a prepared unified diff. delta is used only on a terminal; otherwise
# the plain diff is printed so redirected logs stay free of ANSI escapes.
_render_diff_file() {
    local file="$1"
    if [[ -t 1 ]] && native_cmd_exists delta; then
        if delta --no-gitconfig --version >/dev/null 2>&1; then
            delta --paging=never --line-numbers --no-gitconfig <"$file" || cat "$file"
        else
            delta --paging=never --line-numbers <"$file" || cat "$file"
        fi
    else
        cat "$file"
    fi
}

# Print a unified diff between the installed file and the setup version.
# Usage: show_diff_preview <current> <setup> [label] [max_lines]
show_diff_preview() {
    local current="$1" setup="$2" label="${3:-}" max="${4:-80}"
    local tmp lines

    # ~/.ssh/config often contains personal host details; keep it out of logs.
    case "$current" in
        .ssh|.ssh/*|*/.ssh|*/.ssh/*) return 0 ;;
    esac

    [[ -n "$label" ]] || label="$(basename "$current")"
    tmp="$(mktemp "${TMPDIR:-/tmp}/shell-setup-diff.XXXXXX")" || return 0

    # diff exits 1 when files differ; that is expected here.
    diff -u -L "current/$label" -L "setup/$label" \
        "$current" "$setup" >"$tmp" 2>/dev/null || true

    lines=$(wc -l <"$tmp" | tr -d '[:space:]')
    if (( lines == 0 )); then
        rm -f "$tmp"
        return 0
    fi

    if (( lines > max )); then
        sed -n "1,${max}p" "$tmp" >"$tmp.preview"
        _render_diff_file "$tmp.preview"
        printf '  %s\n' "$(dim "… diff truncated ($lines lines total)")"
        rm -f "$tmp" "$tmp.preview"
    else
        _render_diff_file "$tmp"
        rm -f "$tmp"
    fi
}

# Print a combined diff for several changed files.
# Usage: show_diff_bulk <src_dir> <dst_dir> rel...
show_diff_bulk() {
    local src_dir="$1" dst_dir="$2"
    shift 2

    local tmp rel lines max=200
    case "$dst_dir" in
        .ssh|.ssh/|*/.ssh|*/.ssh/) return 0 ;;
    esac

    tmp="$(mktemp "${TMPDIR:-/tmp}/shell-setup-diff.XXXXXX")" || return 0
    for rel in "$@"; do
        case "$rel" in
            .ssh/*|*/.ssh/*) continue ;;
        esac
        diff -u -L "current/$rel" -L "setup/$rel" \
            "$dst_dir/$rel" "$src_dir/$rel" >>"$tmp" 2>/dev/null || true
    done

    lines=$(wc -l <"$tmp" | tr -d '[:space:]')
    if (( lines == 0 )); then
        rm -f "$tmp"
        return 0
    fi

    if (( lines > max )); then
        sed -n "1,${max}p" "$tmp" >"$tmp.preview"
        _render_diff_file "$tmp.preview"
        printf '  %s\n' "$(dim "… diff truncated ($lines lines total)")"
        rm -f "$tmp" "$tmp.preview"
    else
        _render_diff_file "$tmp"
        rm -f "$tmp"
    fi
}

# Install one file from the repository into $HOME with change detection:
#   destination missing   → install it
#   destination identical → report "already up to date"
#   destination differs   → show a diff and ask before patching; backup kept
# Usage: install_repo_file <src> <dst> [mode] [default]
#   mode    chmod applied to the installed file (e.g. 755)
#   default default answer to the patch prompt, "y" or "n"
install_repo_file() {
    local src="$1" dst="$2" mode="${3:-}" default="${4:-y}"

    if [[ ! -e "$src" && ! -L "$src" ]]; then
        warn "Setup file not found: $(bold "$src")"
        return 1
    fi
    if [[ -d "$dst" ]]; then
        warn "Cannot install $(bold "$dst"): it already exists as a directory."
        return 1
    fi

    mkdir -p "$(dirname "$dst")"

    # Destination does not exist yet → plain install.
    if [[ ! -e "$dst" && ! -L "$dst" ]]; then
        info "Installing $(bold "$dst")"
        if ! cp -P "$src" "$dst"; then
            err "Failed to install $dst."
            return 1
        fi
        [[ -n "$mode" ]] && chmod "$mode" "$dst"
        return 0
    fi

    # Same content → nothing to do.
    if files_equal "$src" "$dst"; then
        info "$(bold "$dst") — $(green "already up to date")"
        return 0
    fi

    # Different content → the setup ships a newer version; show the diff and ask.
    warn "$(bold "$dst") already exists and differs from this Shell-Setup checkout (the setup has a newer version, or you customized it)."
    if ! assume_yes; then
        show_diff_preview "$dst" "$src" "$(basename "$dst")"
    fi
    if ! assume_yes && ! confirm "  Replace it with the setup version? (your file is kept as a backup)" "$default"; then
        info "Kept your version of $(bold "$dst")."
        return 0
    fi

    local bak=""
    if ! bak="$(backup_existing_file "$dst")"; then
        err "Could not back up $dst; leaving it untouched."
        return 1
    fi
    if ! cp -P "$src" "$dst"; then
        err "Failed to patch $dst."
        return 1
    fi
    [[ -n "$mode" ]] && chmod "$mode" "$dst"
    info "Patched $(bold "$dst") (backup: $(bold "$bak"))"
    return 0
}

# List the files that differ from the setup, show a diff preview, then ask once
# whether to replace them all.
# Arguments: src_dir dst_dir default rel-path...
ask_patch_files() {
    local src_dir="$1" dst_dir="$2" default="$3"
    shift 3

    warn "$# file(s) under $(bold "$dst_dir") differ from this Shell-Setup checkout (the setup has a newer version, or they were customized):"
    local rel shown=0
    for rel in "$@"; do
        if (( shown >= 15 )); then
            echo "      $(dim "… and $(($# - shown)) more")"
            break
        fi
        printf '      %s\n' "$(dim "$rel")"
        shown=$((shown + 1))
    done

    if assume_yes; then
        info "Auto-accepting (--yes): replacing the files listed above."
        return 0
    fi
    show_diff_bulk "$src_dir" "$dst_dir" "$@"
    confirm "  Replace them with the setup version? (your files are kept as backups)" "$default"
}

# Replace the listed files with the setup's version, backing up each existing
# copy first. Arguments: src_dir dst_dir rel-path...
patch_repo_files() {
    local src_dir="$1" dst_dir="$2"
    shift 2

    local rel src dst bak
    for rel in "$@"; do
        src="$src_dir/$rel"
        dst="$dst_dir/$rel"

        if [[ ! -e "$src" && ! -L "$src" ]]; then
            warn "Skipping $(bold "$dst"): not found in the setup."
            continue
        fi
        if [[ -d "$dst" ]]; then
            warn "Skipping $(bold "$dst"): it already exists as a directory."
            continue
        fi

        mkdir -p "$(dirname "$dst")"
        if ! bak="$(backup_existing_file "$dst")"; then
            warn "Could not back up $(bold "$dst"); left it untouched."
            continue
        fi
        if ! cp -P "$src" "$dst"; then
            err "Failed to patch $dst."
            continue
        fi
        info "Patched $(bold "$dst") (backup: $(bold "$bak"))"
    done
    return 0
}

# Safe recursive copy: merges contents of src_dir into dst_dir without deleting
# any existing files in dst_dir that are not part of this project. New files
# are copied right away; files that already exist but differ from the setup are
# only replaced after confirmation, with a backup of the existing copy.
safe_copy_recursive() {
    local src_dir="$1"
    local dst_dir="$2"

    [[ -d "$src_dir" ]] || return 0
    mkdir -p "$dst_dir"

    # Recreate directory hierarchy in destination
    while IFS= read -r -d '' dir; do
        mkdir -p "$dst_dir/${dir#./}"
    done < <(cd "$src_dir" && find . -mindepth 1 -type d -print0)

    # Collect files and symlinks
    local -a rels=()
    while IFS= read -r -d '' file; do
        rels+=("${file#./}")
    done < <(cd "$src_dir" && find . -mindepth 1 \( -type f -o -type l \) -print0)
    if (( ${#rels[@]} == 0 )); then
        return 0
    fi

    local rel target new=0 same=0
    local -a changed=()
    for rel in "${rels[@]}"; do
        target="$dst_dir/$rel"

        # Preserve existing user git account list (do not overwrite with repo template)
        if [[ "$rel" == "git/accountList" && -f "$target" ]]; then
            continue
        fi
        # A directory in the destination cannot be replaced by a file.
        if [[ -d "$target" ]]; then
            warn "Skipping $(bold "$target"): it already exists as a directory."
            continue
        fi

        mkdir -p "$(dirname "$target")"

        if [[ ! -e "$target" && ! -L "$target" ]]; then
            cp -P "$src_dir/$rel" "$target"
            new=$((new + 1))
        elif files_equal "$src_dir/$rel" "$target"; then
            same=$((same + 1))
        else
            changed+=("$rel")
        fi
    done

    if (( new > 0 )); then
        info "Installed $(bold "$new") new file(s) into $(bold "$dst_dir")"
    fi
    if (( same > 0 )); then
        info "$(bold "$same") file(s) in $(bold "$dst_dir") are already up to date"
    fi

    if (( ${#changed[@]} == 0 )); then
        return 0
    fi

    if ask_patch_files "$src_dir" "$dst_dir" y "${changed[@]}"; then
        patch_repo_files "$src_dir" "$dst_dir" "${changed[@]}"
    else
        info "Kept your $(( ${#changed[@]} )) modified file(s) in $(bold "$dst_dir")"
    fi
    return 0
}

# ---------------------------------------------------------------------------
# 1. Zsh Shell Installation & Default Configuration
# ---------------------------------------------------------------------------
set_passwd_shell() {
    local user="$1"
    local shell_path="$2"

    if ! grep -q "^${user}:" /etc/passwd 2>/dev/null; then
        warn "User '${user}' not found in /etc/passwd; cannot set default shell."
        return 1
    fi

    as_root sed -i "s|^\(${user}:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:\).*|\1${shell_path}|" /etc/passwd
}

install_zsh() {
    header "Zsh Shell Setup"

    local zsh_path="" candidate
    if [[ "$ENV_NAME" == "linux" ]]; then
        # A Termux zsh is visible through the proot bind mount, but it belongs
        # to Android, not the container. Only accept a guest executable and
        # install the guest package when one is missing.
        for candidate in /usr/bin/zsh /bin/zsh /usr/local/bin/zsh; do
            if [[ -x "$candidate" ]]; then
                zsh_path="$candidate"
                break
            fi
        done
        if [[ -z "$zsh_path" ]]; then
            info "Installing zsh..."
            pkg_install zsh
            for candidate in /usr/bin/zsh /bin/zsh /usr/local/bin/zsh; do
                if [[ -x "$candidate" ]]; then
                    zsh_path="$candidate"
                    break
                fi
            done
        fi
    elif cmd_exists zsh; then
        zsh_path="$(command -v zsh)"
    else
        info "Installing zsh..."
        pkg_install zsh
        zsh_path="$(command -v zsh || true)"
    fi

    if [[ -z "$zsh_path" ]]; then
        err "zsh was installed but its executable could not be found."
        exit 1
    fi

    info "Zsh is ready: $("$zsh_path" --version 2>/dev/null || echo "$zsh_path")"
    info "Setting zsh as default shell ($zsh_path)..."
    case "$ENV_NAME" in
        termux)
            chsh -s zsh
            ;;
        mac)
            if ! grep -qF "$zsh_path" /etc/shells 2>/dev/null; then
                warn "Adding $zsh_path to /etc/shells (requires sudo)"
                echo "$zsh_path" | as_root tee -a /etc/shells >/dev/null
            fi
            as_root chsh -s "$zsh_path" "$(whoami)"
            ;;
        linux)
            if ! grep -qF "$zsh_path" /etc/shells 2>/dev/null; then
                echo "$zsh_path" | as_root tee -a /etc/shells >/dev/null
            fi
            local current_user
            current_user="$(id -un)"
            if native_cmd_exists chsh; then
                if ! as_root chsh -s "$zsh_path" "$current_user"; then
                    # Minimal proot-distro images (notably Debian) can ship chsh
                    # but still fail under proot/PAM. Patch /etc/passwd directly.
                    warn "chsh failed. Patching /etc/passwd directly..."
                    set_passwd_shell "$current_user" "$zsh_path"
                fi
            else
                # In minimal proot containers chsh may be absent — patch /etc/passwd directly
                warn "chsh not found. Patching /etc/passwd directly..."
                set_passwd_shell "$current_user" "$zsh_path"
            fi
            ;;
        ish)
            # iSH runs as root and may not ship chsh; patch /etc/passwd directly.
            if [[ -f /etc/shells ]] && ! grep -qF "$zsh_path" /etc/shells 2>/dev/null; then
                echo "$zsh_path" | as_root tee -a /etc/shells >/dev/null
            fi
            set_passwd_shell "$(id -un)" "$zsh_path"
            ;;
    esac
    info "Default shell configured to zsh."
}

# ---------------------------------------------------------------------------
# 2. Package helpers & module dependencies
# ---------------------------------------------------------------------------
# A package counts as installed when dpkg knows it (apt) or when its executable
# exists. The executable fallback covers virtual packages such as "which".
pkg_installed() {
    local pkg="$1"
    if [[ "$PKG_MANAGER" == "apt" ]] && dpkg -s "$pkg" &>/dev/null 2>&1; then
        return 0
    fi
    if [[ "$PKG_MANAGER" == "apk" ]] && apk info -e "$pkg" >/dev/null 2>&1; then
        return 0
    fi
    local cmd
    cmd="$(pkg_command "$pkg")"
    [[ -n "$cmd" ]] && native_cmd_exists "$cmd"
}

pkg_ensure() {
    local pkg="$1"
    if pkg_installed "$pkg"; then
        info "$pkg — $(green "already installed")"
    else
        info "Installing $pkg..."
        pkg_install "$pkg"
    fi
}

# Packages each module needs in order to work on its own.
shell_dep_pkgs() {
    case "$ENV_NAME" in
        linux)  echo "git ca-certificates" ;;
        termux) echo "git" ;;
        mac)    echo "git" ;;
        ish)    echo "git ca-certificates" ;;
    esac
}

nvim_dep_pkgs() {
    case "$ENV_NAME" in
        linux|termux|mac|ish) echo "neovim" ;;
    esac
}

ssh_dep_pkgs() {
    case "$ENV_NAME" in
        linux)  echo "openssh-client" ;;
        termux) echo "openssh" ;;
        mac)    echo "" ;;
        ish)    echo "openssh-client-default" ;;
    esac
}

ensure_pkgs() {
    local pkg
    for pkg in "$@"; do
        pkg_ensure "$pkg"
    done
}

# ---------------------------------------------------------------------------
# 2b. Optional quality-of-life CLI tools
# ---------------------------------------------------------------------------
qol_specs() {
    case "$ENV_NAME" in
        linux)
            QOL_SPECS=(
                "tree|tree|trd / tra / trview aliases"
                "gnu-which|which|'which' lookups in scripts"
                "man-db|man|man pages and 'git help'"
                "less|less|pagers (git log, man)"
                "curl|curl|downloading installers"
                "wget|wget|downloading files"
                "unzip|unzip|.zip extraction"
                "file|file|file type detection"
                "procps|ps|process tools (ps, top)"
            )
            ;;
        termux)
            QOL_SPECS=(
                "tree|tree|trd / tra / trview aliases"
                "which|which|'which' lookups in scripts"
                "mandoc|man|man pages and 'git help'"
                "less|less|pagers (git log, man)"
                "curl|curl|downloading installers"
                "wget|wget|downloading files"
                "unzip|unzip|.zip extraction"
                "file|file|file type detection"
                "procps|ps|process tools (ps, top)"
            )
            ;;
        mac)
            QOL_SPECS=(
                "tree|tree|trd / tra / trview aliases"
                "which|which|'which' lookups in scripts"
                "mandoc|man|man pages and 'git help'"
                "less|less|pagers (git log, man)"
                "curl|curl|downloading installers"
                "wget|wget|downloading files"
                "unzip|unzip|.zip extraction"
                "file|file|file type detection"
            )
            ;;
        ish)
            QOL_SPECS=(
                "tree|tree|trd / tra / trview aliases"
                "which|which|'which' lookups in scripts"
                "mandoc|man|man pages and 'git help'"
                "less|less|pagers (git log, man)"
                "curl|curl|downloading installers"
                "wget|wget|downloading files"
                "unzip|unzip|.zip extraction"
                "file|file|file type detection"
                "procps-ng|ps|process tools (ps, top)"
            )
            ;;
    esac
}

# Optional, defaults to "no": show exactly which features break when skipped.
install_qol_tools() {
    header "Recommended CLI Tools (optional)"

    qol_specs
    local -a missing=()
    local spec pkg label purpose
    for spec in "${QOL_SPECS[@]}"; do
        IFS='|' read -r pkg label purpose <<< "$spec"
        pkg_installed "$pkg" || missing+=("$spec")
    done

    if [[ ${#missing[@]} -eq 0 ]]; then
        info "All recommended CLI tools are already installed."
        return 0
    fi

    echo "  Not required, but skipping them disables these features:"
    echo
    for spec in "${missing[@]}"; do
        IFS='|' read -r pkg label purpose <<< "$spec"
        printf "    %-12s → %s\n" "$label" "$purpose"
    done
    echo

    if ! confirm "  Install them now?" n; then
        local -a names=()
        for spec in "${missing[@]}"; do
            IFS='|' read -r pkg label purpose <<< "$spec"
            names+=("$label")
        done
        warn "Skipped: ${names[*]}"
        warn "The features listed above will not work until those tools are installed."
        return 0
    fi

    for spec in "${missing[@]}"; do
        IFS='|' read -r pkg label purpose <<< "$spec"
        pkg_ensure "$pkg"
    done
}

# Legacy entry point for --essentials: the union of all module dependencies.
install_essentials() {
    header "Essential Packages"

    ensure_pkgs $(shell_dep_pkgs) zsh $(nvim_dep_pkgs) $(ssh_dep_pkgs)

    qol_specs
    local spec pkg label purpose
    for spec in "${QOL_SPECS[@]}"; do
        IFS='|' read -r pkg label purpose <<< "$spec"
        pkg_ensure "$pkg"
    done
}

# ---------------------------------------------------------------------------
# 3. Shell environment (Option 1)
# ---------------------------------------------------------------------------
install_shell_configs() {
    header "Shell Configuration Files"

    mkdir -p "$ZSH_DIR"

    # git is needed to clone the syntax-highlighting plugin. Use the guest
    # package inside proot; Termux's git only counts as installed in Termux.
    pkg_installed git || pkg_ensure git

    if [[ -d "$REPO_DIR/zsh" ]]; then
        info "Copying zsh modules from $(bold "$REPO_DIR/zsh/") → ~/.zsh/"
        local f base new=0 same=0
        local -a changed=()
        for f in "$REPO_DIR/zsh"/*.zsh; do
            [[ -e "$f" ]] || continue
            base="$(basename "$f")"
            if [[ ! -e "$ZSH_DIR/$base" && ! -L "$ZSH_DIR/$base" ]]; then
                cp "$f" "$ZSH_DIR/$base"
                new=$((new + 1))
            elif files_equal "$f" "$ZSH_DIR/$base"; then
                same=$((same + 1))
            else
                changed+=("$base")
            fi
        done

        if (( new > 0 )); then
            info "Installed $(bold "$new") new module(s) into ~/.zsh/"
        fi
        if (( same > 0 )); then
            info "$(bold "$same") module(s) in ~/.zsh/ are already up to date"
        fi
        if (( ${#changed[@]} > 0 )); then
            if ask_patch_files "$REPO_DIR/zsh" "$ZSH_DIR" y "${changed[@]}"; then
                patch_repo_files "$REPO_DIR/zsh" "$ZSH_DIR" "${changed[@]}"
            else
                info "Kept your $(( ${#changed[@]} )) modified module(s) in $(bold "$ZSH_DIR")"
            fi
        fi

        if [[ -f "$REPO_DIR/zsh/customizeGit.sh" ]]; then
            install_repo_file "$REPO_DIR/zsh/customizeGit.sh" "$ZSH_DIR/customizeGit.sh" 755
        fi

        # Legacy cleanups only. Never touch ~/.zsh/git-custom.zsh: it holds
        # account wrappers generated locally by the Git module.
        rm -f "$ZSH_DIR/git-submodule.zsh"
        rm -f "$ZSH_DIR/no-git.zsh"
    fi

    if [[ -f "$ENV_DIR/base.sh" ]]; then
        install_repo_file "$ENV_DIR/base.sh" "$ZSH_DIR/base.zsh"
    elif [[ -f "$ENV_DIR/no-git" ]]; then
        install_repo_file "$ENV_DIR/no-git" "$ZSH_DIR/base.zsh"
    fi

    local plugin_dir="$ZSH_DIR/plugins/zsh-syntax-highlighting"
    if [[ ! -d "$plugin_dir" ]]; then
        info "Installing zsh-syntax-highlighting plugin..."
        mkdir -p "$ZSH_DIR/plugins"
        git clone https://github.com/zsh-users/zsh-syntax-highlighting.git "$plugin_dir"
    else
        info "zsh-syntax-highlighting plugin already installed, skipping."
    fi

    if [[ -d "$ENV_DIR/.termux" ]]; then
        info "Copying Termux configuration from $(bold "$ENV_DIR/.termux/") → ~/.termux/"
        safe_copy_recursive "$ENV_DIR/.termux" "$HOME/.termux"
        if cmd_exists termux-reload-settings; then
            info "Reloading Termux settings (termux-reload-settings)..."
            termux-reload-settings 2>/dev/null || true
        fi
    fi

    patch_zshrc
}

install_shell() {
    header "Shell Environment (Zsh)"

    ensure_pkgs $(shell_dep_pkgs)
    install_zsh
    install_qol_tools
    install_shell_configs

    if [[ "${SHELL_OFFER_NVIM:-1}" -eq 1 ]]; then
        echo
        if confirm "  Also set up Neovim as the default editor (same as Option 2)?" y; then
            install_nvim
        fi
    fi
}

# ---------------------------------------------------------------------------
# 3b. Neovim (Option 2)
# ---------------------------------------------------------------------------
install_nvim_config() {
    header "Neovim Configuration"

    local src="$REPO_DIR/.config/nvim"
    if [[ -d "$src" ]]; then
        info "Copying Neovim config from $(bold "$src/") → ~/.config/nvim/"
        safe_copy_recursive "$src" "$HOME/.config/nvim"
    elif [[ -d "$REPO_DIR/nvim" ]]; then
        info "Copying legacy Neovim config from $(bold "$REPO_DIR/nvim/") → ~/.config/nvim/"
        safe_copy_recursive "$REPO_DIR/nvim" "$HOME/.config/nvim"
    else
        warn "No Neovim configuration found in the repository."
    fi

    if native_cmd_exists git; then
        git config --global core.editor nvim 2>/dev/null || true
    fi

    if [[ -f "$ZSHRC" ]]; then
        patch_zshrc_editor
    else
        warn "~/.zshrc not found; skipped the EDITOR/VISUAL block."
        warn "Run Option 1 (Shell environment) to finish the zsh setup."
    fi
}

install_nvim() {
    header "Neovim Editor"

    ensure_pkgs $(nvim_dep_pkgs)
    install_nvim_config

    if native_cmd_exists nvim; then
        if confirm "  Pre-install Neovim plugins now (lazy.nvim sync)?" y; then
            info "Running lazy.nvim sync (this may take a while)..."
            if nvim --headless "+Lazy! sync" +qa 2>/dev/null; then
                info "Neovim plugins installed."
            else
                warn "Plugin sync failed (offline?). Plugins install on first launch."
            fi
        fi
    fi
}

# ---------------------------------------------------------------------------
# 3c. Git accounts & SSH (Option 3)
# ---------------------------------------------------------------------------
install_git_helpers() {
    mkdir -p "$ZSH_DIR"

    if [[ -f "$REPO_DIR/zsh/git-functions.zsh" ]]; then
        install_repo_file "$REPO_DIR/zsh/git-functions.zsh" "$ZSH_DIR/git-functions.zsh"
    fi

    if [[ -f "$REPO_DIR/zsh/customizeGit.sh" ]]; then
        install_repo_file "$REPO_DIR/zsh/customizeGit.sh" "$ZSH_DIR/customizeGit.sh" 755
    fi

    # The generated account wrappers only exist inside a zsh session. Make
    # sure ~/.zshrc loads ~/.zsh/*.zsh even when the Git module is run on its
    # own, instead of silently installing functions that never get sourced.
    patch_zshrc
}

# Old installs may contain HTML-style comments copied from the template.
# OpenSSH rejects "<!--" with "Bad configuration option", so strip them.
repair_ssh_config() {
    local cfg="$HOME/.ssh/config"
    [[ -f "$cfg" ]] || return 0

    if grep -qE '^[[:space:]]*(<!--|-->)' "$cfg"; then
        warn "~/.ssh/config contains HTML-style comments (<!-- -->), which OpenSSH rejects."
        local backup="$cfg.bak.$(date +%Y%m%d%H%M%S)"
        cp "$cfg" "$backup"
        sed -i -E '/^[[:space:]]*<!--/d; /^[[:space:]]*-->[[:space:]]*$/d' "$cfg"
        info "Removed invalid comment markers (backup: $(bold "$backup"))"
    fi
}

# Print or extract the "Host github.com-<account>" blocks that Shell-Setup
# manages for accounts in ~/.config/git/accountList. These entries are expected
# to differ from the repository template, so they are ignored when deciding
# whether ~/.ssh/config needs patching.
# Usage: ssh_config_filter strip|extract <input> <output>
ssh_config_filter() {
    local mode="$1" input="$2" output="$3"
    local list="$HOME/.config/git/accountList"

    awk -v mode="$mode" -v list="$list" '
        function trim(s) {
            sub(/^[[:space:]]+/, "", s)
            sub(/[[:space:]]+$/, "", s)
            return s
        }
        function host_account(line,    h) {
            if (line !~ /^[[:space:]]*Host[[:space:]]+github\.com-/) return ""
            h = line
            sub(/^[[:space:]]*Host[[:space:]]+/, "", h)
            sub(/[[:space:]].*$/, "", h)
            sub(/^github\.com-/, "", h)
            return h
        }
        BEGIN {
            while ((getline line < list) > 0) {
                if (line ~ /^[[:space:]]*#/ || line ~ /^[[:space:]]*$/) continue
                n = split(line, parts, /[|:]/)
                u = trim(parts[1])
                if (u != "") managed[u] = 1
            }
            close(list)
            in_block = 0
        }
        {
            line = $0

            if (mode == "extract") {
                if (line ~ /^[[:space:]]*#[[:space:]]*Custom SSH Host for[[:space:]]+/) {
                    c = line
                    sub(/^[[:space:]]*#[[:space:]]*Custom SSH Host for[[:space:]]+/, "", c)
                    c = trim(c)
                    if (c in managed) { print line; next }
                }
                h = host_account(line)
                if (h != "" && (h in managed)) { in_block = 1; print line; next }
                if (in_block) {
                    if (line ~ /^[[:space:]]+/ || line ~ /^[[:space:]]*$/) { print line; next }
                    in_block = 0
                }
                next
            }

            # strip mode
            if (line ~ /^[[:space:]]*#[[:space:]]*Custom SSH Host for[[:space:]]+/) {
                c = line
                sub(/^[[:space:]]*#[[:space:]]*Custom SSH Host for[[:space:]]+/, "", c)
                c = trim(c)
                if (c in managed) next
            }
            h = host_account(line)
            if (h != "" && (h in managed)) { in_block = 1; next }
            if (in_block) {
                if (line ~ /^[[:space:]]+/ || line ~ /^[[:space:]]*$/) next
                in_block = 0
            }
            print line
        }
    ' "$input" > "$output"
}

# Install ~/.ssh/config while treating the account host entries generated by
# this setup as expected content. If only those blocks differ, the file is
# reported as up to date; any other difference still triggers the normal
# preview/prompt and the managed blocks are preserved when patching.
install_ssh_config() {
    local src="$REPO_DIR/.ssh/config"
    local dst="$HOME/.ssh/config"

    [[ -f "$src" ]] || return 0

    if [[ ! -e "$dst" && ! -L "$dst" ]]; then
        install_repo_file "$src" "$dst" 600 n
        return $?
    fi

    local tmpdir norm_src norm_dst managed
    if ! tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/shell-setup-ssh.XXXXXX" 2>/dev/null)"; then
        # Fall back to the generic path if a temp directory is unavailable.
        install_repo_file "$src" "$dst" 600 n
        return $?
    fi
    norm_src="$tmpdir/config.setup"
    norm_dst="$tmpdir/config.current"
    managed="$tmpdir/managed.hosts"

    cp -p "$src" "$norm_src" 2>/dev/null || cp "$src" "$norm_src"
    ssh_config_filter strip "$dst" "$norm_dst"
    ssh_config_filter extract "$dst" "$managed"

    # -B ignores blank-line-only differences left behind by removed blocks.
    if diff -q -B "$norm_src" "$norm_dst" >/dev/null 2>&1; then
        info "$(bold "$dst") — $(green "already up to date") (managed account host entries ignored)"
        rm -rf "$tmpdir"
        return 0
    fi

    warn "$(bold "$dst") has content outside the managed account host entries (the setup has a newer version, or you added other hosts)."
    if ! assume_yes; then
        show_diff_preview "$norm_dst" "$norm_src" "config" 80
    fi
    if ! assume_yes && ! confirm "  Replace it with the setup version? (managed account hosts are kept; your file is backed up)" n; then
        info "Kept your version of $(bold "$dst")."
        rm -rf "$tmpdir"
        return 0
    fi

    local bak=""
    if ! bak="$(backup_existing_file "$dst")"; then
        err "Could not back up $dst; leaving it untouched."
        rm -rf "$tmpdir"
        return 1
    fi
    if ! cp -P "$src" "$dst"; then
        err "Failed to patch $dst."
        rm -rf "$tmpdir"
        return 1
    fi

    if [[ -s "$managed" ]]; then
        {
            printf '\n'
            cat "$managed"
        } >> "$dst"
    fi
    chmod 600 "$dst"
    info "Patched $(bold "$dst") (managed account hosts kept; backup: $(bold "$bak"))"
    rm -rf "$tmpdir"
    return 0
}

install_ssh_files() {
    local ssh_dir="$HOME/.ssh"
    mkdir -p "$ssh_dir"
    chmod 700 "$ssh_dir"

    if [[ -f "$REPO_DIR/.ssh/config" ]]; then
        # ~/.ssh/config usually holds personal host entries, so the patch
        # prompt defaults to "no" and the existing file is always backed up.
        # Account host entries generated by this setup are ignored for the
        # up-to-date check so the file is not reported as differing forever.
        install_ssh_config
    fi

    repair_ssh_config

    if [[ -f "$REPO_DIR/.ssh/setup.sh" ]]; then
        install_repo_file "$REPO_DIR/.ssh/setup.sh" "$ssh_dir/setup.sh" 755
    fi

    # Make sure OpenSSH can actually parse the resulting config.
    if native_cmd_exists ssh && ! ssh -G github.com >/dev/null 2>&1; then
        warn "OpenSSH still cannot parse ~/.ssh/config; please inspect it manually."
    fi
}

install_git_ssh() {
    header "Git Accounts & SSH"

    ensure_pkgs $(ssh_dep_pkgs)
    # In proot, a Termux git is visible on PATH but the guest should own the
    # Git operations that write ~/.gitconfig and call ~/.ssh/config.
    pkg_installed git || pkg_ensure git
    setup_gitconfig
    install_git_helpers
    install_ssh_files

    # Accounts must exist before keys are created: setup.sh names keys,
    # SSH hosts, and signing entries after the account list. Doing SSH first
    # (the old order) created keys that were not attached to any account and
    # made the account manager ask for the same information again.
    local count
    count="$(account_entry_count)"

    echo
    info "$(bold "Step 1 of 2") — Git accounts and clone wrappers"
    if (( count > 0 )); then
        info "Found $(bold "$count") configured account(s)."
    fi

    local account_default="y"
    (( count > 0 )) && account_default="n"
    if confirm "  Open the Git account manager now?" "$account_default"; then
        SHELL_SETUP_NO_SSH_PROMPT=1 setup_git_accounts
    else
        info "Skipped the account manager."
    fi

    count="$(account_entry_count)"
    if (( count > 0 )); then
        sync_git_wrappers
        sync_allowed_signers
    fi

    echo
    info "$(bold "Step 2 of 2") — SSH keys and commit signing"
    if (( count == 0 )); then
        warn "No Git accounts are configured yet, so keys would have nothing to attach to."
        info "Add accounts with $(bold "git-accounts"), then run $(bold "ssh-setup")."
        return 0
    fi

    if confirm "  Set up SSH keys for your ${count} account(s) now?" y; then
        run_ssh_setup
    else
        info "Skipped. Run it anytime with: $(bold "bash ~/.ssh/setup.sh")"
    fi
}

# Number of real (non-comment, non-blank) entries in the account list.
account_entry_count() {
    local file="$HOME/.config/git/accountList"
    [[ -f "$file" ]] || { echo 0; return 0; }
    awk '
        /^[[:space:]]*#/ { next }
        /^[[:space:]]*$/ { next }
        { count++ }
        END { print count + 0 }
    ' "$file"
}

# Regenerate ~/.zsh/git-custom.zsh from the account list without opening the
# interactive manager. Keeps clone wrappers available when Option 3 is run on
# an existing account list (for example after a fresh install or an update).
sync_git_wrappers() {
    # Prefer this checkout's customizer: an older installed copy can call
    # ~/.ssh/setup.sh --sync-signers without checking support, which opens the
    # interactive SSH menu invisibly and looks like a hang.
    local customizer=""
    if [[ -f "$REPO_DIR/zsh/customizeGit.sh" ]]; then
        customizer="$REPO_DIR/zsh/customizeGit.sh"
    elif [[ -f "$HOME/.zsh/customizeGit.sh" ]]; then
        customizer="$HOME/.zsh/customizeGit.sh"
    fi
    [[ -n "$customizer" ]] || return 0

    SHELL_SETUP_NO_SSH_PROMPT=1 bash "$customizer" --sync </dev/null >/dev/null 2>&1 || return 0
}

# Register signing keys that already exist in ~/.ssh but are missing from
# ~/.config/git/allowed_signers (restored backups, older installs, or accounts
# added after the keys were created). Best-effort: never fail the install.
sync_allowed_signers() {
    # Older helpers ignored arguments and opened the interactive SSH menu.
    # Because this sync hides stdout/stderr, that looked like the installer
    # hanging on an invisible prompt. Only call a helper that implements the
    # non-interactive flag, and fall back to the current copy in this checkout
    # while ~/.ssh/setup.sh is still outdated.
    local helper=""
    if [[ -f "$HOME/.ssh/setup.sh" ]] \
        && grep -q -- '--sync-signers)' "$HOME/.ssh/setup.sh" 2>/dev/null; then
        helper="$HOME/.ssh/setup.sh"
    elif [[ -f "$REPO_DIR/.ssh/setup.sh" ]] \
        && grep -q -- '--sync-signers)' "$REPO_DIR/.ssh/setup.sh" 2>/dev/null; then
        helper="$REPO_DIR/.ssh/setup.sh"
    fi
    [[ -n "$helper" ]] || return 0

    bash "$helper" --sync-signers </dev/null >/dev/null 2>&1 || true
}

# Run the SSH helper once, with a consistent success/failure message.
run_ssh_setup() {
    if [[ ! -f "$HOME/.ssh/setup.sh" ]]; then
        install_ssh_files
    fi
    if [[ ! -f "$HOME/.ssh/setup.sh" ]]; then
        err "~/.ssh/setup.sh not found."
        return 1
    fi

    if bash "$HOME/.ssh/setup.sh"; then
        info "SSH setup finished."
    else
        warn "SSH setup ended without completing."
        warn "Re-run it anytime with: $(bold "bash ~/.ssh/setup.sh")"
        return 1
    fi
}

# ---------------------------------------------------------------------------
# Global Git Configuration & Allowed Signers
# ---------------------------------------------------------------------------
setup_gitconfig() {
    header "Global Git Configuration"

    local global_gitconfig="$HOME/.gitconfig"
    local repo_gitconfig="$REPO_DIR/.gitconfig"
    local git_config_dir="$HOME/.config/git"
    local allowed_signers="$git_config_dir/allowed_signers"

    # Ensure ~/.config/git/allowed_signers exists
    mkdir -p "$git_config_dir"
    if [[ ! -f "$allowed_signers" ]]; then
        touch "$allowed_signers"
        info "Created $allowed_signers"
    fi

    # Ensure ~/.config/git/accountList exists
    local account_list="$git_config_dir/accountList"
    if [[ ! -f "$account_list" && -f "$REPO_DIR/.config/git/accountList" ]]; then
        info "Installing initial account list → $account_list"
        cp "$REPO_DIR/.config/git/accountList" "$account_list"
    elif [[ -f "$account_list" ]]; then
        info "$(bold "$account_list") — $(green "kept") (existing accounts are never replaced)"
    fi

    if [[ ! -f "$global_gitconfig" && -f "$repo_gitconfig" ]]; then
        info "Copying default .gitconfig from $(bold "$repo_gitconfig") → ~/.gitconfig"
        cp "$repo_gitconfig" "$global_gitconfig"
    else
        info "Keeping your existing ~/.gitconfig; applying setup settings via git config..."
        git config --global gpg.ssh.allowedSignersFile ~/.config/git/allowed_signers 2>/dev/null || true
    fi

    if native_cmd_exists delta; then
        info "Configuring git-delta as the pager..."
        git config --global core.pager delta 2>/dev/null || true
        git config --global interactive.diffFilter "delta --color-only" 2>/dev/null || true
        git config --global delta.navigate true 2>/dev/null || true
        git config --global delta.line-numbers true 2>/dev/null || true
        git config --global delta.side-by-side false 2>/dev/null || true
        git config --global merge.conflictstyle diff3 2>/dev/null || true
        git config --global diff.colorMoved default 2>/dev/null || true
    fi

    # Never leave an empty allowed_signers file next to real signing keys.
    # The SSH helper may not be installed yet (fresh install), so only hint in
    # that case; install_git_ssh runs the sync once the helper exists.
    if [[ -f "$HOME/.ssh/setup.sh" ]]; then
        sync_allowed_signers
    elif [[ ! -s "$allowed_signers" ]] && compgen -G "$HOME/.ssh/*_Signing.pub" >/dev/null 2>&1; then
        info "Existing signing keys found. Register them with: $(bold "bash ~/.ssh/setup.sh --sync-signers")"
    fi

    info "Global Git configuration setup completed."
}

# ---------------------------------------------------------------------------
# Patch or Create ~/.zshrc
# ---------------------------------------------------------------------------
# Return the managed block for the current environment. When the environment
# ships its own .zshrc with managed markers (e.g. Linux/.zshrc), use that so the
# config lives in the repo instead of in this script. Termux/macOS .zshrc files
# have no markers, so they keep the generic fallback block for compatibility.
managed_zshrc_block() {
    local env_zshrc="$ENV_DIR/.zshrc"

    if [[ -f "$env_zshrc" ]] \
        && grep -qF "$MANAGED_BEGIN" "$env_zshrc" \
        && grep -qF "$MANAGED_END" "$env_zshrc"; then
        awk -v begin="$MANAGED_BEGIN" -v end="$MANAGED_END" '
            $0 == begin { in_block = 1 }
            in_block    { print }
            $0 == end   { in_block = 0 }
        ' "$env_zshrc"
        return
    fi

    cat <<BLOCK
$MANAGED_BEGIN
# Source all modular configs from ~/.zsh/
for f in ~/.zsh/*.zsh(N); do
    source "\$f"
done

# Syntax highlighting plugin (must be last)
[[ -f ~/.zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]] && \\
    source ~/.zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
$MANAGED_END
BLOCK
}

# ~/.zshrc is zsh syntax. A guard at the top turns the confusing bash errors
# ("setopt: command not found", "parse error near '('") into a clear hint when
# someone runs `source ~/.zshrc` from bash. Applied to newly created files and
# to existing files during an update.
ensure_zshrc_guard() {
    [[ -f "$ZSHRC" ]] || return 0
    grep -qF '~/.zshrc is a zsh configuration' "$ZSHRC" && return 0

    local tmp
    tmp="$(mktemp)"
    {
        cat <<'GUARD'
# This file is zsh-only. Sourcing it from bash produces confusing
# "setopt: command not found" and "parse error near '('" messages, so stop
# early with a useful hint instead.
if [ -n "${BASH_VERSION:-}" ]; then
    echo "~/.zshrc is a zsh configuration. Start zsh with: exec zsh" >&2
    return 1 2>/dev/null || exit 1
fi

GUARD
        cat "$ZSHRC"
    } > "$tmp"
    mv "$tmp" "$ZSHRC"
}

patch_zshrc() {
    info "Checking ~/.zshrc configuration..."

    local source_block
    source_block="$(managed_zshrc_block)"

    # Case 1: ~/.zshrc doesn't exist yet
    if [[ ! -f "$ZSHRC" ]]; then
        if [[ -f "$ENV_DIR/.zshrc" ]]; then
            info "Copying preconfigured .zshrc from $(bold "$ENV_DIR/.zshrc") → ~/.zshrc"
            cp "$ENV_DIR/.zshrc" "$ZSHRC"
        else
            info "Creating new ~/.zshrc with module sourcing block"
            echo "$source_block" > "$ZSHRC"
        fi
        ensure_zshrc_guard
        return
    fi

    # Case 2: ~/.zshrc already contains the managed block
    if grep -qF "$MANAGED_BEGIN" "$ZSHRC"; then
        info "Updating existing Shell-Setup managed block in ~/.zshrc"
        local tmp
        tmp=$(mktemp)
        awk -v begin="$MANAGED_BEGIN" -v end="$MANAGED_END" '
            $0 == begin { skip=1; next }
            $0 == end   { skip=0; next }
            !skip
        ' "$ZSHRC" > "$tmp"
        # Drop blank lines left behind by the removed block so repeated runs
        # do not keep adding whitespace, then separate with exactly one blank.
        awk 'NF { last = NR } { line[NR] = $0 } END { for (i = 1; i <= last; i++) print line[i] }' \
            "$tmp" > "$tmp.clean"
        [[ -s "$tmp.clean" ]] && echo "" >> "$tmp.clean"
        echo "$source_block" >> "$tmp.clean"
        mv "$tmp.clean" "$ZSHRC"
        rm -f "$tmp"
        ensure_zshrc_guard
        return
    fi

    # Case 3: ~/.zshrc already sources ~/.zsh/*.zsh (custom or pre-existing loop)
    if grep -qE '(~/\.zsh/\*\.zsh|\$HOME/\.zsh/\*\.zsh|\$ZSH_DIR/\*\.zsh)' "$ZSHRC"; then
        info "~/.zshrc is already configured to source ~/.zsh/*.zsh modules. No changes needed."
        ensure_zshrc_guard
        return
    fi

    # Case 4: ~/.zshrc exists but does not source ~/.zsh modules yet
    info "Appending module sourcing block to ~/.zshrc"
    local tmp
    tmp=$(mktemp)
    awk 'NF { last = NR } { line[NR] = $0 } END { for (i = 1; i <= last; i++) print line[i] }' \
        "$ZSHRC" > "$tmp"
    [[ -s "$tmp" ]] && echo "" >> "$tmp"
    echo "$source_block" >> "$tmp"
    mv "$tmp" "$ZSHRC"
    ensure_zshrc_guard
}

# ---------------------------------------------------------------------------
# Neovim editor block in ~/.zshrc (owned by Option 2)
# ---------------------------------------------------------------------------
# Kept in a separate managed block so re-running Option 1 (which rewrites its
# own block) never removes the editor settings.
patch_zshrc_editor() {
    info "Configuring EDITOR/VISUAL in ~/.zshrc..."

    local block
    block="$(printf '%s\n%s\n%s\n%s' \
        "$EDITOR_BEGIN" \
        'export EDITOR=nvim' \
        'export VISUAL=nvim' \
        "$EDITOR_END")"

    local tmp
    tmp="$(mktemp)"

    if grep -qF "$EDITOR_BEGIN" "$ZSHRC"; then
        awk -v begin="$EDITOR_BEGIN" -v end="$EDITOR_END" '
            $0 == begin { skip = 1; next }
            $0 == end   { skip = 0; next }
            !skip
        ' "$ZSHRC" > "$tmp"
    else
        cp "$ZSHRC" "$tmp"
    fi

    # Drop trailing blank lines, then append exactly one blank line + block.
    awk 'NF { last = NR } { line[NR] = $0 } END { for (i = 1; i <= last; i++) print line[i] }' \
        "$tmp" > "$tmp.clean"
    [[ -s "$tmp.clean" ]] && echo "" >> "$tmp.clean"
    echo "$block" >> "$tmp.clean"

    mv "$tmp.clean" "$ZSHRC"
    rm -f "$tmp"
    ensure_zshrc_guard

    info "EDITOR/VISUAL block written to ~/.zshrc"
}

# ---------------------------------------------------------------------------
# 4. Extensions (Option 5)
# ---------------------------------------------------------------------------
# Direct installers kept for the legacy --node / --php / --antigravity flags.
install_node() {
    header "Installing Node.js"
    case "$ENV_NAME" in
        termux) pkg_install nodejs ;;
        mac)    pkg_install node ;;
        linux)  pkg_install nodejs ;;
        ish)    pkg_install nodejs ;;
    esac
    info "Node.js installation completed: $(node --version 2>/dev/null || echo 'installed')"
}

# Alpine's php83 package provides /usr/bin/php83 without a `php` command.
# Expose `php` through ~/.local/bin so both the user and our checks find it.
ensure_ish_php_cli() {
    [[ "$ENV_NAME" == "ish" ]] || return 0
    if ! native_cmd_exists php && native_cmd_exists php83; then
        mkdir -p "$HOME/.local/bin"
        ln -sf "$(command -v php83)" "$HOME/.local/bin/php"
        export PATH="$HOME/.local/bin:$PATH"
    fi
}

install_php() {
    header "Installing PHP"
    if [[ "$ENV_NAME" == "ish" ]]; then
        pkg_install php83
        ensure_ish_php_cli
    else
        pkg_install php
    fi
    info "PHP installation completed: $(php --version 2>/dev/null | head -n1 || echo 'installed')"
}

install_antigravity_ext() {
    header "Installing Antigravity CLI"

    if native_cmd_exists agy; then
        info "Antigravity CLI — $(green "already installed") ($(agy --version 2>/dev/null || echo "installed"))"
        return 0
    fi

    case "$ENV_NAME" in
        termux)
            info "Installing via wallentx/antigravity-cli-termux (Termux native)..."
            info "Verifying glibc-repo and glibc dependencies..."

            if ! pkg list-installed 2>/dev/null | grep -q glibc-repo; then
                info "Installing glibc-repo..."
                pkg_install glibc-repo
            fi

            if ! pkg list-installed 2>/dev/null | grep -q "^glibc "; then
                info "Installing glibc..."
                pkg_install glibc
            fi

            if ! http_get_pipe https://raw.githubusercontent.com/wallentx/antigravity-cli-termux/dev/install.sh bash; then
                err "Antigravity CLI installation failed."
                return 1
            fi
            ;;
        mac|linux)
            # The wallentx installer is Termux-only. Linux (including
            # proot-distro) and macOS use Google's official installer.
            info "Installing via the official Antigravity CLI installer..."
            if ! http_get_pipe https://antigravity.google/cli/install.sh bash; then
                err "Antigravity CLI installation failed."
                return 1
            fi
            # The official installer writes to ~/.local/bin but does not add it
            # to PATH. Make it usable for the rest of this run as well.
            export PATH="$HOME/.local/bin:$PATH"
            ;;
        ish)
            err "Antigravity CLI has no supported installer for iSH yet."
            return 1
            ;;
    esac

    if native_cmd_exists agy; then
        info "Antigravity CLI installed: $(agy --version 2>/dev/null || echo "agy")"
    else
        warn "agy is not on PATH yet."
        warn "Add ~/.local/bin to PATH (Linux/macOS) or open a new shell."
    fi
}

# OpenCode is supported in proot-distro and experimentally on the ARM64
# iSH fork. App Store iSH is 32-bit x86 and cannot run the official binaries.
is_ish_arm64() {
    [[ "$ENV_NAME" == "ish" ]] || return 1
    case "$ISH_ARCH" in
        aarch64|arm64) return 0 ;;
        *) return 1 ;;
    esac
}

opencode_supported() {
    [[ "${IS_PROOT_DISTRO:-0}" -eq 1 ]] || is_ish_arm64
}

install_opencode_ext() {
    header "Installing OpenCode"

    if ! opencode_supported; then
        if [[ "$ENV_NAME" == "ish" ]]; then
            err "OpenCode on iSH is experimental and requires the ARM64 iSH fork (aarch64)."
            err "App Store iSH is 32-bit x86 and cannot run the official OpenCode binary."
        else
            err "OpenCode is only supported inside a proot-distro container."
            err "On Android, log in first: $(bold "proot-distro login <distro>")"
        fi
        return 1
    fi

    if is_ish_arm64; then
        warn "OpenCode on iSH is experimental; its large binary can exhaust memory or leave iSH unstable/segfaulting after exit."
        # The ARM64 musl binary still dynamically links against libstdc++.
        # Install the runtime before checking for an existing binary so a
        # previous broken install is repaired on rerun.
        if ! pkg_installed libstdc++; then
            info "Installing libstdc++ runtime (required by OpenCode)..."
            pkg_install libstdc++ || { err "Failed to install libstdc++."; return 1; }
        fi
        if ! cmd_exists curl; then
            info "Installing curl (required by the OpenCode installer)..."
            pkg_install curl || { err "Failed to install curl."; return 1; }
        fi
        if ! cmd_exists tar; then
            info "Installing tar (required by the OpenCode installer)..."
            pkg_install tar || { err "Failed to install tar."; return 1; }
        fi
    fi

    export PATH="$HOME/.opencode/bin:$HOME/.local/bin:$PATH"
    mkdir -p "$HOME/.opencode/bin" 2>/dev/null || true

    if native_cmd_exists opencode; then
        info "OpenCode — $(green "already installed") ($(opencode --version 2>/dev/null || echo "installed"))"
        configure_extension_post opencode
        return 0
    fi

    info "Installing OpenCode v2 from the official installer..."
    if is_ish_arm64; then
        # ~/.zsh/paths.zsh already adds ~/.opencode/bin; don't let the
        # upstream installer append a duplicate PATH block to ~/.zshrc.
        if ! http_get_pipe https://opencode.ai/v2/install bash -s -- --no-modify-path; then
            err "OpenCode installation failed."
            return 1
        fi
    else
        if ! http_get_pipe https://opencode.ai/v2/install bash; then
            err "OpenCode installation failed."
            return 1
        fi
    fi

    export PATH="$HOME/.opencode/bin:$HOME/.local/bin:$PATH"
    if native_cmd_exists opencode; then
        info "OpenCode installed: $(opencode --version 2>/dev/null || echo "opencode")"
    else
        warn "OpenCode was installed to ~/.opencode/bin but is not on PATH yet."
        warn "Run $(bold "exec zsh") (or restart your shell) to pick up the updated PATH."
        if is_ish_arm64; then
            err "OpenCode did not install correctly on iSH."
            return 1
        fi
    fi
    configure_extension_post opencode
}

# Direct installer kept for the legacy --antigravity flag.
install_antigravity() {
    install_paths_module
    install_antigravity_ext || warn "Antigravity CLI installation did not complete."
}

# Each entry maps a friendly id to the package(s) that provide it. Package
# names differ per environment, which is why the catalog is per-OS.
ext_catalog() {
    EXT_IDS=()
    EXT_NAMES=()
    EXT_DESCS=()
    EXT_PKGS=()
    EXT_GROUPS=()
    EXT_SELECTED=()
    EXT_INSTALLED=()
    EXT_CUR=0
    EXT_SCROLL=0
    EXT_ACTION="install"

    case "$ENV_NAME" in
        linux)
            EXT_IDS=(python uv ruby node bun pnpm deno php go rust java build bat eza httpie zoxide git-delta rg fd fzf jq tmux direnv gitlfs sqlite gh ffmpeg imagemagick leaf glow)
            EXT_NAMES=("Python" "uv (Python pkg mgr)" "Ruby" "Node.js" "Bun (JS runtime)" "pnpm (JS pkg mgr)" "Deno (JS/TS runtime)" "PHP" "Go" "Rust" "Java (JDK)" "Build tools" "bat (cat with syntax)" "eza (ls replacement)" "HTTPie (HTTP client)" "zoxide (smarter cd)" "git-delta (better diffs)" "ripgrep" "fd" "fzf" "jq" "tmux" "direnv" "Git LFS" "SQLite" "GitHub CLI" "FFmpeg" "ImageMagick" "leaf (Markdown viewer)" "glow (Markdown renderer)")
            EXT_DESCS=("Python 3 + pip + venv" "Fast Python package/dependency manager" "Ruby runtime" "Node.js + npm" "Fast JS runtime/bundler/package manager" "Fast disk-efficient package manager" "Secure JS/TS runtime" "PHP runtime" "Go toolchain" "rustc + cargo" "Default JDK" "gcc, make, headers" "Syntax-highlighted cat" "Modern ls with icons/git (Nerd Font option)" "User-friendly curl/wget alternative" "Learns and jumps to frequent dirs" "Syntax-highlighted git diffs" "Fast recursive grep" "Fast file finder" "Fuzzy finder" "JSON processor" "Terminal multiplexer" "Per-directory environment" "Large file support" "SQLite database" "GitHub CLI" "Audio/video conversion" "Image conversion" "Interactive terminal Markdown previewer" "Render Markdown on the command line")
            EXT_PKGS=("python3 python3-pip python3-venv" "" "ruby" "nodejs npm" "" "" "" "php" "golang" "rustc cargo" "default-jdk" "build-essential" "bat" "eza" "httpie" "zoxide" "git-delta" "ripgrep" "fd-find" "fzf" "jq" "tmux" "direnv" "git-lfs" "sqlite3" "gh" "ffmpeg" "imagemagick" "" "")
            EXT_GROUPS=("Runtimes" "Runtimes" "Runtimes" "JS Tooling" "JS Tooling" "JS Tooling" "JS Tooling" "Runtimes" "Runtimes" "Runtimes" "Runtimes" "Compilers & build" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "Multimedia" "Multimedia" "Markdown" "Markdown")
            ;;
        termux)
            EXT_IDS=(python uv ruby node bun pnpm deno php go rust java build bat eza httpie zoxide git-delta rg fd fzf jq tmux direnv gitlfs sqlite gh ffmpeg imagemagick leaf glow)
            EXT_NAMES=("Python" "uv (Python pkg mgr)" "Ruby" "Node.js" "Bun (JS runtime)" "pnpm (JS pkg mgr)" "Deno (JS/TS runtime)" "PHP" "Go" "Rust" "Java (JDK)" "Build tools" "bat (cat with syntax)" "eza (ls replacement)" "HTTPie (HTTP client)" "zoxide (smarter cd)" "git-delta (better diffs)" "ripgrep" "fd" "fzf" "jq" "tmux" "direnv" "Git LFS" "SQLite" "GitHub CLI" "FFmpeg" "ImageMagick" "leaf (Markdown viewer)" "glow (Markdown renderer)")
            EXT_DESCS=("Python + pip" "Fast Python package/dependency manager" "Ruby runtime" "Node.js + npm" "Fast JS runtime/bundler/package manager" "Fast disk-efficient package manager" "Secure JS/TS runtime" "PHP runtime" "Go toolchain" "Rust toolchain" "OpenJDK 17" "clang + make" "Syntax-highlighted cat" "Modern ls with icons/git (Nerd Font option)" "User-friendly curl/wget alternative" "Learns and jumps to frequent dirs" "Syntax-highlighted git diffs" "Fast recursive grep" "Fast file finder" "Fuzzy finder" "JSON processor" "Terminal multiplexer" "Per-directory environment" "Large file support" "SQLite database" "GitHub CLI" "Audio/video conversion" "Image conversion" "Interactive terminal Markdown previewer" "Render Markdown on the command line")
            EXT_PKGS=("python" "" "ruby" "nodejs" "" "" "" "php" "golang" "rust" "openjdk-17" "clang make" "bat" "eza" "httpie" "zoxide" "git-delta" "ripgrep" "fd" "fzf" "jq" "tmux" "direnv" "git-lfs" "sqlite" "gh" "ffmpeg" "imagemagick" "" "glow")
            EXT_GROUPS=("Runtimes" "Runtimes" "Runtimes" "JS Tooling" "JS Tooling" "JS Tooling" "JS Tooling" "Runtimes" "Runtimes" "Runtimes" "Runtimes" "Compilers & build" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "Multimedia" "Multimedia" "Markdown" "Markdown")
            ;;
        mac)
            EXT_IDS=(python uv ruby node bun pnpm deno php go rust java build bat eza httpie zoxide git-delta rg fd fzf jq tmux direnv gitlfs sqlite gh ffmpeg imagemagick leaf glow)
            EXT_NAMES=("Python" "uv (Python pkg mgr)" "Ruby" "Node.js" "Bun (JS runtime)" "pnpm (JS pkg mgr)" "Deno (JS/TS runtime)" "PHP" "Go" "Rust" "Java (JDK)" "Build tools" "bat (cat with syntax)" "eza (ls replacement)" "HTTPie (HTTP client)" "zoxide (smarter cd)" "git-delta (better diffs)" "ripgrep" "fd" "fzf" "jq" "tmux" "direnv" "Git LFS" "SQLite" "GitHub CLI" "FFmpeg" "ImageMagick" "leaf (Markdown viewer)" "glow (Markdown renderer)")
            EXT_DESCS=("Python + pip" "Fast Python package/dependency manager" "Ruby runtime" "Node.js + npm" "Fast JS runtime/bundler/package manager" "Fast disk-efficient package manager" "Secure JS/TS runtime" "PHP runtime" "Go toolchain" "Rust toolchain" "OpenJDK" "make" "Syntax-highlighted cat" "Modern ls with icons/git (Nerd Font option)" "User-friendly curl/wget alternative" "Learns and jumps to frequent dirs" "Syntax-highlighted git diffs" "Fast recursive grep" "Fast file finder" "Fuzzy finder" "JSON processor" "Terminal multiplexer" "Per-directory environment" "Large file support" "SQLite database" "GitHub CLI" "Audio/video conversion" "Image conversion" "Interactive terminal Markdown previewer" "Render Markdown on the command line")
            EXT_PKGS=("python" "" "ruby" "node" "" "" "" "php" "go" "rust" "openjdk" "make" "bat" "eza" "httpie" "zoxide" "git-delta" "ripgrep" "fd" "fzf" "jq" "tmux" "direnv" "git-lfs" "sqlite" "gh" "ffmpeg" "imagemagick" "" "")
            EXT_GROUPS=("Runtimes" "Runtimes" "Runtimes" "JS Tooling" "JS Tooling" "JS Tooling" "JS Tooling" "Runtimes" "Runtimes" "Runtimes" "Runtimes" "Compilers & build" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "Multimedia" "Multimedia" "Markdown" "Markdown")
            ;;
        ish)
            # iSH runs Alpine's apk packages. Keep the package-based tools;
            # most upstream binary installers (uv, Bun, pnpm, Deno, leaf, glow,
            # Antigravity, ...) do not support iSH. OpenCode is added separately
            # for the experimental ARM64 fork in ext_catalog_ai_tools.
            EXT_IDS=(python ruby node php build bat eza httpie zoxide rg fd fzf jq tmux direnv gitlfs sqlite gh ffmpeg imagemagick)
            EXT_NAMES=("Python" "Ruby" "Node.js" "PHP" "Build tools" "bat (cat with syntax)" "eza (ls replacement)" "HTTPie (HTTP client)" "zoxide (smarter cd)" "ripgrep" "fd" "fzf" "jq" "tmux" "direnv" "Git LFS" "SQLite" "GitHub CLI" "FFmpeg" "ImageMagick")
            EXT_DESCS=("Python 3 + pip + venv" "Ruby runtime" "Node.js + npm" "PHP 8.3 runtime" "gcc, make, headers" "Syntax-highlighted cat" "Modern ls with icons/git" "User-friendly curl/wget alternative" "Learns and jumps to frequent dirs" "Fast recursive grep" "Fast file finder" "Fuzzy finder" "JSON processor" "Terminal multiplexer" "Per-directory environment" "Large file support" "SQLite database" "GitHub CLI" "Audio/video conversion" "Image conversion")
            EXT_PKGS=("python3 py3-pip py3-virtualenv" "ruby" "nodejs npm" "php83" "build-base" "bat" "eza" "httpie" "zoxide" "ripgrep" "fd" "fzf" "jq" "tmux" "direnv" "git-lfs" "sqlite" "github-cli" "ffmpeg" "imagemagick")
            EXT_GROUPS=("Runtimes" "Runtimes" "Runtimes" "Runtimes" "Compilers & build" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "CLI & dev tools" "Multimedia" "Multimedia")
            # App Store iSH's x86_32 emulation is known to be unreliable with
            # Go and Rust toolchains; offer them on the aarch64 fork only.
            case "$ISH_ARCH" in
                aarch64|arm64)
                    EXT_IDS+=(go rust)
                    EXT_NAMES+=("Go" "Rust")
                    EXT_DESCS+=("Go toolchain" "rustc + cargo")
                    EXT_PKGS+=("go" "rust cargo")
                    EXT_GROUPS+=("Runtimes" "Runtimes")
                    ;;
            esac
            ;;
    esac

    ext_catalog_flutter
    ext_catalog_ai_tools
}

# Flutter ships as a git checkout rather than an OS package, so it is not part
# of the per-OS package catalogs. Native Termux lacks the Linux toolchain the
# SDK needs, hence Linux (including proot-distro) and macOS only.
ext_catalog_flutter() {
    if [[ "$ENV_NAME" == "linux" || "$ENV_NAME" == "mac" ]]; then
        EXT_IDS+=(flutter)
        EXT_NAMES+=("Flutter")
        EXT_DESCS+=("Flutter SDK + Dart")
        EXT_PKGS+=("")
        EXT_GROUPS+=("Mobile")
    fi
}

# Tools installed by their own upstream installer instead of an OS package.
# They still use empty EXT_PKGS entries so all catalog arrays stay aligned.
ext_catalog_ai_tools() {
    # Antigravity's upstream installer does not support iSH (and App Store iSH
    # is 32-bit x86).
    if [[ "$ENV_NAME" != "ish" ]]; then
        EXT_IDS+=(antigravity)
        EXT_NAMES+=("Antigravity CLI")
        EXT_DESCS+=("Google Antigravity coding agent")
        EXT_PKGS+=("")
        EXT_GROUPS+=("AI coding tools")
    fi

    # OpenCode works in proot-distro and experimentally on the aarch64 iSH
    # fork. App Store iSH is 32-bit x86 and cannot run the official binary.
    if [[ "$ENV_NAME" == "linux" ]]; then
        EXT_IDS+=(opencode)
        EXT_NAMES+=("OpenCode")
        EXT_DESCS+=("AI coding agent (proot-distro only)")
        EXT_PKGS+=("")
        EXT_GROUPS+=("AI coding tools")
    elif is_ish_arm64; then
        EXT_IDS+=(opencode)
        EXT_NAMES+=("OpenCode (experimental)")
        EXT_DESCS+=("AI coding agent (experimental, ARM64 iSH only)")
        EXT_PKGS+=("")
        EXT_GROUPS+=("AI coding tools")
    fi
}

# Markdown previewers are installed from upstream binaries, not OS packages:
# leaf ships an official installer, glow ships checksummed release archives.
# Termux uses its pkg for glow because upstream publishes no Android build.
ext_latest_release_tag() {
    local repo="$1" location=""
    if command -v curl >/dev/null 2>&1; then
        location="$(curl -fsSIL "https://github.com/$repo/releases/latest" 2>/dev/null \
            | sed -n 's|.*/releases/tag/\([^[:space:]]*\).*|\1|p' | tail -n 1)"
    elif command -v wget >/dev/null 2>&1; then
        location="$(wget -S --max-redirect=0 -O /dev/null "https://github.com/$repo/releases/latest" 2>&1 \
            | sed -n 's|.*/releases/tag/\([^[:space:]]*\).*|\1|p' | tail -n 1)"
    fi
    [[ -n "$location" ]] || return 1
    printf '%s\n' "$location"
}

ext_glow_asset() {
    local version="${1#v}" os arch
    case "$(uname -s)" in
        Darwin) os="Darwin" ;;
        Linux)  os="Linux" ;;
        *)      return 1 ;;
    esac
    case "$(uname -m)" in
        x86_64|amd64)  arch="x86_64" ;;
        arm64|aarch64) arch="arm64" ;;
        armv7l|armv6l) arch="arm" ;;
        i386|i686)     arch="i386" ;;
        *)             return 1 ;;
    esac
    printf 'glow_%s_%s_%s.tar.gz\n' "$version" "$os" "$arch"
}

install_leaf_ext() {
    header "Installing leaf (Markdown viewer)"

    if native_cmd_exists leaf; then
        info "leaf — $(green "already installed") ($(leaf --version 2>/dev/null || echo "installed"))"
        return 0
    fi

    info "Installing via the official leaf installer..."
    if ! http_get_pipe https://raw.githubusercontent.com/RivoLink/leaf/main/scripts/install.sh sh; then
        err "leaf installation failed."
        return 1
    fi

    export PATH="$HOME/.local/bin:$PATH"
    if native_cmd_exists leaf; then
        info "leaf installed: $(leaf --version 2>/dev/null || echo "leaf")"
        return 0
    fi
    warn "leaf was installed but is not on PATH yet."
    warn "Run $(bold "exec zsh") (or restart your shell) to pick up ~/.local/bin."
}

install_glow_ext() {
    header "Installing glow (Markdown renderer)"

    if native_cmd_exists glow; then
        info "glow — $(green "already installed") ($(glow --version 2>/dev/null | head -n1 || echo "installed"))"
        return 0
    fi

    if [[ "$ENV_NAME" == "termux" ]]; then
        info "Installing via pkg..."
        pkg_ensure glow
        if native_cmd_exists glow; then
            info "glow installed: $(glow --version 2>/dev/null | head -n1 || echo "glow")"
            return 0
        fi
        err "glow installation failed."
        return 1
    fi

    local tag asset base_url tmp_dir tmp_file tmp_sums expected actual glow_bin
    tag="$(ext_latest_release_tag charmbracelet/glow)" || {
        err "Could not resolve the latest glow release."
        return 1
    }
    asset="$(ext_glow_asset "$tag")" || {
        err "No glow release asset for $(uname -s) $(uname -m)."
        return 1
    }
    base_url="https://github.com/charmbracelet/glow/releases/download/$tag"

    tmp_dir="$(mktemp -d 2>/dev/null || mktemp -d -t shell-setup-glow)"
    tmp_file="$tmp_dir/$asset"
    tmp_sums="$tmp_dir/checksums.txt"

    info "Downloading glow $tag from GitHub..."
    if ! http_download "$base_url/$asset" "$tmp_file" \
        || ! http_download "$base_url/checksums.txt" "$tmp_sums"; then
        rm -rf "$tmp_dir"
        err "Could not download glow."
        return 1
    fi

    expected="$(awk -v asset="$asset" '$2 == asset { print $1; exit }' "$tmp_sums")"
    if [[ -z "$expected" ]]; then
        rm -rf "$tmp_dir"
        err "glow asset $asset is missing from checksums.txt."
        return 1
    fi

    if native_cmd_exists sha256sum; then
        actual="$(sha256sum "$tmp_file" | awk '{print $1}')"
    elif native_cmd_exists shasum; then
        actual="$(shasum -a 256 "$tmp_file" | awk '{print $1}')"
    else
        rm -rf "$tmp_dir"
        err "sha256sum or shasum is required to verify the glow download."
        return 1
    fi
    if [[ "$actual" != "$expected" ]]; then
        rm -rf "$tmp_dir"
        err "Checksum mismatch for $asset; glow was not installed."
        return 1
    fi

    if ! tar -xzf "$tmp_file" -C "$tmp_dir"; then
        rm -rf "$tmp_dir"
        err "Could not extract glow."
        return 1
    fi
    glow_bin="$(find "$tmp_dir" -type f -name glow -perm -0100 -print -quit)"
    if [[ -z "$glow_bin" ]]; then
        rm -rf "$tmp_dir"
        err "The glow archive contains no executable."
        return 1
    fi

    mkdir -p "$HOME/.local/bin"
    cp "$glow_bin" "$HOME/.local/bin/glow"
    chmod 755 "$HOME/.local/bin/glow"
    rm -rf "$tmp_dir"

    export PATH="$HOME/.local/bin:$PATH"
    info "glow installed: $(glow --version 2>/dev/null | head -n1 || echo "glow")"
}

install_uv_ext() {
    header "Installing uv (Astral)"

    if native_cmd_exists uv; then
        info "uv — $(green "already installed") ($(uv --version 2>/dev/null || echo "installed"))"
        return 0
    fi

    info "Installing via the official uv installer..."
    if ! http_get_pipe https://astral.sh/uv/install.sh sh; then
        err "uv installation failed."
        return 1
    fi

    export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
    if native_cmd_exists uv; then
        info "uv installed: $(uv --version 2>/dev/null || echo "uv")"
    else
        warn "uv was installed but not on PATH yet."
        warn "Run $(bold "exec zsh") (or restart your shell) to pick up ~/.local/bin."
    fi
}

install_bun_ext() {
    header "Installing Bun"

    if native_cmd_exists bun; then
        info "Bun — $(green "already installed") ($(bun --version 2>/dev/null || echo "installed"))"
        return 0
    fi

    info "Installing via the official Bun installer..."
    if ! http_get_pipe https://bun.sh/install bash; then
        err "Bun installation failed."
        return 1
    fi

    export PATH="$HOME/.bun/bin:$PATH"
    if native_cmd_exists bun; then
        info "Bun installed: $(bun --version 2>/dev/null || echo "bun")"
    else
        warn "Bun was installed to ~/.bun/bin but not on PATH yet."
        warn "Run $(bold "exec zsh") (or restart your shell) to pick up ~/.bun/bin."
    fi
}

install_pnpm_ext() {
    header "Installing pnpm"

    if native_cmd_exists pnpm; then
        info "pnpm — $(green "already installed") ($(pnpm --version 2>/dev/null || echo "installed"))"
        return 0
    fi

    if native_cmd_exists corepack; then
        info "Enabling pnpm via corepack..."
        corepack enable 2>/dev/null || true
        corepack prepare pnpm@latest --activate 2>/dev/null || true
    fi

    if native_cmd_exists pnpm; then
        info "pnpm installed: $(pnpm --version 2>/dev/null || echo "pnpm")"
        return 0
    fi

    info "Installing via official pnpm installer..."
    if ! http_get_pipe https://get.pnpm.io/install.sh sh -; then
        err "pnpm installation failed."
        return 1
    fi

    export PATH="$HOME/.local/share/pnpm:$PATH"
    if native_cmd_exists pnpm; then
        info "pnpm installed: $(pnpm --version 2>/dev/null || echo "pnpm")"
    else
        warn "pnpm installed but not on PATH yet. Run $(bold "exec zsh") (or restart your shell)."
    fi
}

install_deno_ext() {
    header "Installing Deno"

    if native_cmd_exists deno; then
        info "Deno — $(green "already installed") ($(deno --version 2>/dev/null | head -n1 || echo "installed"))"
        return 0
    fi

    info "Installing via the official Deno installer..."
    if ! http_get_pipe https://deno.land/install.sh sh; then
        err "Deno installation failed."
        return 1
    fi

    export PATH="$HOME/.deno/bin:$PATH"
    if native_cmd_exists deno; then
        info "Deno installed: $(deno --version 2>/dev/null | head -n1 || echo "deno")"
    else
        warn "Deno installed to ~/.deno/bin but not on PATH yet. Run $(bold "exec zsh") (or restart your shell)."
    fi
}

install_flutter_ext() {
    header "Installing Flutter"

    local flutter_dir="$HOME/flutter"
    local flutter_bin="$flutter_dir/bin/flutter"

    if native_cmd_exists flutter; then
        info "Flutter — $(green "already installed") ($(flutter --version 2>/dev/null | head -n1 || echo "installed"))"
        return 0
    fi

    if [[ -x "$flutter_bin" ]]; then
        export PATH="$flutter_dir/bin:$PATH"
        info "Flutter — $(green "already installed") ($("$flutter_bin" --version 2>/dev/null | head -n1 || echo "installed"))"
        return 0
    fi

    if [[ -d "$flutter_dir" ]]; then
        err "$flutter_dir already exists but is not a Flutter SDK."
        err "Move or remove it, then re-run this extension."
        return 1
    fi

    # The SDK is distributed as a git checkout, not an OS package.
    pkg_installed git || pkg_ensure git

    info "Cloning the Flutter stable channel → $flutter_dir"
    if ! git clone -b stable https://github.com/flutter/flutter.git "$flutter_dir"; then
        err "Flutter installation failed."
        return 1
    fi

    export PATH="$flutter_dir/bin:$PATH"

    # The first invocation downloads the Dart SDK and engine artifacts for this
    # platform, so it needs network access and can take a few minutes.
    info "Bootstrapping Flutter (downloads the Dart SDK on first run)..."
    if ! "$flutter_bin" --version; then
        err "Flutter bootstrap failed."
        return 1
    fi

    "$flutter_bin" config --no-analytics >/dev/null 2>&1 || true
    info "Flutter installed: $("$flutter_bin" --version 2>/dev/null | head -n1 || echo "flutter")"
}

# Best-effort removal of tools installed by their own upstream installers.
# Everything they write lives under $HOME, so no package manager is involved.
uninstall_uv_ext() {
    info "Removing uv..."
    rm -f "$HOME/.local/bin/uv" "$HOME/.local/bin/uvx"
    rm -rf "$HOME/.local/share/uv"
}

uninstall_bun_ext() {
    info "Removing Bun..."
    rm -rf "$HOME/.bun"
}

uninstall_pnpm_ext() {
    info "Removing pnpm..."
    if [[ -d "$HOME/.local/share/pnpm" ]]; then
        rm -rf "$HOME/.local/share/pnpm"
    elif native_cmd_exists corepack; then
        info "pnpm appears to be managed by corepack; disabling its shim..."
        corepack disable pnpm >/dev/null 2>&1 || warn "corepack disable pnpm failed."
    else
        warn "pnpm installation directory not found."
    fi
}

uninstall_deno_ext() {
    info "Removing Deno..."
    rm -rf "$HOME/.deno"
    rm -f "$HOME/.local/bin/deno"
}

uninstall_flutter_ext() {
    info "Removing Flutter..."
    rm -rf "$HOME/flutter"
}

uninstall_antigravity_ext() {
    info "Removing Antigravity CLI..."
    rm -f "$HOME/.local/bin/agy"
    rm -rf "$HOME/.antigravity" "$HOME/.antigravity-ide"
}

uninstall_opencode_ext() {
    info "Removing OpenCode..."
    rm -rf "$HOME/.opencode"
    rm -f "$HOME/.local/bin/opencode"
}

uninstall_leaf_ext() {
    info "Removing leaf..."
    rm -f "$HOME/.local/bin/leaf"
}

uninstall_glow_ext() {
    info "Removing glow..."
    if [[ "$ENV_NAME" == "termux" ]]; then
        pkg_uninstall glow
    else
        rm -f "$HOME/.local/bin/glow"
    fi
}

# Return the custom uninstaller function for an extension, or nothing.
ext_uninstaller_fn() {
    case "$1" in
        antigravity) echo "uninstall_antigravity_ext" ;;
        opencode)    echo "uninstall_opencode_ext" ;;
        uv)          echo "uninstall_uv_ext" ;;
        bun)         echo "uninstall_bun_ext" ;;
        pnpm)        echo "uninstall_pnpm_ext" ;;
        deno)        echo "uninstall_deno_ext" ;;
        flutter)     echo "uninstall_flutter_ext" ;;
        leaf)        echo "uninstall_leaf_ext" ;;
        glow)        echo "uninstall_glow_ext" ;;
        *)           echo "" ;;
    esac
}

# Return the custom installer function for an extension, or nothing.
ext_installer_fn() {
    case "$1" in
        antigravity) echo "install_antigravity_ext" ;;
        opencode)    echo "install_opencode_ext" ;;
        uv)          echo "install_uv_ext" ;;
        bun)         echo "install_bun_ext" ;;
        pnpm)        echo "install_pnpm_ext" ;;
        deno)        echo "install_deno_ext" ;;
        flutter)     echo "install_flutter_ext" ;;
        leaf)        echo "install_leaf_ext" ;;
        glow)        echo "install_glow_ext" ;;
        *)           echo "" ;;
    esac
}

# Executable that proves a custom extension is already installed.
ext_command() {
    case "$1" in
        antigravity) echo "agy" ;;
        opencode)    echo "opencode" ;;
        uv)          echo "uv" ;;
        bun)         echo "bun" ;;
        pnpm)        echo "pnpm" ;;
        deno)        echo "deno" ;;
        flutter)     echo "flutter" ;;
        leaf)        echo "leaf" ;;
        glow)        echo "glow" ;;
        *)           echo "" ;;
    esac
}

ext_index() {
    local id="$1" i
    for i in "${!EXT_IDS[@]}"; do
        if [[ "${EXT_IDS[$i]}" == "$id" ]]; then
            echo "$i"
            return 0
        fi
    done
    return 1
}

ext_installed() {
    local idx="$1" pkg cmd
    # OpenCode is unsupported outside proot-distro and the ARM64 iSH fork,
    # even if a binary happens to exist on PATH; don't advertise it there.
    if [[ "${EXT_IDS[$idx]}" == "opencode" ]] && ! opencode_supported; then
        return 1
    fi
    # Flutter installs into ~/flutter/bin, which may not be on PATH yet.
    if [[ "${EXT_IDS[$idx]}" == "flutter" && -x "$HOME/flutter/bin/flutter" ]]; then
        return 0
    fi
    cmd="$(ext_command "${EXT_IDS[$idx]}")"
    if [[ -n "$cmd" ]]; then
        native_cmd_exists "$cmd"
        return
    fi
    [[ -n "${EXT_PKGS[$idx]}" ]] || return 1
    for pkg in ${EXT_PKGS[$idx]}; do
        pkg_installed "$pkg" || return 1
    done
    return 0
}

# Install the persistent PATH module and make sure ~/.zshrc sources ~/.zsh/.
# Extension-only runs (--ext ...) do not call install_shell_configs, so tools
# installed into ~/.local/bin, ~/.bun/bin, etc. would otherwise vanish after
# `exec zsh`.
install_paths_module() {
    mkdir -p "$ZSH_DIR"
    if [[ -f "$REPO_DIR/zsh/paths.zsh" ]]; then
        install_repo_file "$REPO_DIR/zsh/paths.zsh" "$ZSH_DIR/paths.zsh"
    fi
    patch_zshrc
}

# ---------------------------------------------------------------------------
# 4c. Nerd Font (icon glyphs for eza and friends)
# ---------------------------------------------------------------------------
# Linux/macOS get the symbols-only font: it provides the icon glyphs as a
# fallback, so the terminal can keep using the user's current font. Termux can
# only load a single ~/.termux/font.ttf, so it gets a complete Nerd Font family.
NERD_FONT_SYMBOLS_URL="https://github.com/ryanoasis/nerd-fonts/releases/latest/download/NerdFontsSymbolsOnly.zip"
NERD_FONT_FULL_URL="https://github.com/ryanoasis/nerd-fonts/releases/latest/download/Inconsolata.zip"
NERD_FONT_FULL_FILE="InconsolataNerdFont-Regular.ttf"
NERD_FONT_FULL_NAME="Inconsolata Nerd Font"

# Download a URL to a file. Mirrors http_get's curl/wget fallback, including
# Termux's binaries which remain usable for downloads inside proot-distro.
http_download() {
    local url="$1" out="$2"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --retry 2 -o "$out" "$url"
    elif [[ -x /data/data/com.termux/files/usr/bin/curl ]]; then
        /data/data/com.termux/files/usr/bin/curl -fsSL --retry 2 -o "$out" "$url"
    elif command -v wget >/dev/null 2>&1; then
        wget -qO "$out" "$url"
    elif [[ -x /data/data/com.termux/files/usr/bin/wget ]]; then
        /data/data/com.termux/files/usr/bin/wget -qO "$out" "$url"
    else
        return 1
    fi
}

# Termux's real home when running inside proot-distro. The container's $HOME is
# separate, but the Android terminal renders fonts from the Termux home.
proot_termux_home() {
    local h="/data/data/com.termux/files/home"
    [[ -d "$h" ]] && printf '%s\n' "$h"
}

# Print the home whose .termux/font.ttf drives the terminal font, when the
# terminal is Termux (native Termux, or a proot guest running under Termux).
# Returns 1 for a desktop terminal, which uses fontconfig instead.
nerd_font_termux_home() {
    if [[ "$ENV_NAME" == "termux" ]]; then
        printf '%s\n' "$HOME"
        return 0
    fi
    if [[ "${IS_PROOT_DISTRO:-0}" -eq 1 ]]; then
        proot_termux_home
        return
    fi
    return 1
}

# True when a Nerd Font (or its symbols-only variant) is already available.
nerd_font_installed() {
    local termux_home=""
    termux_home="$(nerd_font_termux_home || true)"
    if [[ -n "$termux_home" ]]; then
        # grep keeps a plain (non-Nerd) font from being reported as one.
        if [[ -s "$termux_home/.termux/font.ttf" ]] \
            && grep -aqi 'nerd' "$termux_home/.termux/font.ttf" 2>/dev/null; then
            return 0
        fi
        return 1
    fi

    # In proot-distro the terminal is Termux's; without a reachable Termux home
    # the container's font directories cannot affect what the terminal renders.
    if [[ "${IS_PROOT_DISTRO:-0}" -eq 1 ]]; then
        return 1
    fi

    local listing="" f dir
    if native_cmd_exists fc-list; then
        listing="$(fc-list 2>/dev/null || true)"
    fi
    if [[ "$listing" == *NerdFont* || "$listing" == *"Nerd Font"* ]]; then
        return 0
    fi

    for dir in "$HOME/Library/Fonts" "$HOME/.local/share/fonts" "$HOME/.fonts"; do
        [[ -d "$dir" ]] || continue
        for f in "$dir"/*; do
            [[ -e "$f" ]] || continue
            case "${f##*/}" in
                *NerdFont*|*"Nerd Font"*) return 0 ;;
            esac
        done
    done
    return 1
}

install_nerd_font() {
    header "Nerd Font (icons)"

    if [[ "$ENV_NAME" == "ish" ]]; then
        warn "Nerd Font installation is not supported on iSH; choose a Nerd Font in the iSH app settings."
        return 0
    fi

    if nerd_font_installed; then
        info "A Nerd Font is already installed."
        return 0
    fi

    local unzip_cmd=""
    if native_cmd_exists unzip; then
        unzip_cmd="$(command -v unzip)"
    else
        info "Installing unzip (needed to extract the font archive)..."
        if ! pkg_ensure unzip; then
            err "unzip is required to install the Nerd Font."
            return 1
        fi
        unzip_cmd="$(command -v unzip)"
    fi
    if [[ -z "$unzip_cmd" ]]; then
        err "unzip is required to install the Nerd Font."
        return 1
    fi

    local tmp_dir tmp_zip
    tmp_dir="$(mktemp -d 2>/dev/null || mktemp -d -t shell-setup-font)"
    tmp_zip="$tmp_dir/nerd-font.zip"

    local termux_home=""
    termux_home="$(nerd_font_termux_home || true)"

    local url="$NERD_FONT_SYMBOLS_URL"
    [[ -n "$termux_home" ]] && url="$NERD_FONT_FULL_URL"

    info "Downloading the Nerd Font from GitHub..."
    if ! http_download "$url" "$tmp_zip"; then
        rm -rf "$tmp_dir"
        err "Could not download the Nerd Font."
        return 1
    fi

    if [[ -n "$termux_home" ]]; then
        local font_file="$tmp_dir/$NERD_FONT_FULL_FILE"
        if ! "$unzip_cmd" -o -q "$tmp_zip" "$NERD_FONT_FULL_FILE" -d "$tmp_dir" \
            || [[ ! -s "$font_file" ]]; then
            rm -rf "$tmp_dir"
            err "Could not extract $NERD_FONT_FULL_FILE from the archive."
            return 1
        fi

        local font_dst="$termux_home/.termux/font.ttf"
        mkdir -p "$termux_home/.termux"
        if [[ -f "$font_dst" ]]; then
            local bak="$font_dst.bak.$(date +%Y%m%d%H%M%S)"
            if cp -p "$font_dst" "$bak"; then
                info "Kept your previous Termux font as $(bold "$bak")"
            else
                rm -rf "$tmp_dir"
                err "Could not back up $font_dst; leaving it untouched."
                return 1
            fi
        fi

        if ! cp "$font_file" "$font_dst"; then
            rm -rf "$tmp_dir"
            err "Could not install $font_dst."
            return 1
        fi
        rm -rf "$tmp_dir"

        # Inside proot the Termux helper is an Android binary; run it anyway
        # when present and let the user fall back to reopening Termux.
        if native_cmd_exists termux-reload-settings; then
            termux-reload-settings >/dev/null 2>&1 || true
        elif [[ -x /data/data/com.termux/files/usr/bin/termux-reload-settings ]]; then
            /data/data/com.termux/files/usr/bin/termux-reload-settings >/dev/null 2>&1 || true
        fi

        if [[ "${IS_PROOT_DISTRO:-0}" -eq 1 ]]; then
            info "Installed $(bold "$NERD_FONT_FULL_NAME") as Termux's ~/.termux/font.ttf"
            info "Run $(bold "termux-reload-settings") in Termux (or reopen Termux) to load it."
        else
            info "Installed $(bold "$NERD_FONT_FULL_NAME") as ~/.termux/font.ttf"
            info "Reopen Termux if the icons do not appear immediately."
        fi
        return 0
    fi

    local font_dir conf_dir=""
    if [[ "$ENV_NAME" == "mac" ]]; then
        font_dir="$HOME/Library/Fonts"
    else
        font_dir="$HOME/.local/share/fonts"
        conf_dir="$HOME/.config/fontconfig/conf.d"
    fi
    mkdir -p "$font_dir"

    if ! "$unzip_cmd" -o -q "$tmp_zip" "SymbolsNerdFont*.ttf" -d "$font_dir"; then
        rm -rf "$tmp_dir"
        err "Could not extract the Nerd Font symbols."
        return 1
    fi

    # The symbols archive ships a fontconfig rule that makes "Symbols Nerd
    # Font" the preferred fallback for common terminal fonts. Without it, some
    # terminals keep drawing boxes even though the glyphs are installed.
    if [[ -n "$conf_dir" ]]; then
        mkdir -p "$conf_dir"
        "$unzip_cmd" -o -q "$tmp_zip" "10-nerd-font-symbols.conf" -d "$conf_dir" \
            >/dev/null 2>&1 || true
    fi
    rm -rf "$tmp_dir"

    # Linux terminals resolve missing glyphs through fontconfig, so a cache
    # rebuild makes the icons available immediately.
    if [[ "$ENV_NAME" == "linux" ]]; then
        if native_cmd_exists fc-cache; then
            fc-cache -f "$font_dir" >/dev/null 2>&1 || true
        else
            warn "fontconfig is missing; install it (fontconfig) if icons still show as boxes."
        fi
    fi
    info "Installed Nerd Font symbol glyphs into $(bold "$font_dir")"
    info "Restart your terminal if the icons do not appear immediately."
    return 0
}

# Offer the font when eza is installed. A Nerd Font is a soft dependency: eza
# works without it, but --icons renders boxes for every file type.
maybe_install_nerd_font() {
    # iSH renders text with a font chosen in the iOS app settings; there is no
    # fontconfig/terminal font directory the installer can populate.
    if [[ "$ENV_NAME" == "ish" ]]; then
        info "Skipping Nerd Font setup on iSH (fonts are selected in the iSH app settings)."
        return 0
    fi

    if nerd_font_installed; then
        info "Nerd Font detected — eza icons will render."
        return 0
    fi

    local termux_home=""
    termux_home="$(nerd_font_termux_home || true)"

    # Inside proot-distro the terminal still belongs to Termux, so the font is
    # installed into the Termux home (the side the terminal actually reads).
    # If that home is not reachable, point at the native setup instead.
    if [[ "${IS_PROOT_DISTRO:-0}" -eq 1 && -z "$termux_home" ]]; then
        info "eza icons are drawn by your Termux terminal, not the proot container."
        info "Run Option 5 (eza) from Termux itself to install the Nerd Font there."
        return 0
    fi

    if ! assume_yes; then
        local size="3 MB"
        [[ -n "$termux_home" ]] && size="8 MB"
        if ! confirm "  Install a Nerd Font (~$size download) so eza's icons render?" y; then
            info "Skipped the Nerd Font; eza icons will show as boxes."
            info "Re-run this installer and accept the prompt (or use --yes) to add one."
            return 0
        fi
    fi

    install_nerd_font || warn "Nerd Font installation did not complete."
    return 0
}

configure_extension_post() {
    local id="$1"
    # Ensure common bin dirs are on PATH
    export PATH="$HOME/.local/bin:$HOME/.opencode/bin:$HOME/.bun/bin:$HOME/.cargo/bin:$HOME/.local/share/pnpm:$HOME/flutter/bin:$PATH"
    mkdir -p "$HOME/.local/bin" "$HOME/.opencode/bin" 2>/dev/null || true

    case "$id" in
        git-delta)
            if native_cmd_exists delta; then
                info "Configuring git-delta as the pager..."
                git config --global core.pager delta 2>/dev/null || true
                git config --global interactive.diffFilter "delta --color-only" 2>/dev/null || true
                git config --global delta.navigate true 2>/dev/null || true
                git config --global delta.line-numbers true 2>/dev/null || true
                git config --global delta.side-by-side false 2>/dev/null || true
                git config --global merge.conflictstyle diff3 2>/dev/null || true
                git config --global diff.colorMoved default 2>/dev/null || true
            fi
            ;;
        php)
            ensure_ish_php_cli
            ;;
        zoxide)
            if native_cmd_exists zoxide; then
                info "zoxide installed. Add 'eval \"\$(zoxide init zsh)\"' to your shell config (already handled in this setup if using provided zshrc)."
            fi
            ;;
        fzf)
            if native_cmd_exists fzf; then
                info "fzf installed. Keybindings/completions can be set up via shell config."
            fi
            ;;
        eza)
            if native_cmd_exists eza; then
                info "eza installed. You can use 'eza' as a modern 'ls' replacement."
            fi
            maybe_install_nerd_font
            ;;
        bat)
            if native_cmd_exists bat || native_cmd_exists batcat; then
                if ! native_cmd_exists bat && native_cmd_exists batcat; then
                    ln -sf "$(command -v batcat)" "$HOME/.local/bin/bat" 2>/dev/null || ln -sf "$(command -v batcat)" /usr/local/bin/bat 2>/dev/null || true
                fi
                info "bat installed. Use 'bat' for syntax-highlighted cat output."
            fi
            ;;
        direnv)
            if native_cmd_exists direnv; then
                info "direnv installed. Add 'eval \"\$(direnv hook zsh)\"' to your shell config."
            fi
            ;;
        gh)
            if native_cmd_exists gh; then
                info "GitHub CLI installed. Run 'gh auth login' to authenticate."
            fi
            ;;
        opencode)
            if native_cmd_exists opencode || [ -x "$HOME/.opencode/bin/opencode" ]; then
                export PATH="$HOME/.opencode/bin:$PATH"
                info "OpenCode installed and PATH updated for this session."
                if is_ish_arm64; then
                    info "OpenCode on iSH is experimental and can run out of memory or crash iSH on exit; see iSH/README.md."
                fi
            fi
            ;;
        antigravity)
            if native_cmd_exists agy; then
                export PATH="$HOME/.local/bin:$PATH"
                info "Antigravity CLI installed and PATH updated for this session."
            fi
            ;;
        uv)
            export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
            ;;
        bun)
            export PATH="$HOME/.bun/bin:$PATH"
            ;;
        pnpm)
            export PATH="$HOME/.local/share/pnpm:$PATH"
            ;;
        deno)
            export PATH="$HOME/.deno/bin:$PATH"
            ;;
        flutter)
            export PATH="$HOME/flutter/bin:$PATH"
            ;;
        leaf)
            export PATH="$HOME/.local/bin:$PATH"
            if native_cmd_exists leaf; then
                info "leaf installed. Try $(bold "leaf README.md") for an interactive preview."
            fi
            ;;
        glow)
            if native_cmd_exists glow; then
                info "glow installed. Try $(bold "glow README.md") to render Markdown."
            fi
            ;;
        *)
            ;;
    esac
}

install_ext_ids() {
    local id idx pkg fn
    install_paths_module
    for id in "$@"; do
        if ! idx="$(ext_index "$id")"; then
            warn "Unknown extension: $id"
            continue
        fi

        fn="$(ext_installer_fn "$id")"
        if [[ -n "$fn" ]]; then
            if ! "$fn"; then
                return 1
            fi
            configure_extension_post "$id"
            continue
        fi

        if ext_installed "$idx"; then
            info "${EXT_NAMES[$idx]} — $(green "already installed")"
            configure_extension_post "$id"
            continue
        fi

        header "Extension: ${EXT_NAMES[$idx]}"
        for pkg in ${EXT_PKGS[$idx]}; do
            pkg_ensure "$pkg"
        done
        configure_extension_post "$id"
    done
}

# Reduce the catalog to installed extensions for the uninstall picker.
# Returns 1 when nothing in the catalog is installed.
ext_filter_installed() {
    local i
    local -a ids=() names=() descs=() pkgs=() groups=()

    for i in "${!EXT_IDS[@]}"; do
        if ext_installed "$i"; then
            ids+=("${EXT_IDS[$i]}")
            names+=("${EXT_NAMES[$i]}")
            descs+=("${EXT_DESCS[$i]}")
            pkgs+=("${EXT_PKGS[$i]}")
            groups+=("${EXT_GROUPS[$i]}")
        fi
    done

    (( ${#ids[@]} > 0 )) || return 1

    EXT_IDS=("${ids[@]}")
    EXT_NAMES=("${names[@]}")
    EXT_DESCS=("${descs[@]}")
    EXT_PKGS=("${pkgs[@]}")
    EXT_GROUPS=("${groups[@]}")
    return 0
}

uninstall_ext_id() {
    local id="$1" idx pkg fn failed=0

    if ! idx="$(ext_index "$id")"; then
        warn "Unknown extension: $id"
        return 1
    fi

    fn="$(ext_uninstaller_fn "$id")"
    if [[ -n "$fn" ]]; then
        "$fn"
        return
    fi

    for pkg in ${EXT_PKGS[$idx]}; do
        info "Removing package: $(bold "$pkg")"
        pkg_uninstall "$pkg" || failed=1
    done
    if [[ "$failed" -eq 0 && "$ENV_NAME" == "ish" && "$id" == "php" && -L "$HOME/.local/bin/php" ]] \
        && [[ "$(readlink "$HOME/.local/bin/php" 2>/dev/null || true)" == *php83* ]]; then
        rm -f "$HOME/.local/bin/php"
    fi
    return "$failed"
}

uninstall_ext_ids() {
    local id idx rc=0
    for id in "$@"; do
        if ! idx="$(ext_index "$id")"; then
            warn "Unknown extension: $id"
            rc=1
            continue
        fi
        if ! ext_installed "$idx"; then
            warn "${EXT_NAMES[$idx]} — $(yellow "not installed")"
            continue
        fi
        uninstall_ext_id "$id" || rc=1
    done
    return "$rc"
}

uninstall_extensions_menu() {
    header "Uninstall Extensions"

    ext_catalog
    if ! ext_filter_installed; then
        info "No extensions from this catalog are installed."
        return 0
    fi

    local i
    for i in "${!EXT_IDS[@]}"; do
        EXT_SELECTED[$i]=0
        EXT_INSTALLED[$i]=1
    done

    EXT_ACTION="uninstall"
    if [[ -t 0 && -t 1 ]]; then
        if ! ext_select_tui; then
            info "Skipping uninstall."
            return 0
        fi
    else
        if ! ext_select_prompt; then
            info "Skipping uninstall."
            return 0
        fi
    fi

    local -a chosen=()
    for i in "${!EXT_IDS[@]}"; do
        [[ "${EXT_SELECTED[$i]}" -eq 1 ]] && chosen+=("${EXT_IDS[$i]}")
    done

    if [[ ${#chosen[@]} -eq 0 ]]; then
        info "Nothing selected."
        return 0
    fi

    echo
    info "Selected for removal: $(bold "${chosen[*]}")"
    warn "Packages are removed with the system package manager; configuration and caches may remain."
    if ! confirm "  Uninstall ${#chosen[@]} extension(s)?" n; then
        info "Cancelled."
        return 0
    fi

    if ! uninstall_ext_ids "${chosen[@]}"; then
        warn "Some removals did not complete; review the messages above."
    fi
}

# ---------------------------------------------------------------------------
# Extension picker
# ---------------------------------------------------------------------------
# Interactive multi-select TUI, modeled on the clean-up scripts:
#   ↑/↓ or j/k move · Space toggle · a all/none · i invert · Enter install/remove · q skip
# When stdin/stdout is not a terminal (pipes, CI, `</dev/null`) it falls back to
# a numbered prompt so automation keeps working.
ext_tui_cleanup() {
    printf '\033[?25h'
    printf '\033[?1049l'
    stty echo 2>/dev/null || true
}

ext_selected_count() {
    local i count=0
    for i in "${!EXT_IDS[@]}"; do
        [[ "${EXT_SELECTED[$i]:-0}" -eq 1 ]] && count=$((count + 1))
    done
    echo "$count"
}

ext_draw_tui() {
    local lines max_rows i start end last_group mark state count group out prev_group

    lines="$(tput lines 2>/dev/null || echo 24)"
    max_rows=$((lines - 16))
    (( max_rows < 4 )) && max_rows=4
    (( max_rows > ${#EXT_IDS[@]} )) && max_rows=${#EXT_IDS[@]}

    if (( EXT_CUR < EXT_SCROLL )); then
        EXT_SCROLL=$EXT_CUR
    elif (( EXT_CUR >= EXT_SCROLL + max_rows )); then
        EXT_SCROLL=$((EXT_CUR - max_rows + 1))
    fi
    local lines max_rows i start end last_group mark state count group out prev_group

    lines="$(tput lines 2>/dev/null || echo 24)"
    max_rows=$((lines - 16))
    (( max_rows < 4 )) && max_rows=4
    (( max_rows > ${#EXT_IDS[@]} )) && max_rows=${#EXT_IDS[@]}

    if (( EXT_CUR < EXT_SCROLL )); then
        EXT_SCROLL=$EXT_CUR
    elif (( EXT_CUR >= EXT_SCROLL + max_rows )); then
        EXT_SCROLL=$((EXT_CUR - max_rows + 1))
    fi

    out=""
    local action="${EXT_ACTION:-install}"
    local title="Shell-Setup Extensions" verb="install"
    if [[ "$action" == "uninstall" ]]; then
        title="Shell-Setup Uninstall"
        verb="uninstall"
    fi
    out+=$'\033[H'
    out+=$'\033[2K'"  $(bold "$title")"$'\n'
    out+=$'\033[2K'"  $(dim "Space toggles selections, Enter ${verb}s the selected tools.")"$'\n'
    out+=$'\033[2K\n'

    start=$EXT_SCROLL
    end=$((EXT_SCROLL + max_rows - 1))
    (( end >= ${#EXT_IDS[@]} )) && end=$(( ${#EXT_IDS[@]} - 1 ))

    last_group=""
    for ((i = start; i <= end; i++)); do
        group="${EXT_GROUPS[$i]:-}"
        if (( i == start )); then
            # Bash 3.2 (macOS /bin/bash) has no negative array subscripts, so
            # index -1 would abort here when the list is scrolled to the top.
            prev_group=""
            (( start > 0 )) && prev_group="${EXT_GROUPS[$((start - 1))]:-}"
            if [[ -n "$group" && "$group" != "$prev_group" ]]; then
                last_group="$group"
                out+=$'\033[2K'"      $(bold "$group")"$'\n'
            else
                last_group="$group"
            fi
        else
            if [[ -n "$group" && "$group" != "$last_group" ]]; then
                last_group="$group"
                out+=$'\033[2K'"      $(bold "$group")"$'\n'
            fi
        fi

        mark="[ ]"
        [[ "${EXT_SELECTED[$i]:-0}" -eq 1 ]] && mark="$(green "[x]")"

        state=""
        [[ "${EXT_INSTALLED[$i]:-0}" -eq 1 ]] && state=" $(green "[installed]")"

        if (( i == EXT_CUR )); then
            out+=$'\033[2K'"  $(cyan "❯") $mark $(printf '%-14s' "${EXT_NAMES[$i]:-}") $(dim "${EXT_DESCS[$i]:-}")$state"$'\n'
        else
            out+=$'\033[2K'"    $mark $(printf '%-14s' "${EXT_NAMES[$i]:-}") $(dim "${EXT_DESCS[$i]:-}")$state"$'\n'
        fi
    done

    out+=$'\033[2K\n'
    count="$(ext_selected_count)"
    out+=$'\033[2K'"  $(bold "$count") selected"
    if (( ${#EXT_IDS[@]} > max_rows )); then
        out+="   $(dim "[$((EXT_SCROLL + 1))-$((end + 1)) of ${#EXT_IDS[@]}]")"
    fi
    out+=$'\n'
    out+=$'\033[2K'"  $(dim "↑/↓ move · Space toggle · a all/none · i invert · Enter $verb · q/Esc skip")"$'\n'
    out+=$'\033[J'

    printf '%s' "$out"
}

# Returns 0 when the user confirmed, 1 when they cancelled or hit EOF.
ext_select_tui() {
    local key c1 c2 i any rc=0
    # Bash 3.2 (macOS /bin/bash) only accepts whole-second read timeouts.
    local esc_timeout=1
    (( BASH_VERSINFO[0] >= 4 )) && esc_timeout=0.05

    stty -echo 2>/dev/null || true
    printf '\033[?1049h'
    printf '\033[?25l'
    ext_draw_tui
    trap 'ext_tui_cleanup; exit 130' INT TERM

    while :; do
        if ! IFS= read -rsn1 key 2>/dev/null; then
            break
        fi
        [[ -z "$key" ]] && break

        if [[ "$key" == $'\033' ]]; then
            read -rsn1 -t "$esc_timeout" c1 2>/dev/null || c1=""
            if [[ "$c1" == "[" || "$c1" == "O" ]]; then
                read -rsn1 -t "$esc_timeout" c2 2>/dev/null || c2=""
                key="$key$c1$c2"
            elif [[ -n "$c1" ]]; then
                key="$key$c1"
            fi
        fi

        case "$key" in
            $'\033[A'|$'\033OA'|k|K)
                EXT_CUR=$((EXT_CUR - 1))
                (( EXT_CUR < 0 )) && EXT_CUR=$(( ${#EXT_IDS[@]} - 1 ))
                ext_draw_tui
                ;;
            $'\033[B'|$'\033OB'|j|J)
                EXT_CUR=$((EXT_CUR + 1))
                (( EXT_CUR >= ${#EXT_IDS[@]} )) && EXT_CUR=0
                ext_draw_tui
                ;;
            ' ')
                if [[ "${EXT_SELECTED[$EXT_CUR]:-0}" -eq 1 ]]; then
                    EXT_SELECTED[$EXT_CUR]=0
                else
                    EXT_SELECTED[$EXT_CUR]=1
                fi
                ext_draw_tui
                ;;
            a|A)
                # Select all when anything is unselected, otherwise clear all.
                any=0
                for i in "${!EXT_IDS[@]}"; do
                    [[ "${EXT_SELECTED[$i]:-0}" -eq 0 ]] && any=1
                done
                for i in "${!EXT_IDS[@]}"; do
                    EXT_SELECTED[$i]=$any
                done
                ext_draw_tui
                ;;
            i|I)
                for i in "${!EXT_IDS[@]}"; do
                    if [[ "${EXT_SELECTED[$i]:-0}" -eq 1 ]]; then
                        EXT_SELECTED[$i]=0
                    else
                        EXT_SELECTED[$i]=1
                    fi
                done
                ext_draw_tui
                ;;
            q|Q|$'\033')
                rc=1
                break
                ;;
            ''|$'\n'|$'\r')
                break
                ;;
        esac
    done

    ext_tui_cleanup
    trap - INT TERM
    return "$rc"
}

# Line-based picker used when stdin/stdout is not a terminal.
ext_select_prompt() {
    echo "  Select what to ${EXT_ACTION:-install} (space-separated numbers, 'a' for all, 'n' to skip):"
    echo

    local last_group="" i state
    for i in "${!EXT_IDS[@]}"; do
        if [[ "${EXT_GROUPS[$i]:-}" != "$last_group" ]]; then
            last_group="${EXT_GROUPS[$i]:-}"
            echo "  $(bold "$last_group")"
        fi
        state=""
        [[ "${EXT_INSTALLED[$i]:-0}" -eq 1 ]] && state=" $(green "[installed]")"
        printf "    %2d) %-14s — %s%s\n" "$((i + 1))" "${EXT_NAMES[$i]:-}" "${EXT_DESCS[$i]:-}" "$state"
    done
    echo

    local selection rc=0
    read_line_or_cancel "  Choose (q/Esc to cancel): " selection || rc=$?
    if (( rc != 0 )) || [[ -z "$selection" ]]; then
        return 1
    fi
    if [[ "$selection" == [nN] ]]; then
        return 1
    fi

    if [[ "$selection" == [aA] ]]; then
        for i in "${!EXT_IDS[@]}"; do
            EXT_SELECTED[$i]=1
        done
        return 0
    fi

    local s
    for s in $selection; do
        if [[ ! "$s" =~ ^[0-9]+$ ]]; then
            warn "Ignoring invalid choice: $s"
            continue
        fi
        if ((s >= 1 && s <= ${#EXT_IDS[@]})); then
            EXT_SELECTED[$((s - 1))]=1
        else
            warn "Ignoring out-of-range choice: $s"
        fi
    done
    return 0
}

install_extensions_menu() {
    header "Extensions"

    ext_catalog

    # Cache installed state once: drawing must not shell out to dpkg per keypress.
    local i
    for i in "${!EXT_IDS[@]}"; do
        EXT_SELECTED[$i]=0
        if ext_installed "$i"; then
            EXT_INSTALLED[$i]=1
        else
            EXT_INSTALLED[$i]=0
        fi
    done

    if [[ -t 0 && -t 1 ]]; then
        if ! ext_select_tui; then
            info "Skipping extensions."
            return 0
        fi
    else
        if ! ext_select_prompt; then
            info "Skipping extensions."
            return 0
        fi
    fi

    local -a chosen=()
    for i in "${!EXT_IDS[@]}"; do
        [[ "${EXT_SELECTED[$i]}" -eq 1 ]] && chosen+=("${EXT_IDS[$i]}")
    done

    if [[ ${#chosen[@]} -eq 0 ]]; then
        info "Nothing selected."
        return 0
    fi

    echo
    info "Selected: $(bold "${chosen[*]}")"

    install_ext_ids "${chosen[@]}"
}

# Backward-compatible entry point used by --extensions.
install_extensions() {
    install_extensions_menu
}

# ---------------------------------------------------------------------------
# 4b. Proot-distro setup (Termux only, Option 4)
# ---------------------------------------------------------------------------
proot_distro_rootfs() {
    local name="$1"
    local prefix="${PREFIX:-/data/data/com.termux/files/usr}"
    local base=""

    for base in \
        "$prefix/var/lib/proot-distro/containers/$name/rootfs" \
        "$prefix/var/lib/proot-distro/installed-rootfs/$name" \
        "$prefix/var/lib/proot-distro/installed-rootfs/$name/rootfs"; do
        if [[ -d "$base" ]]; then
            printf '%s\n' "$base"
            return 0
        fi
    done

    return 1
}

select_proot_distro() {
    local choice="" rc=0
    local ubuntu_state="" debian_state=""
    proot_distro_rootfs ubuntu >/dev/null 2>&1 && ubuntu_state=" $(green "[installed]")"
    proot_distro_rootfs debian >/dev/null 2>&1 && debian_state=" $(green "[installed]")"

    echo "  Choose a Linux distribution:"
    echo
    echo "    1) Ubuntu — recommended${ubuntu_state}"
    echo "    2) Debian${debian_state}"
    echo "    q) Cancel (or press Esc)"
    echo

    while :; do
        read_line_or_cancel "  Choose [1/2/q, Esc]: " choice || rc=$?
        case "$rc" in
            1|2)
                info "Cancelled."
                return 1
                ;;
        esac

        case "$choice" in
            1|ubuntu|Ubuntu|UBUNTU)
                PROOT_DISTRO="ubuntu"
                return 0
                ;;
            2|debian|Debian|DEBIAN)
                PROOT_DISTRO="debian"
                return 0
                ;;
            "")
                ;;
            *)
                warn "Invalid choice: $choice"
                ;;
        esac
    done
}

run_install_inside_proot() {
    local distro="$1"
    local local_install="$REPO_DIR/install.sh"
    local quoted_install="" install_cmd=""
    local url="https://raw.githubusercontent.com/Qiupi3/Shell-Setup/main/install.sh"

    # Prefer the local checkout when it is visible in the container; otherwise
    # fall back to the published installer. Termux home is bind-mounted into
    # proot-distro, so a cloned repo usually keeps the same absolute path.
    if [[ -f "$local_install" ]]; then
        printf -v quoted_install '%q' "$local_install"
        install_cmd="if [ -f $quoted_install ]; then bash $quoted_install --shell; else curl -fsSL $url | bash -s -- --shell; fi"
    else
        install_cmd="curl -fsSL $url | bash -s -- --shell"
    fi

    proot-distro login "$distro" -- /bin/bash -lc "$install_cmd"
}

proot_distro_setup() {
    local requested="${1:-}"

    header "Proot-distro Setup"

    if [[ "$ENV_NAME" != "termux" ]]; then
        if [[ "$IS_PROOT_DISTRO" -eq 1 ]]; then
            warn "You are already inside a proot-distro container."
        elif [[ "$ENV_NAME" == "ish" ]]; then
            warn "Proot-distro is not available on iSH; it is only supported in Termux on Android."
        else
            warn "This option is only available in Termux on Android."
        fi
        return 0
    fi

    if ! cmd_exists proot-distro; then
        info "Installing proot-distro..."
        pkg_ensure proot-distro || {
            err "Failed to install proot-distro."
            return 1
        }
    fi

    PROOT_DISTRO=""
    if [[ -n "$requested" ]]; then
        case "$requested" in
            ubuntu|debian)
                PROOT_DISTRO="$requested"
                ;;
            *)
                err "Unsupported distribution: $requested (choose ubuntu or debian)."
                return 1
                ;;
        esac
    else
        select_proot_distro || return 0
    fi

    SKIP_FINAL_HINTS=1

    if proot_distro_rootfs "$PROOT_DISTRO" >/dev/null 2>&1; then
        info "$PROOT_DISTRO is already installed."
    else
        info "Installing $PROOT_DISTRO (this may take a while)..."
        if ! proot-distro install "$PROOT_DISTRO"; then
            err "Failed to install $PROOT_DISTRO."
            return 1
        fi
    fi

    echo
    info "Starting $(bold "$PROOT_DISTRO") and installing Option 1 (Shell environment)..."
    if run_install_inside_proot "$PROOT_DISTRO"; then
        info "$(green "Option 1 finished inside $PROOT_DISTRO.")"
        info "Re-enter anytime with: $(bold "proot-distro login $PROOT_DISTRO")"
    else
        warn "Setup inside $PROOT_DISTRO ended without completing."
        warn "Re-run it with: $(bold "proot-distro login $PROOT_DISTRO")"
        return 1
    fi
}

# ---------------------------------------------------------------------------
# 5. Unified Git Aliases & Submodule Shortcuts
# ---------------------------------------------------------------------------
setup_git_aliases() {
    header "Unified Git Aliases & Submodule Shortcuts"

    local dest="$ZSH_DIR/git-aliases.zsh"
    local src="$REPO_DIR/zsh/git-aliases.zsh"

    mkdir -p "$ZSH_DIR"

    if [[ ! -f "$src" ]]; then
        warn "git-aliases.zsh not found in the repository."
        return 0
    fi

    # Detects an existing copy and asks before patching it (backup kept).
    install_repo_file "$src" "$dest"

    # Clean up legacy separate git-submodule.zsh if it exists
    rm -f "$ZSH_DIR/git-submodule.zsh"
}

# Backward compatibility alias for setup_git_submodule_aliases
setup_git_submodule_aliases() {
    info "Note: Git submodule aliases are now integrated into git-aliases.zsh."
    setup_git_aliases "$@"
}

# ---------------------------------------------------------------------------
# 5b. Git Account Customizer
# ---------------------------------------------------------------------------
setup_git_accounts() {
    header "Git Multi-Account Setup"

    local custom_script="$HOME/.zsh/customizeGit.sh"
    if [[ ! -f "$custom_script" ]]; then
        custom_script="$REPO_DIR/zsh/customizeGit.sh"
    fi

    if [[ -f "$custom_script" ]]; then
        bash "$custom_script"
    else
        warn "customizeGit.sh not found. Run Option 3 (Git accounts & SSH) first."
    fi
}

# ---------------------------------------------------------------------------
# 6. SSH Key & Git Signing Setup
# ---------------------------------------------------------------------------
# Files are installed by install_ssh_files(); this function only runs the
# interactive helper, which now starts with an audit of existing keys.
setup_ssh() {
    header "SSH Key & Git Signing Setup"

    install_ssh_files

    if confirm "  Run the interactive SSH key setup now?" y; then
        run_ssh_setup
    else
        info "Skipped SSH key generation."
        info "You can run it anytime with: $(bold "bash ~/.ssh/setup.sh")"
    fi
}

# ---------------------------------------------------------------------------
# Interactive Menu
# ---------------------------------------------------------------------------
interactive_menu() {
    while :; do
        header "Shell-Setup Installer ($ENV_NAME)"

        echo "  What would you like to set up?"
        echo
        echo "    1) Shell environment   — Zsh, aliases, plugins, ~/.zshrc"
        echo "    2) Neovim editor       — config, EDITOR/VISUAL, git core.editor"
        echo "    3) Git accounts & SSH  — accounts, SSH keys, clone wrappers"
        if [[ "$ENV_NAME" == "ish" ]]; then
            echo "    4) Proot-distro        — unavailable on iSH (Termux only)"
        else
            echo "    4) Proot-distro        — Termux only: install Ubuntu/Debian + Option 1"
        fi
        echo "    5) Extensions          — multi-select languages and CLI tools"
        echo "    6) Uninstall           — remove installed extensions"
        echo "    7) Everything          — run 1 → 2 → 3 → 5"
        echo "    q) Quit (or press Esc)"
        echo

        local choice="" rc=0
        read_line_or_cancel "  Choose [1-7/q, Esc]: " choice || rc=$?
        if (( rc != 0 )); then
            echo "  Exiting."
            exit 0
        fi

        case "$choice" in
            1)
                SHELL_OFFER_NVIM=1
                install_shell
                return
                ;;
            2)
                install_nvim
                return
                ;;
            3)
                install_git_ssh
                return
                ;;
            4)
                proot_distro_setup
                return
                ;;
            5)
                install_extensions_menu
                return
                ;;
            6)
                uninstall_extensions_menu
                return
                ;;
            7)
                SHELL_OFFER_NVIM=0
                install_shell
                install_nvim
                install_git_ssh
                install_extensions_menu
                return
                ;;
            q|Q)
                echo "  Exiting."
                exit 0
                ;;
            "")
                ;;
            *)
                err "Invalid choice: $choice"
                ;;
        esac
    done
}

# ---------------------------------------------------------------------------
# Usage Help
# ---------------------------------------------------------------------------
show_help() {
    cat <<EOF
$(bold "Shell-Setup Universal Installer")

Usage: ./install.sh [OPTIONS]
       curl -fsSL https://raw.githubusercontent.com/Qiupi3/Shell-Setup/main/install.sh | bash

Modules:
  --shell         Option 1 — Zsh, aliases, git aliases, plugin, ~/.zshrc
  --nvim          Option 2 — Neovim config, EDITOR/VISUAL, core.editor
  --git           Option 3 — Git accounts, SSH key audit/setup, wrappers
  --proot [DISTRO] Option 4 — install proot-distro (Linux) and run Option 1
                  inside it. DISTRO: ubuntu or debian (Termux only).
  --ext [LIST]    Option 5 — multi-select picker, or comma-separated ids
                  (e.g. --ext python,node,antigravity)
                  Mobile: flutter (Linux/macOS)
                  Markdown: leaf, glow
                  AI tools: antigravity (agy), opencode (proot-distro;
                  experimental on the ARM64 iSH fork)
  --uninstall     Option 6 — pick installed extensions to remove
  --all           Options 1 + 2 + 3
  --everything    Options 1 + 2 + 3 + 5
  --yes, -y       Auto-accept prompts that patch existing config files
                  (same as SHELL_SETUP_ASSUME_YES=1)

Extension picker keys (Option 5 / --ext, and Option 6 uninstall):
  ↑/↓ or j/k move · Space toggle · a all/none · i invert · Enter install/remove · q/Esc skip
  (pipes and </dev/null fall back to a numbered prompt)

Legacy options (still supported):
  --modules       Copy shell configs only (no packages, no default-shell change)
  --essentials    Install the union of module dependencies + recommended tools
  --zsh           Install zsh and set it as the default shell
  --ssh           Alias for --git
  --gitconfig     Only write ~/.gitconfig and allowed_signers
  --git-accounts  Only run customizeGit.sh
  --git-aliases   Install or update unified git aliases (alias: --submodules)
  --extensions    Alias for --ext (interactive)
  --node          Install Node.js
  --php           Install PHP
  --antigravity   Install Antigravity CLI
  --help, -h      Show this help message

When run without arguments, launches the interactive menu.

Recommended CLI tools (tree, which, man, less, curl, wget, unzip, file) are
optional: Option 1 lists what breaks without them and defaults to "no".

Existing files are never overwritten silently: new files are installed,
identical files are reported as up to date, and files that differ from this
checkout show a diff preview and are patched only after confirmation, keeping a
<file>.bak.<timestamp> backup of your copy. Prompts default to "yes" for
setup-owned files and to "no" for ~/.ssh/config (personal host entries).
Non-interactive runs keep your files; use --yes (or set
SHELL_SETUP_ASSUME_YES=1) to accept the patches automatically.

Supported environments:
  • Termux (Android)
  • macOS (Homebrew)
  • Linux — Debian / Ubuntu (apt), including proot-distro containers
  • iSH — Alpine on iOS (apk; x86_32 App Store build or aarch64 fork)

On iSH, Option 4 (proot-distro) is unavailable, Nerd Fonts are managed by the
iSH app, and extensions are limited to Alpine apk packages, plus experimental
OpenCode on the aarch64 iSH fork. On a fresh iSH (ash only), save this script
and run it with sh; it installs bash via apk.
EOF
}

# ---------------------------------------------------------------------------
# Main Entrypoint
# ---------------------------------------------------------------------------
main() {
    detect_env

    # Pre-scan for --yes so it applies no matter where it appears on the
    # command line (action flags run immediately when they are parsed).
    local arg
    for arg in "$@"; do
        if [[ "$arg" == "--yes" || "$arg" == "-y" ]]; then
            ASSUME_YES=1
        fi
    done

    # Make the environment's own binaries win. In proot-distro, Termux's
    # bind-mounted tools are only a fallback: its ssh/ssh-keygen resolve
    # ~/.ssh through the Android home, not $HOME, so they must never shadow
    # the guest's openssh-client.
    if [[ "$IS_PROOT_DISTRO" -eq 1 ]]; then
        if [[ -d /data/data/com.termux/files/usr/bin ]]; then
            export PATH="$PATH:/data/data/com.termux/files/usr/bin:/data/data/com.termux/files/usr/sbin"
        fi
    elif [[ -d /data/data/com.termux/files/usr/bin ]]; then
        export PATH="/data/data/com.termux/files/usr/bin:/data/data/com.termux/files/usr/sbin:$PATH"
    fi
    export PATH="$HOME/.local/bin:$HOME/.opencode/bin:$HOME/.bun/bin:$HOME/.cargo/bin:$HOME/.deno/bin:$HOME/.local/share/pnpm:$HOME/flutter/bin:$PATH"
    mkdir -p "$HOME/.local/bin" "$HOME/.opencode/bin" 2>/dev/null || true

    if [[ $# -eq 0 ]]; then
        interactive_menu
    else
        while [[ $# -gt 0 ]]; do
            case "$1" in
                --shell)
                    SHELL_OFFER_NVIM=1
                    install_shell
                    shift
                    ;;
                --nvim)
                    install_nvim
                    shift
                    ;;
                --git)
                    install_git_ssh
                    shift
                    ;;
                --proot)
                    shift
                    local proot_distro=""
                    if [[ $# -gt 0 && "$1" != -* ]]; then
                        proot_distro="$1"
                        shift
                    fi
                    proot_distro_setup "$proot_distro"
                    ;;
                --ext)
                    shift
                    if [[ $# -gt 0 && "$1" != -* ]]; then
                        local ext_list
                        ext_list="$(echo "$1" | tr ',' ' ')"
                        ext_catalog
                        # shellcheck disable=SC2086
                        install_ext_ids $ext_list
                        shift
                    else
                        install_extensions_menu
                    fi
                    ;;
                --uninstall)
                    uninstall_extensions_menu
                    shift
                    ;;
                --yes|-y)
                    ASSUME_YES=1
                    shift
                    ;;
                --all)
                    SHELL_OFFER_NVIM=0
                    install_shell
                    install_nvim
                    install_git_ssh
                    shift
                    ;;
                --everything)
                    SHELL_OFFER_NVIM=0
                    install_shell
                    install_nvim
                    install_git_ssh
                    install_extensions_menu
                    shift
                    ;;
                --modules)
                    install_shell_configs
                    shift
                    ;;
                --essentials)
                    install_essentials
                    shift
                    ;;
                --zsh)
                    install_zsh
                    shift
                    ;;
                --ssh)
                    install_git_ssh
                    shift
                    ;;
                --gitconfig)
                    setup_gitconfig
                    shift
                    ;;
                --git-accounts)
                    setup_git_accounts
                    sync_allowed_signers
                    patch_zshrc
                    shift
                    ;;
                --git-aliases|--submodules)
                    setup_git_aliases
                    patch_zshrc
                    shift
                    ;;
                --extensions)
                    install_extensions_menu
                    shift
                    ;;
                --node)
                    install_node
                    shift
                    ;;
                --php)
                    install_php
                    shift
                    ;;
                --antigravity)
                    install_antigravity
                    shift
                    ;;
                --help|-h)
                    show_help
                    exit 0
                    ;;
                *)
                    err "Unknown option: $1"
                    show_help
                    exit 1
                    ;;
            esac
        done
    fi

    echo
    info "$(green "Done!")"
    if [[ "${SKIP_FINAL_HINTS:-0}" -eq 1 ]]; then
        return 0
    fi
    if native_cmd_exists zsh; then
        info "Load the new configuration now: $(bold "exec zsh")"
        info "or restart your terminal. $(dim "(Do not run 'source ~/.zshrc' from bash.)")"
    else
        info "Restart your terminal to load the new configuration."
    fi
}

main "$@"
