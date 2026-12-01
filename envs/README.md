# Tracked conda environments

Each `<name>.yml` (or `.yaml`) file here becomes a conda environment called `<name>` on every machine where the dotfiles are applied. This folder starts empty on purpose: add environments as you decide what belongs in each.

## File format

Use a standard conda environment file. List the packages you **want**, not everything conda pulled in, so the file works on macOS and Linux alike:

```yaml
name: plotting            # informational; the file name decides the env name
channels:
  - conda-forge
  - bioconda
dependencies:
  - python=3.12           # pinned: stays on 3.12.x
  - matplotlib            # unpinned: newest when created or upgraded
  - pandas
  - pip
  - pip:
      - some-pypi-only-package
```

To start from an existing environment without copying every dependency:

```bash
conda env export -n myenv --from-history > envs/myenv.yml
```

## What happens when

| You do | Result on each machine |
|---|---|
| add `envs/foo.yml` | `foo` is created on the next `chezmoi apply` / `dotfiles update` |
| edit `envs/foo.yml` | `foo` is updated to match (adds packages and changes pins; doesn't remove extras) |
| run `dotfiles update --envs` | `foo` is rebuilt from the file with the newest allowed versions, beside the old copy, and swapped in only if the build succeeds |
| delete `envs/foo.yml` | nothing; the environment stays until you remove it (`conda env remove -n foo`) |

Environments not listed here (RStudio's `r-miniconda`, ad-hoc ones) are never touched.

## Platform options

Some bioconda tools have no Apple Silicon or ARM Linux builds. Per-environment options go in `home/.chezmoidata/settings.yaml`:

```yaml
conda:
  envs:
    foo: { platforms: [linux-64, osx-64] }   # only create foo on these platforms
    bar: { osx_arm64_subdir: osx-64 }        # on Apple Silicon, use Intel builds (runs under Rosetta)
```

Platform names: `linux-64`, `linux-aarch64`, `osx-64` (Intel Mac), `osx-arm64` (Apple Silicon).
