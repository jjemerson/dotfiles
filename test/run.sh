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
  [fedora]="dnf install -y -q git-core xz gcc findutils util-linux >/dev/null"
  [arch]="pacman -Sy --noconfirm --quiet --disable-sandbox git xz gcc >/dev/null"
  [rocky]="dnf install -y -q git-core xz gcc findutils util-linux >/dev/null"
)
distros=("$@"); [ ${#distros[@]} -eq 0 ] && distros=(ubuntu debian fedora arch rocky)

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
echo "--- update output"; grep -v "✓" /tmp/update.log
if [ $fail != 0 ]; then
  echo "--- debug: chezmoi status"; chezmoi status
  echo "--- debug: dotfiles check"; dotfiles check
  echo "--- debug: repo changes"; git -C ~/repos/dotfiles status --short; git -C ~/repos/dotfiles diff | head -20
  echo "--- debug: LESSOPEN=$LESSOPEN LESS=$LESS"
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
    -e VERIFY="$VERIFY" "${IMAGE[$d]}" bash -c "
      set -e
      ${PREP[$d]}
      useradd -m -s /bin/bash tester
      su - tester -c '
        set -e
        mkdir -p ~/repos && cp -a /src ~/repos/dotfiles && rm -rf ~/repos/dotfiles/test/logs
        git -C ~/repos/dotfiles add -A && git -C ~/repos/dotfiles -c user.name=t -c user.email=t@t commit -qm snapshot
        # A test environment file, to exercise envs/ handling.
        printf \"name: demo\nchannels: [conda-forge]\ndependencies: [python=3.12]\n\" > ~/repos/dotfiles/envs/demo.yml
        ~/repos/dotfiles/install.sh --promptString \"Git user name=Tester\" --promptString \"Git email=test@example.com\" --promptBool \"Graphical desktop (installs fonts)=true\"
      '
      echo '--- verify'
      printf '%s\n' \"\$VERIFY\" > /tmp/verify.sh
      su - tester -c 'bash -lic \"source /tmp/verify.sh\"'
    " >"$log" 2>&1
  rc=$?
  grep -E '^\s+(PASS|FAIL)|error|✗|^--- debug' "$log" | grep -v 'PASS' | head -30
  [ $rc -ne 0 ] && sed -n '/^--- debug/,$p' "$log" | grep -v '✓' | head -40
  if [ $rc -eq 0 ]; then echo "  -> OK ($(grep -c PASS "$log") checks passed)"; else echo "  -> FAILED (see $log)"; overall=1; fi
done
exit $overall
