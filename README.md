# dotfiles

My terminal setup for macOS and Linux, rebuildable on any machine with **git, curl (or wget) and bash**, with or without root:

- **Prompt:** [Starship](https://starship.rs) powerline prompt in Catppuccin colors, with Nerd Font icons
- **Pager:** `less` runs every file through [bat](https://github.com/sharkdp/bat), adding a header, line numbers and syntax highlighting
- **Shell:** bash with vi-mode editing; [fzf](https://github.com/junegunn/fzf) for Ctrl-R history and Ctrl-T files with a bat preview
- **Editor:** Neovim with lazy.nvim, Treesitter, Mason, language servers and blink.cmp
- **Python/conda:** [Miniforge](https://github.com/conda-forge/miniforge) (conda + mamba), plus any environments you track in `envs/`
- **macOS:** iTerm2, JetBrainsMono Nerd Font and Homebrew bash, when Homebrew is usable

## Try it first (changes nothing)

```bash
git clone https://github.com/jjemerson/dotfiles ~/repos/dotfiles
~/repos/dotfiles/install.sh --try
```

This builds the setup in a throwaway folder (`~/.cache/dotfiles-try`) and opens a shell there with the prompt, pager, fzf and Neovim exactly as configured. Your own dotfiles aren't touched. Inside the trial, `~` means the trial folder; your files are still reachable by their full paths. Type `exit` to leave, and `rm -rf ~/.cache/dotfiles-try` to remove it.

The trial skips Miniforge (a large download), Homebrew and iTerm2 changes. For the icons to render, your terminal needs a Nerd Font. Use `--dir <folder>` to put the trial elsewhere.

## Install

```bash
git clone https://github.com/jjemerson/dotfiles ~/repos/dotfiles
~/repos/dotfiles/install.sh            # or: install.sh --check  to preview only
```

The first run asks for your git name and email, and whether the machine has a graphical desktop. The answers stay on that machine. Then open a new terminal.

No root is needed. Everything installs into your home directory:

| What | Where | Installed by |
|---|---|---|
| CLI tools (bat, fzf, starship, nvim, less, gh, tmux, …) | `~/.pixi/bin` | [pixi](https://pixi.sh) from conda-forge |
| Configs | `~/.config/…`, `~/.gitconfig`, … | [chezmoi](https://chezmoi.io) from this repo |
| Miniforge | `~/miniforge3` | official installer |
| iTerm2, Nerd Font, bash 5 (macOS) | `/Applications`, `~/Library/Fonts` | Homebrew, **only if installed and writable by you** |
| Nerd Font (Linux desktops) | `~/.local/share/fonts` | download from nerd-fonts releases |

## Everyday use

| Command | What it does |
|---|---|
| `dotfiles update` | Pulls this repo, applies configs, updates tools, Homebrew, conda/mamba and Neovim plugins |
| `dotfiles update --envs` | Also rebuilds tracked conda environments with the newest versions their files allow |
| `dotfiles check` | Reports what's missing, outdated or not yet applied. Changes nothing |
| `dotfiles edit` | Opens the settings file |
| `dotfiles uninstall` | Puts everything back the way it was (see below) |
| `chezmoi diff` / `chezmoi apply` | Preview / apply config changes after editing the repo |

If you haven't run `dotfiles update` in 30 days, a new shell reminds you. The reminder only reads a local timestamp and never touches the network.

## Changing the setup

**Settings:** [`home/.chezmoidata/settings.yaml`](home/.chezmoidata/settings.yaml) holds the theme flavor, feature switches, the tool list with optional version pins, conda options and macOS apps. Edit it, then run `chezmoi apply`. Removing a tool from the list uninstalls it.

**Per-machine overrides:** put the same keys in `~/.config/dotfiles/local.yaml` on that machine, then run `chezmoi init`. Example for a cluster with a small home quota:

```yaml
conda:
  prefix: /pub/me/miniforge3
```

**Shell additions for one machine only** (module loads, cluster paths): put them in `~/.config/shell/local.sh`. That file isn't managed by the repo.

**Config files:** edit the files under `home/` (named the chezmoi way: `dot_config/…` becomes `~/.config/…`, and a `.tmpl` suffix means the file is a template that uses settings). Then run `chezmoi apply`.

## Conda environments

Put standard conda environment files in [`envs/`](envs/), one per environment, named `envs/<name>.yml`. On every machine:

- a missing environment is **created**;
- a changed file is **applied** to its environment on the next `chezmoi apply` / `dotfiles update`;
- **upgrades** only happen with `dotfiles update --envs`. That rebuilds the environment beside the old one and swaps it in only if the build succeeds.

Environments that aren't in `envs/` are never touched. See [`envs/README.md`](envs/README.md) for the file format and per-platform options.

## Uninstall

```bash
dotfiles uninstall          # or: ~/repos/dotfiles/install.sh --uninstall
```

The installer keeps a record of what it changes. Before replacing a file, it saves the original, and it notes everything it adds. `dotfiles uninstall` lists what it will do, asks, then:

- restores files that existed before (your old `.gitconfig`, for example);
- removes the dotfiles block from `.bashrc` / `.bash_profile`, keeping any edits you've made since;
- deletes what the setup added: configs, `~/.pixi` with its tools, Neovim plugins, caches, fonts and the iTerm2 profile;
- removes Miniforge and the conda environments, and Homebrew packages, **only if this setup installed them**. If you already had Miniforge, only the environments created from `envs/` are removed.

It keeps the repo, your `local.sh` / `local.yaml`, and anything that was there before. Changes you made by hand during the trial (iTerm2 preferences, extra Neovim plugins) aren't tracked. `--yes` skips the question.

## How the shell is wired

- `~/.bash_profile` and `~/.bashrc` stay **your own files**. chezmoi only maintains one marked `# >>> dotfiles >>>` block in each, so `conda init` and other installers can keep editing them.
- The `.bashrc` block sources `~/.config/shell/init.bash`, which loads:
  - `env.sh`: PATH, EDITOR and the pager settings (shell-neutral, so zsh can reuse it later)
  - `local.sh`: per-machine additions, if present
  - `bash.sh`: vi mode, fzf and starship (interactive shells only)
- PATH order: `~/.local/bin`, `~/.pixi/bin`, Homebrew, system, `~/bin`. conda's block comes after the dotfiles block, so an active conda environment comes first.

## The pager trick

```bash
export LESSOPEN="||bat --color=always --pager=never %s"
export LESS="-R --no-edit-warn"
```

`less` (and therefore `man`, `git log`, …) pipes each file through bat first. The `||` limits it to real files and falls back to plain `less` if bat fails. `-R` passes the colors through. `--no-edit-warn` is only added when the installed `less` supports it.

## Testing

`test/run.sh [ubuntu debian fedora arch rocky]` runs the full install in fresh containers as an ordinary user **without sudo**, then checks about 40 things: trial mode leaves the home folder alone; tools are on PATH; the pager, prompt and conda work; an `envs/` environment is created; re-applying changes nothing; and uninstall restores the home folder to exactly its pre-install state. It needs docker; on a Mac, `brew install colima docker && colima start`.

## Notes and limits

- **Terminal font:** select *JetBrainsMono Nerd Font **Mono*** in your terminal. The Mono variant keeps the prompt's pill edges seamless. On macOS the optional "Dotfiles" iTerm2 profile already uses it.
- **Login shell:** without root it stays the system's. Your setup still loads, because bash reads `.bash_profile`/`.bashrc`. On macOS, switching to Homebrew bash needs admin rights once, and `dotfiles sync brew` prints the command.
- **pixi is pre-1.0,** so an upgrade could occasionally need small changes here.
- **Disk:** the pixi tools take a few hundred MB and Miniforge about 1 GB.
- **Windows** isn't supported (WSL counts as Linux).
