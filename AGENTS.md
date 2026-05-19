# AGENTS.md — AI Coding Guide for portable-devshell

This file provides project context, conventions, and rules for AI coding
assistants (Cursor, Cline, etc.) working on this repository.

---

## Project Overview

`portable-devshell` builds **portable, self-extracting Linux executables**
from Nix packages using [nix-portable](https://github.com/DavHau/nix-portable).

The output is a single shell script that bundles a Nix package + its entire
closure and runs on any Linux machine **without Nix installed**.

### Key concepts

- **Bundler:** A Nix function that wraps a package derivation into a portable,
  self-extracting script. This project uses `github:DavHau/nix-portable`.
- **`nix bundle`:** A built-in Nix CLI command that applies a bundler to a package.
- **`mkBundle` (in `flake.nix`):** A helper that overrides nix-portable with a
  specific package.
- **`install.sh`:** A standalone shell script that downloads and runs the latest
  release bundle. This is the `curl | sh` entry point.
- **Dev shell (`nix develop`):** Uses [numtide/devshell](https://github.com/numtide/devshell)
  for a clean, noise-free developer environment.

---

## File Map

| File | Purpose |
|------|---------|
| `flake.nix` | Flake definition — all packages, devShell, bundling logic |
| `install.sh` | One-liner installer (`curl https://.../install.sh \| sh`) |
| `Caddyfile.example` | Example Caddy config for vanity domain redirects |
| `.github/workflows/bundle.yml` | CI pipeline — builds bundle on tag, creates release |
| `AGENTS.md` | **You are here** — AI coding context |

---

## Key Design Decisions

### 1. devshell as default package

The `packages.default` output is the devshell itself (not `hello`). This means
`nix run .` drops you into a pre-configured shell environment. The `hello`
package exists separately as `packages.hello`.

### 2. Linux-only bundles

`nix bundle` and nix-portable only work on Linux. For macOS users, the flake
provides strategies using remote Linux builders (via nix-darwin's
`linux-builder`, Colima, OrbStack, or SSH).

The `mkBundle` helper only evaluates for Linux systems
(`x86_64-linux`, `aarch64-linux`). On Darwin systems, it returns a
`runCommand` stub that prints an info message.

### 3. zstd compression

Bundles use `zstd -3 -T0` compression for a good speed/ratio tradeoff. This
is configurable in the `mkBundle` helper.

### 4. Vanity domain pattern

The project supports a Caddy-based vanity URL pattern (`shell.vanity.net/hello`)
that redirects to the raw install script. The `Caddyfile.example` shows the
setup.

---

## Conventions

### Nix

- **Formatting:** Use `nixfmt` or `nixpkgs-fmt` for Nix files
- **`forAllSystems` pattern:** Iterate over `x86_64-linux`, `aarch64-linux`,
  `x86_64-darwin`, `aarch64-darwin`
- **`linuxSystems` list:** `[ "x86_64-linux" "aarch64-linux" ]`
- **`mkBundle` guard:** Always check `builtins.elem s linuxSystems` before
  calling `mkBundle`
- **Overlays:** The devshell overlay is applied globally in the `import nixpkgs`
  call

### Shell scripts

- **`install.sh`:** Must be POSIX `sh`-compatible (no bashisms). Uses `set -e`.
- **Error messages:** Print to stderr, exit with code 1 for unsupported platforms.
- **Architecture detection:** Uses `uname -m` with case-insensitive matching
  for `x86_64`/`amd64` and `aarch64`/`arm64`.

### GitHub Actions

- **Trigger:** On tags pushed with pattern `v*`
- **Runner:** `ubuntu-latest`
- **Nix installer:** `DeterminateSystems/nix-installer-action@v16`
- **Release tool:** `softprops/action-gh-release` with `generate_release_notes: true`

---

## Adding a New Package

To add a new package and its bundle:

1. Add the package to `packages` in `flake.nix`:

   ```nix
   my-tool = pkgs.my-tool;  # or a custom derivation
   ```

2. Add the bundle variant:

   ```nix
   bundle-my-tool =
     if builtins.elem s linuxSystems
     then mkBundle s pkgs.my-tool
     else pkgs.runCommand "bundle-my-tool-unsupported" { } ''
       mkdir -p $out
       echo "nix-portable bundles are Linux-only; skipping ${s}" > $out/info
     '';
   ```

3. Build on Linux:
   ```bash
   nix bundle --bundler github:DavHau/nix-portable -o bundle .#my-tool
   ```

---

## Common Tasks

### Update nixpkgs / inputs

```bash
nix flake update
# Or update a single input:
nix flake update nixpkgs
```

### Build the dev shell

```bash
nix develop
# Then: menu  (shows available commands)
```

### Build a bundle locally (Linux)

```bash
nix bundle --bundler github:DavHau/nix-portable -o bundle .#hello
```

### Run the bundle

```bash
./bundle
```

### Create a release

```bash
git tag v1.0.0
git push origin v1.0.0
```

The CI workflow (`.github/workflows/bundle.yml`) will build the bundle and create a GitHub Release.

---

## Troubleshooting

### `nix bundle` fails on macOS

This is expected. `nix bundle` only works on Linux. Use one of the [macOS strategies](../README.md#macos-darwin) from the README.

### Remote builder SSH issues

If `ssh-ng://builder@linux-builder` fails, add an SSH config entry:

```
# /etc/ssh/ssh_config.d/linux-builder.conf
Host linux-builder
  HostName localhost
  Port 31022
  User builder
  IdentityFile /etc/nix/builder_ed25519
```

### Bundle doesn't run on target machine

Make sure the target is Linux with kernel ≥2.6.32. The bundle uses `proot`
or `bubblewrap` under the hood — these work on most modern distros, containers,
and even Termux on Android.

---

## Related Documentation

- [README.md](./README.md) — full project documentation
- [nix-portable](https://github.com/DavHau/nix-portable) — the bundling technology