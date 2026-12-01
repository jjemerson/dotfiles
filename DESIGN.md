# Design notes

Why the repo is built the way it is. The README covers usage.

## Goals

- One command on a machine that has only git, curl/wget and bash.
- Works **without root** (HPC clusters) and with it (machines I administer).
- macOS and common Linux distros (tested: Ubuntu, Debian, Fedora, Arch, Rocky).
- One settings file controls the setup; personal data never enters the repo.

## Decisions

| Decision | Why |
|---|---|
| **chezmoi** places configs | Templates, per-machine values and OS differences are built in. It's a single binary and needs no root. |
| **pixi global** installs CLI tools from conda-forge | conda's install-anywhere model without managing environments: real binaries on PATH, no activation, same versions on every OS. Avoids per-distro package names (`batcat`) and stale distro versions (Neovim). |
| Tools are installed with `pixi global install`, not a generated pixi manifest | The manifest must list every exposed command (e.g. nodejs → node, npm, npx); `install` works that out. `settings.yaml` stays the single declaration, and the setup records what it installed so removals can be undone. |
| **Homebrew only when usable** (installed and writable) | Needed on macOS for iTerm2, fonts and bash 5. It can't be installed without admin (its packages assume `/opt/homebrew`), so it's skipped when not writable. |
| **Miniforge** installed separately | It's a primary tool in its own right, not a means of installing the customization. |
| Conda envs **tracked as files** in `envs/` | Requested-packages-only files are portable across OSes. Syncing is automatic; upgrades are explicit (`--envs`), because upgrading working analysis envs can break them. Upgrades build beside the old env and swap in only on success. |
| `.bashrc` / `.bash_profile` keep a **marked block** instead of being replaced | `conda init` and distro defaults edit these files. A symlinked or fully-managed file would fight them. The `.bashrc` block goes before conda's block (or at the end), so distro defaults such as Ubuntu's `lesspipe` don't override it and conda's PATH changes still come last. |
| Shell settings split into `env.sh` (POSIX) and `bash.sh` | zsh support later only needs a `zsh.sh`. |
| All logic in the `dotfiles` command; chezmoi scripts are one-line triggers | `check`, `update` and the automatic runs share one implementation. Triggers re-run only when their settings' hash changes. |
| Neovim's `lazy-lock.json` lives in the repo, and lazy.nvim bootstraps at its locked commit | `:Lazy update` updates the repo copy, so plugin versions can be committed and match on every machine. |
| An **install record** (`~/.local/state/dotfiles/installed`) plus backups of replaced files | Uninstall must undo exactly what this setup did and nothing else. Recording at the moment something is added (and which tool folders didn't exist before the first run) means pre-existing Miniforge, Homebrew apps or configs are never removed. |
| **Trial mode** runs the normal installer with `HOME` pointed at a throwaway folder | No separate code path to maintain; the trial is the real setup. Miniforge, Homebrew and iTerm2 are skipped because they're large or reach outside the folder. |
| Catppuccin palettes in `.chezmoidata/palettes.yaml` | One flavor setting drives starship, bat, Neovim and the iTerm2 profile. |

## Considered and not chosen

- **Homegrown bash only:** more code for features chezmoi already has.
- **Hand-rolled release downloads:** a URL pattern and archive layout to maintain for each tool, plus our own update checks. pixi does this.
- **Homebrew everywhere:** needs sudo once per machine, and a custom-prefix install is unsupported.
- **Ansible / Nix:** far heavier than a dotfiles repo needs.
- **Lock files for conda envs:** only worth it if identical cross-machine versions are required; can be added later.
