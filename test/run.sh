#!/usr/bin/env bash
# Test the setup in fresh Linux containers, as an ordinary user WITHOUT sudo.
#   test/run.sh                 # all distros
#   test/run.sh ubuntu fedora   # some
#   PLATFORM=linux/amd64 test/run.sh ubuntu   # Intel instead of the host's arch
# Needs docker (on a Mac: brew install colima docker && colima start).
set -uo pipefail
cd "$(dirname "$0")/.."

declare -A IMAGE=(
  [ubuntu]=ubuntu:24.04 [debian]=debian:12 [fedora]=fedora:latest
  [arch]=archlinux:latest [rocky]=rockylinux:9
)
# Only what install.sh requires (git, curl, bash), plus tar/xz/gcc a real system usually has.
declare -A PREP=(
  [ubuntu]="apt-get update -qq && apt-get install -y -qq git curl ca-certificates xz-utils gcc >/dev/null"
  [debian]="apt-get update -qq && apt-get install -y -qq git curl ca-certificates xz-utils gcc >/dev/null"
  [fedora]="dnf install -y -q git-core xz gcc findutils util-linux diffutils >/dev/null"
  [arch]="pacman -Sy --noconfirm --quiet --disable-sandbox git xz gcc diffutils >/dev/null"
  [rocky]="dnf install -y -q git-core xz gcc findutils util-linux diffutils >/dev/null"
)
distros=("$@"); [ ${#distros[@]} -eq 0 ] && distros=(ubuntu debian fedora arch rocky)

# Lists the home folder (minus the repo and shell history), to compare before/after.
SNAP='snap() { (cd ~ && find . -path ./repos -prune -o -print | grep -vE "_history$|lesshst$" | sort); }'

# Setup, as the test user: trial mode first (must leave the real home alone),
# then a real install over a pre-existing ~/.gitconfig (uninstall must restore it).
read -r -d '' SETUP <<'EOF'
set -e
mkdir -p ~/repos && cp -a /src ~/repos/dotfiles && rm -rf ~/repos/dotfiles/test/logs
git -C ~/repos/dotfiles add -A && git -C ~/repos/dotfiles -c user.name=t -c user.email=t@t commit -qm snapshot

echo "--- try"
notrial() { grep -vxE '\./\.cache(/dotfiles-try(/.*)?)?' || true; }
snap | notrial > /tmp/home0.list
if ~/repos/dotfiles/install.sh --try -- sh -c '
     [ "$HOME" = "$DOTFILES_TRY" ] && [ "$(command -v bat)" = "$HOME/.pixi/bin/bat" ] &&
     command -v starship && case "$LESSOPEN" in *bat*) ;; *) exit 1 ;; esac' >/tmp/try.log 2>&1
then echo "  PASS try mode: trial has the setup"
else echo "  FAIL try mode: trial has the setup"; tail -20 /tmp/try.log; fi
snap | notrial > /tmp/home1.list
if diff /tmp/home0.list /tmp/home1.list; then echo "  PASS try mode: real home untouched"
else echo "  FAIL try mode: real home untouched"; fi
rm -rf ~/.cache/dotfiles-try; rmdir ~/.cache 2>/dev/null || true

echo "--- install"
printf "[user]\n\tname = Pre Existing\n" > ~/.gitconfig
cp ~/.gitconfig /tmp/gitconfig.orig; cp ~/.bashrc /tmp/bashrc.orig
snap > /tmp/before.list
# A test environment file, to exercise envs/ handling.
printf "name: demo\nchannels: [conda-forge]\ndependencies: [python=3.12]\n" > ~/repos/dotfiles/envs/demo.yml
~/repos/dotfiles/install.sh --promptString "Git user name=Tester" --promptString "Git email=test@example.com" \
  --promptBool "Graphical desktop (installs fonts)=true"
EOF

# The checks run as the test user after install.sh, in a fresh login shell.
read -r -d '' VERIFY <<'EOF'
set -u
fail=0
t() { if eval "$2" >/dev/null 2>&1; then echo "  PASS $1"; else echo "  FAIL $1"; fail=1; fi; }
t "no sudo available"          '! sudo -n true'
for c in bat fzf starship nvim less gh tmux htop rsync node chezmoi dotfiles conda mamba; do
  t "$c on PATH" "command -v $c"
done
t "bat from pixi"              '[ "$(command -v bat)" = "$HOME/.pixi/bin/bat" ]'
t "LESSOPEN uses bat"          '[[ "$LESSOPEN" == *bat* ]]'
t "LESS has --no-edit-warn"    '[[ "$LESS" == *no-edit-warn* ]]'
t "less pipes through bat"     'printf "x = 1\n" > /tmp/t.py && less -F /tmp/t.py | grep -q "t.py"'
t "starship prompt active"     '[[ "$PROMPT_COMMAND" == *starship* ]]'
t "vi mode on"                 '[[ $SHELLOPTS == *vi* ]]'
t "fzf key binding loaded"     'bind -X | grep -q fzf'
t "bat theme Catppuccin"       'bat --list-themes | grep -q "Catppuccin Mocha"'
t "git identity set"           '[ "$(git config user.email)" = test@example.com ]'
t "conda base python"          'python -c "import sys; print(sys.prefix)" | grep -q miniforge3'
t "condarc channels"           'conda config --show channels | grep -q bioconda'
t "conda env from envs/"       'conda env list | grep -q "^demo "'
t "bashrc has 1 dotfiles block" '[ "$(grep -c ">>> dotfiles >>>" ~/.bashrc)" = 1 ]'
t "bashrc keeps conda block"   'grep -q "conda initialize" ~/.bashrc'
t "nvim plugins installed"     '[ -d ~/.local/share/nvim/lazy/catppuccin ]'
t "dotfiles check passes"      'dotfiles check'
t "re-apply changes nothing"   '[ -z "$(chezmoi status)" ]'
t "dotfiles update --envs"     'dotfiles update --envs >/tmp/update.log 2>&1'
t "demo env rebuilt, no temp"  'conda env list | grep -q "^demo " && ! conda env list | grep -q __dotfiles_new'
t "removed tool uninstalled"   'sed -i "/^  htop:/d" ~/repos/dotfiles/home/.chezmoidata/settings.yaml && chezmoi apply && ! command -v htop'
# Uninstall: everything back as it was before install.sh.
t "uninstall runs"             'dotfiles uninstall --yes >/tmp/uninstall.log 2>&1'
t "gitconfig restored"         'cmp ~/.gitconfig /tmp/gitconfig.orig'
t "bashrc restored"            'cmp ~/.bashrc /tmp/bashrc.orig'
t "pixi, miniforge removed"    '[ ! -e ~/.pixi ] && [ ! -e ~/miniforge3 ]'
t "home matches pre-install"   'diff /tmp/before.list <(snap)'
echo "--- update output"; grep -v "✓" /tmp/update.log
echo "--- uninstall output"; cat /tmp/uninstall.log
if [ $fail != 0 ]; then
  echo "--- debug: chezmoi status"; chezmoi status
  echo "--- debug: dotfiles check"; dotfiles check
  echo "--- debug: repo changes"; git -C ~/repos/dotfiles status --short; git -C ~/repos/dotfiles diff | head -20
  echo "--- debug: LESSOPEN=$LESSOPEN LESS=$LESS"
  echo "--- debug: home after uninstall vs before"; diff /tmp/before.list <(snap)
  echo "--- debug: bashrc"; diff /tmp/bashrc.orig ~/.bashrc
fi
exit $fail
EOF

overall=0
for d in "${distros[@]}"; do
  echo "=== $d (${IMAGE[$d]})"
  log="test/logs/$d.log"; mkdir -p test/logs
  plat="${PLATFORM:-}"
  # Arch only publishes Intel images; on Apple Silicon they run under Rosetta.
  [ "$d" = arch ] && [ -z "$plat" ] && plat=linux/amd64
  # Public DNS: colima's forwarder drops lookups under pixi's burst of parallel downloads.
  docker run --rm ${plat:+--platform "$plat"} --dns 1.1.1.1 --dns 8.8.8.8 -v "$PWD:/src:ro" \
    -e SETUP="$SNAP"$'\n'"$SETUP" -e VERIFY="$SNAP"$'\n'"$VERIFY" "${IMAGE[$d]}" bash -c '
      set -e
      '"${PREP[$d]}"'
      useradd -m -s /bin/bash tester
      printf "%s\n" "$SETUP" > /tmp/setup.sh; printf "%s\n" "$VERIFY" > /tmp/verify.sh
      su - tester -c "bash /tmp/setup.sh"
      echo "--- verify"
      su - tester -c "bash -lic \"source /tmp/verify.sh\""
    ' >"$log" 2>&1
  rc=$?
  grep -q '^  FAIL' "$log" && rc=1
  grep -E '^\s+(PASS|FAIL)|error|✗|^--- debug' "$log" | grep -v 'PASS' | head -30
  [ $rc -ne 0 ] && sed -n '/^--- debug/,$p' "$log" | grep -v '✓' | head -40
  if [ $rc -eq 0 ]; then echo "  -> OK ($(grep -c PASS "$log") checks passed)"; else echo "  -> FAILED (see $log)"; overall=1; fi
done
exit $overall
