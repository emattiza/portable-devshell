# portable-devshell

**Build portable, self-extracting Linux devshells — bundle a full shell environment
with all your tools into a single executable.**

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](#license)
[![Nix](https://img.shields.io/badge/built%20with-Nix-5277C3.svg?logo=nixos)](https://nixos.org)
[![CI](https://github.com/emattiza/portable-devshell/actions/workflows/bundle.yml/badge.svg)](https://github.com/<your-username>/portable-devshell/actions/workflows/bundle.yml)

Uses [nix-portable](https://github.com/DavHau/nix-portable) to wrap a
[numtide/devshell](https://github.com/numtide/devshell) environment — complete with
your packages, commands, and shell config — into a single shell script that **runs
without Nix installed** on the target machine.

The resulting bundle runs on **any Linux** — any distro, any glibc version, even
containers and Termux. Works via `proot` or `bubblewrap` under the hood.

---

## Table of Contents

- [Quick Start](#quick-start)
- [How It Works](#how-it-works)
- [Usage Guide](#usage-guide)
  - [Linux](#linux)
  - [macOS (Darwin)](#macos-darwin)
  - [GitHub Actions / CI](#github-actions--ci)
- [Project Structure](#project-structure)
- [Adding More Packages](#adding-more-packages)
- [Publishing](#publishing)
  - [Vanity Domain](#vanity-domain)
- [Links](#links)

---

## Quick Start

### Download & run (no Nix needed)

On any Linux machine:

```bash
# With a vanity domain (see "Vanity Domain" section)
curl -fsSL https://shell.vanity.net/ | sh

# Or from raw GitHub
curl -fsSL https://raw.githubusercontent.com/<your-username>/portable-devshell/main/install.sh | sh
```

This drops you into a ready-to-use shell with your tools pre-installed:

### Build from source (requires Nix)

Enter the dev shell:

```bash
nix develop
```

Build the nix-portable bundle:

```bash
# Linux hosts — one-liner:
nix bundle --bundler github:DavHau/nix-portable -o bundle .#bundle
```

Run it:

```bash
./bundle
# 🐚 portable-devshell
# ─────────────────────
# hello: hello 2.12.1
#
# (packages like `hello` are available)
```

> **Note for macOS users:** See the [macOS section](#macos-darwin) for build instructions.

---

## How It Works

### nix-portable

[nix-portable](https://github.com/DavHau/nix-portable) **ships a minimal Nix store**
alongside your environment. The output is a single shell script that:

1. **Extracts** an embedded zip archive containing:
   - A static `busybox` / `proot` / `bubblewrap` runtime
   - A static `nix` binary
   - Your devshell + its entire dependency closure, plus all of its tool packages
   - A compressed tar of the Nix store
2. **Picks a runtime** (`proot`, `bwrap`, or naive) based on the host capabilities
3. **Sets up** a chroot-like environment with proot/bwrap
4. **Runs** your devshell (with all commands, packages, and `motd`) inside it — no
   Nix daemon required

The result is ~50–300 MB depending on how many tools you bundle, works on any
Linux kernel ≥2.6.32, any distro, any glibc (or musl for static builds).

### This flake

The devshell is defined using [numtide/devshell](https://github.com/numtide/devshell):

```nix
mkDevShell = pkgs: pkgs.devshell.mkShell {
  name = "portable-devshell";
  packages = with pkgs; [ hello ];  # ← tools installed in the shell
  commands = [
    { package = "hello"; help = "print a friendly greeting"; }
  ];
  motd = ''
    {202}🐚 portable-devshell{reset}
  '';
};
```

This same devshell definition is used for both `nix develop` and the portable
bundle — so your environment is identical whether you build from source or
run the portable executable.

`nix bundle` is a built-in Nix command that applies a *bundler function*
(derivation → derivation transform) to any package:

```bash
# Bundle the devshell
nix bundle --bundler github:DavHau/nix-portable -o bundle .#bundle

# Or bundle any other package
nix bundle --bundler github:DavHau/nix-portable -o bundle .#hello
```

> **Note:** `nix bundle` only works on Linux — the Nix CLI enforces this
> because the resulting derivations reference Linux-only system calls
> and binaries. On macOS you must use one of the strategies below.

---

## Usage Guide

### Linux

On any Linux machine with Nix installed, it's a single command:

```bash
nix bundle --bundler github:DavHau/nix-portable -o bundle .#bundle
```

This bundles the pre-configured devshell. You can also bundle individual packages
(e.g., `nix bundle --bundler github:DavHau/nix-portable -o bundle .#hello`) but the
main purpose is building the full shell environment.

No remote builder, no VM, no extra config. The bundler evaluates and
builds natively.

### macOS (Darwin)

On Apple Silicon / Intel Macs, all builds must happen on a **remote Linux
builder** — typically a lightweight QEMU/Linux VM. Choose a strategy below:

#### Strategy 1: Remote builder (recommended)

Uses Nix's [remote build](https://nix.dev/manual/nix/2.18/advanced-topics/distributed-builds)
mechanism. Evaluation happens locally, but derivations build on the VM.
Results are copied back.

```bash
# Build the bundle — evaluation is local, building is on the VM
nix build ".#packages.aarch64-linux.bundle" \
  --builders "ssh-ng://builder@linux-builder aarch64-linux /etc/nix/builder_ed25519 3 1"

# The result is a Darwin symlink to a store path on the local machine
ls -l result
# → result -> /nix/store/...-nix-portable-bundle

# Copy it out of the store
cp result ./portable-devshell
```

> **Troubleshooting:** If your `/etc/nix/machines` is missing the SSH port
> (common with nix-darwin), add an SSH config entry:
>
> ```
> # /etc/ssh/ssh_config.d/linux-builder.conf
> Host linux-builder
>   HostName localhost
>   Port 31022
>   User builder
>   IdentityFile /etc/nix/builder_ed25519
> ```
>
> Then `nix store info --store "ssh-ng://builder@linux-builder"` should work
> without extra flags.

#### Strategy 2: SSH into the builder directly

Rsync the project to the VM and build natively:

```bash
# Copy the flake to the builder
sudo rsync -avz . builder@linux-builder:/tmp/portable-devshell/

# Build inside the VM
sudo ssh builder@linux-builder \
  "cd /tmp/portable-devshell && nix bundle --bundler github:DavHau/nix-portable -o bundle .#bundle"

# Copy the bundle back
sudo scp builder@linux-builder:/tmp/portable-devshell/bundle .
```

### GitHub Actions / CI

Build on a Linux CI runner (GitHub Actions, GitLab CI, Buildkite, etc.):

```yaml
# .github/workflows/bundle.yml
on: [push]
jobs:
  bundle:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: DeterminateSystems/nix-installer-action@v16
      - run: |
          nix bundle --bundler github:DavHau/nix-portable -o bundle .#bundle
      - uses: actions/upload-artifact@v4
        with:
          name: portable-devshell
          path: bundle
```

---

## Project Structure

```
.
├── flake.nix           # Flake definition — packages, devShell, bundling
├── flake.lock          # Locked inputs (nixpkgs, nix-portable, devshell)
├── install.sh          # One-liner installer script for `curl | sh`
├── Caddyfile.example   # Example Caddy config for vanity URLs
├── .github/
│   └── workflows/
│       └── bundle.yml  # CI workflow for building releases
├── bundle              # Example built bundle (gitignored)
└── result              # Symlink to built derivation (gitignored)
```

---

## Adding Tools to the Devshell

Add packages and commands to the `mkDevShell` function in `flake.nix`:

```nix
mkDevShell = pkgs: pkgs.devshell.mkShell {
  name = "portable-devshell";

  packages = with pkgs; [
    hello         # existing tool
    ripgrep       # newly added
    jq            # newly added
  ];

  commands = [
    { package = "hello";  help = "print a friendly greeting"; }
    { package = "rg";     help = "recursively search text"; }
    { package = "jq";     help = "command-line JSON processor"; }
  ];
};
```

Then rebuild the bundle — all tools will be available inside it:

```bash
nix bundle --bundler github:DavHau/nix-portable -o bundle .#bundle
./bundle
# rg --version, jq --version, hello, etc. — all available
```

> **Tip:** You can still add and bundle individual packages if needed (e.g.,
> `packages.hello` and `packages.bundle-hello`), but the main use case is the
> devshell environment with all its tools.

---

## Publishing

Set up your repo to enable the `curl | sh` workflow:

1. **Push this repo to GitHub:**

   ```bash
   git remote add origin git@github.com:<your-username>/portable-devshell.git
   git push -u origin main
   ```

2. **Edit `install.sh`** — change the `REPO` variable to your username:

   ```bash
   REPO="<your-username>/portable-devshell"
   ```

3. **Create a tag** to trigger the release workflow:

   ```bash
   git tag v1.0.0
   git push origin v1.0.0
   ```

4. The GitHub Actions workflow will:
   - Build the bundle on `ubuntu-latest`
   - Upload it to the release as `nix-portable-bundle`

5. Users can then run:

   ```bash
   # via install script (always latest)
   curl -fsSL https://raw.githubusercontent.com/<your-username>/portable-devshell/main/install.sh | sh

   # or download the bundle directly
   curl -fsSL https://github.com/<your-username>/portable-devshell/releases/latest/download/nix-portable-bundle -o hello
   chmod +x hello
   ./hello
   ```

### Vanity Domain

Instead of the long `raw.githubusercontent.com` URL, point a short domain
at the install script.

**Caddy** — Add this to your Caddyfile:

```caddy
shell.vanity.net {
    handle_path / {
        redir https://raw.githubusercontent.com/<user>/portable-devshell/main/install.sh
    }

    handle_path /bundle {
        redir https://github.com/<user>/portable-devshell/releases/latest/download/nix-portable-bundle
    }

    # Your existing site below
    root * /var/www
    file_server
}
```

A `Caddyfile.example` is included in the repo. This keeps the one-liner short:

```bash
curl -fsSL https://shell.vanity.net/ | sh
```

Or redirect `/bundle` for direct download of the latest executable.

---

## Links

- [nix-portable](https://github.com/DavHau/nix-portable)
- [numtide/devshell](https://github.com/numtide/devshell)
- [nix-darwin linux-builder docs](https://daiderd.com/nix-darwin/manual/index.html#opt-nix.linux-builder.enable)
- [Nix distributed builds](https://nix.dev/manual/nix/2.18/advanced-topics/distributed-builds.html)
- [Nix bundle command docs](https://nixos.org/manual/nix/stable/command-ref/new-cli/nix3-bundle)
- [softprops/action-gh-release](https://github.com/softprops/action-gh-release)

---

## License

This project is open source under the [MIT License](LICENSE).
