# =============================================================================
# iSH (Alpine on iOS) Non-Git Configurations & Aliases (Base)
# Sourced via ~/.zsh/base.zsh
# =============================================================================

# iSH normally runs as root; keep sudo support for variants that provide it.
_apk_root() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@"
    else
        "$@"
    fi
}

# Package management convenience shortcuts (Alpine apk).
# No update/upgrade shortcut here: iSH manages /etc/apk/repositories itself,
# and upgrading packages is left to the user's explicit apk commands.
apkin() { _apk_root apk add "$@"; }
apkrm() { _apk_root apk del "$@"; }
apkse() { apk search "$@"; }
apkls() { apk info -v; }

# Alpine uses BusyBox ls, which lacks the GNU/BSD -G option used by the
# generic aliases. Keep a colorized alias only when BusyBox supports it.
if ls --color=auto /dev/null >/dev/null 2>&1; then
    alias lsg='ls --color=auto'
else
    alias lsg='ls'
fi
alias clist='ls -FlAhp'
