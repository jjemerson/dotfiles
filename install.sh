#!/usr/bin/env bash
# Bootstrap: git + curl/wget + bash  ->  the whole terminal setup.
#
#   git clone <this repo> ~/repos/dotfiles && ~/repos/dotfiles/install.sh
#
# Options:
#   --try [--dir DIR] [-- CMD...]
#             build the setup in a throwaway home folder (default ~/.cache/dotfiles-try)
#             and open a shell there. Your real dotfiles are not touched. With CMD,
#             run that inside the trial instead of a shell.
#   --check   install pixi + chezmoi if needed, then only SHOW what would change
#   --uninstall [--yes]
#             put back everything the setup changed (same as: dotfiles uninstall)
#   anything else is passed to `chezmoi init`, e.g.
#   --promptString "Git user name=Your Name" --promptString "Git email=you@example.com" \
#   --promptBool "Graphical desktop (installs fonts)=false"
#
# Needs no root. Safe to re-run.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

say()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
die()  { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

check=false try=false uninstall=false try_dir="" args=() cmd=()
while [ $# -gt 0 ]; do
  case "$1" in
    --check) check=true ;;
    --try) try=true ;;
    --dir) try_dir="${2:?--dir needs a folder}"; shift ;;
    --uninstall) uninstall=true ;;
    --) shift; cmd=("$@"); break ;;
    *) args+=("$1") ;;
  esac
  shift
done

if $uninstall; then
  [ -x "$HOME/.local/bin/dotfiles" ] || die "the setup isn't installed for $(id -un) (no ~/.local/bin/dotfiles)"
  exec "$HOME/.local/bin/dotfiles" uninstall ${args[@]+"${args[@]}"}
fi

# Trial: the same install, with HOME pointed at a throwaway folder.
if $try; then
  real_home="$HOME"
  dir="${try_dir:-${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles-try}"
  mkdir -p "$dir/.config/dotfiles" && dir="$(cd "$dir" && pwd)"
  # Skip what's large or reaches outside the folder: Miniforge, Homebrew, iTerm2.
  [ -f "$dir/.config/dotfiles/local.yaml" ] || cat > "$dir/.config/dotfiles/local.yaml" <<'EOF'
# Trial-mode settings (install.sh --try). Delete this folder to remove the trial.
conda:
  install: false
macos:
  homebrew_formulas: []
  homebrew_casks: []
  iterm2_profile: false
EOF
  name="$(git config --global user.name 2>/dev/null || echo 'Trial User')"
  email="$(git config --global user.email 2>/dev/null || echo 'trial@example.com')"
  # Drop your real tool folders from PATH so the trial only uses its own copies.
  trial_path="$(printf '%s' "$PATH" | tr ':' '\n' | grep -vxF -e "$real_home/.pixi/bin" -e "$real_home/.local/bin" | paste -sd: -)"
  run() { env -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_STATE_HOME -u XDG_CACHE_HOME -u PIXI_HOME \
            HOME="$dir" PATH="$trial_path" DOTFILES_TRY="$dir" "$@"; }
  say "Trial: building the setup in $dir"
  run "$REPO/install.sh" --promptString "Git user name=$name" --promptString "Git email=$email" \
    --promptBool "Graphical desktop (installs fonts)=false" ${args[@]+"${args[@]}"}
  cd "$dir"
  if [ ${#cmd[@]} -gt 0 ]; then
    run bash -lic '"$@"' trial "${cmd[@]}"
    exit
  fi
  say "Trial shell. Your real home folder is unchanged; here ~ means $dir"
  echo "    Your files are still at $real_home. Type 'exit' to leave."
  echo "    Remove the trial with: rm -rf '$dir'"
  run bash --login || true
  say "Left the trial. Remove it with: rm -rf '$dir'"
  exit 0
fi

export PIXI_HOME="${PIXI_HOME:-$HOME/.pixi}"
export PATH="$HOME/.local/bin:$PIXI_HOME/bin:$PATH"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles"
RECORD="$STATE/installed"

case "$(uname -s)" in Darwin|Linux) ;; *) die "unsupported OS: $(uname -s) (macOS and Linux only)" ;; esac
have git || die "git is required"
if have curl; then fetch() { curl -fsSL "$1"; }
elif have wget; then fetch() { wget -qO- "$1"; }
else die "curl or wget is required"; fi

# 0. First run: note which tool folders don't exist yet, so `dotfiles uninstall`
#    can remove exactly those (and nothing that was already here).
record() { mkdir -p "$STATE"; grep -qxF "$1 $2" "$RECORD" 2>/dev/null || printf '%s %s\n' "$1" "$2" >> "$RECORD"; }
if [ ! -f "$RECORD" ]; then
  mkdir -p "$STATE" && : > "$RECORD"
  for p in "$PIXI_HOME" "$HOME/.cache/rattler" "$HOME/Library/Caches/rattler" \
           "$HOME/.config/chezmoi" "$HOME/.cache/chezmoi" "$HOME/.local/share/chezmoi" \
           "$HOME/.local/share/nvim" "$HOME/.local/state/nvim" "$HOME/.cache/nvim" "$HOME/.npm" \
           "$HOME/.cache/bat" "$HOME/Library/Caches/bat" "$HOME/.cache/starship" \
           "$HOME/.conda" "$HOME/.cache/conda" "$HOME/.cache/mamba" "$HOME/.mamba" "$HOME/.cache/fontconfig"; do
    [ -e "$p" ] || record path "$p"
  done
fi

# 1. pixi: installs everything else into your home directory, no root needed.
if [ ! -x "$PIXI_HOME/bin/pixi" ]; then
  say "Installing pixi into $PIXI_HOME"
  fetch https://pixi.sh/install.sh | PIXI_NO_PATH_UPDATE=1 bash >/dev/null
fi

# 2. chezmoi: applies the configs in this repo.
if ! have chezmoi; then
  say "Installing chezmoi"
  [ -d "$PIXI_HOME/envs/chezmoi" ] || record pixi-tool chezmoi
  pixi global install chezmoi >/dev/null || pixi global install chezmoi >/dev/null \
    || die "could not install chezmoi (network problem?). Re-run install.sh to retry."
fi

# 3. Configs, tools and everything else.
cd "$HOME"
chezmoi init --source "$REPO" ${args[@]+"${args[@]}"}
if $check; then
  say "Preview: what would change (nothing is modified)"
  chezmoi diff --no-pager
  exit 0
fi

# Keep a copy of every existing file chezmoi is about to replace (for uninstall).
prep="$(mktemp)"
chezmoi cat "$HOME/.local/bin/dotfiles" > "$prep" && bash "$prep" prepare
rm -f "$prep"

say "Applying configs from $REPO"
chezmoi apply

touch "$STATE/last-update"

[ -n "${DOTFILES_TRY:-}" ] && exit 0
say "Done. Open a new terminal (or run: exec bash -l)."
echo "    dotfiles check      # what's installed / missing"
echo "    dotfiles update     # update everything later"
echo "    dotfiles uninstall  # put everything back the way it was"
