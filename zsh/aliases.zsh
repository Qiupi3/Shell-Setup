# General Aliases
alias grep='grep --color=auto'

# Go up through folder shortcut
alias ..='cd ..'
alias u='cd ..'
alias uu='cd ../..'
alias uuu='cd ../../..'
alias uuuu='cd ../../../..'
# Back to Android Project's root from app code
alias androot='cd ../../../../../../../..'

alias clist='ls -FGlAhp' # complete list
alias ll='ls -l' # list file with detailed attributes (permissions, owner, size, date)
alias la='ls -a' # list all file (including hidden)
alias lla='ls -la'
alias lao='ls -a1' # list all file in one column (1 row each)
alias lc='ls -1 | wc -l' # count number of file
alias lca='ls -a1 | wc -l' # count number of file (including hidden)

# Colorized 'ls' (plain 'ls' stays uncolored)
if ls --version 2>/dev/null | grep -q 'GNU coreutils'; then
    alias lsg='ls --color=auto' # GNU coreutils (Linux, Termux)
elif ls -G /dev/null >/dev/null 2>&1; then
    alias lsg='ls -G' # BSD/macOS
elif ls --color=auto /dev/null >/dev/null 2>&1; then
    alias lsg='ls --color=auto' # BusyBox/Alpine (iSH)
else
    alias lsg='ls'
fi

# eza shortcuts (classic ls/ll/la/tr* aliases remain untouched)
alias e='eza --icons=auto --group-directories-first'

alias e1='e -1'                        # one per line

alias ea='e -a'                        # hidden files
alias eaa='e -aa'                      # hidden files + . and ..
alias eag='e -a --git'
alias eaag='e -aa --git'

alias ec='e --code'                    # VS Code hyperlinks (eza 0.23.5+)

alias edr='e -D'                       # directories only
alias efl='e -f'                       # files only

alias eg='e --git'                     # git status column
alias egr='e --git-repos'              # git repo roots/status
alias egsn='e --git-repos-no-status'   # git repo roots, faster

alias el='e -l'                        # long
alias ela='e -la'                      # long + hidden
alias elaa='e -laa'                    # long + hidden + . and ..
alias elg='e -l --git'
alias elag='e -la --git'
alias elaag='e -laa --git'
alias elam='e -la --sort=modified'             # modified, oldest first
alias elamr='e -la --sort=modified --reverse'  # modified, newest first
alias elas='e -la --sort=size'                 # size, smallest first
alias elasr='e -la --sort=size --reverse'      # size, largest first
alias elats='e -la --total-size'               # real directory sizes (can be slow)

# time styles
alias eld='e -l --time-style=default'
alias elad='e -la --time-style=default'
alias eli='e -l --time-style=iso'
alias elai='e -la --time-style=iso'
alias ell='e -l --time-style=long-iso'
alias elal='e -la --time-style=long-iso'
alias elr='e -l --time-style=relative'
alias elar='e -la --time-style=relative'
alias elagr='e -la --git --time-style=relative'
alias elaagr='e -laa --git --time-style=relative'

alias elv='e -L'                       # depth limit; pass number, e.g. elv 2

alias er='e -R'                        # recurse (flat)
alias era='e -R -a'
alias erl='e -R -l'
alias erla='e -R -la'
alias erlg='e -R -l --git'
alias erlag='e -R -la --git'

alias et='e -T'                        # tree
alias eta='e -T -a'
alias etl='e -T -l'
alias etla='e -T -la'
alias etlg='e -T -l --git'
alias etlag='e -T -la --git'
alias etgi='e -T -L 2 --git-ignore'    # shallow tree, skip .gitignore'd paths

alias trd='tree -d' # list directory in tree view
alias tra='tree -a' # list all file in tree view
alias trin='tree -I "node_modules|.git|cache|vendor"' # list file excluding node_modules, .git, cache, and vendor folders
alias train='tree -a -I "node_modules|.git|cache|vendor"'
alias trdain='tree -da -I "node_modules|.git|cache|vendor"'
alias trda='tree -da'
alias trdl='tree -d -L' # list directory with level depth in tree view
alias trdal='tree -da -L'
alias trview="tree -a -L 2 -h -I 'node_modules|.git|cache'"
alias trp='tree -P' # match pattern

# SSH Setup Helper
alias ssh-setup='bash ~/.ssh/setup.sh'
alias setup-ssh='bash ~/.ssh/setup.sh'

# Git Account Customizer Helper
alias git-accounts='bash ~/.zsh/customizeGit.sh'
alias custom-git='bash ~/.zsh/customizeGit.sh'

# OpenCode
alias opc='opencode'
