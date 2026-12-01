#!/usr/bin/env bash
# Bootstrap: git + curl/wget + bash  ->  the whole terminal setup.
#
#   git clone <this repo> ~/repos/dotfiles && ~/repos/dotfiles/install.sh
#
# Options:
#   --check   install pixi + chezmoi if needed, then only SHOW what would change
#   anything else is passed to `chezmoi init`, e.g.
#   --promptString "Git user name=Your Name" --promptString "Git email=you@example.com" \
#   --promptBool "Graphical desktop (installs fonts)=false"
#
# Needs no root. Safe to re-run.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export PIXI_HOME="${PIXI_HOME:-$HOME/.pixi}"
export PATH="$HOME/.local/bin:$PIXI_HOME/bin:$PATH"

say()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
die()  { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

check=false
args=()
for a in "$@"; do
  case "$a" in --check) check=true ;; *) args+=("$a") ;; esac
done

case "$(uname -s)" in Darwin|Linux) ;; *) die "unsupported OS: $(uname -s) (macOS and Linux only)" ;; esac
have git || die "git is required"
if have curl; then fetch() { curl -fsSL "$1"; }
elif have wget; then fetch() { wget -qO- "$1"; }
else die "curl or wget is required"; fi

# 1. pixi: installs everything else into your home directory, no root needed.
if [ ! -x "$PIXI_HOME/bin/pixi" ]; then
  say "Installing pixi into $PIXI_HOME"
  fetch https://pixi.sh/install.sh | PIXI_NO_PATH_UPDATE=1 bash >/dev/null
fi

# 2. chezmoi: applies the configs in this repo.
if ! have chezmoi; then
  say "Installing chezmoi"
  pixi global install chezmoi >/dev/null || pixi global install chezmoi >/dev/null \
    || die "could not install chezmoi (network problem?). Re-run install.sh to retry."
fi

# 3. Configs, tools and everything else.
cd "$HOME"
if $check; then
  say "Preview: what would change (nothing is modified)"
  chezmoi init --source "$REPO" ${args[@]+"${args[@]}"}
  chezmoi diff --no-pager
  exit 0
fi

say "Applying configs from $REPO"
chezmoi init --source "$REPO" --apply ${args[@]+"${args[@]}"}

mkdir -p "${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles"
touch "${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/last-update"

say "Done. Open a new terminal (or run: exec bash -l)."
echo "    dotfiles check    # what's installed / missing"
echo "    dotfiles update   # update everything later"
