# portable-devshell

Build **portable, self-extracting Linux executables** from any Nix package.
Uses [nix-portable](https://github.com/DavHau/nix-portable) to wrap a package
+ its closure into a single shell script that runs **without Nix installed** on
the target machine.

Bundles run anywhere — any Linux distro, any glibc version, even containers
and Termux. Works via proot or bubblewrap under the hood.

## ── Quick start ──────────────────────────────────────────────────

### Download & run (no Nix needed)

On any Linux machine:

```bash
# Vanity URL (if you set one up — see "Vanity domain" below)
curl -fsSL https://shell.vanity.net/hello | sh

# Falls back to raw GitHub:
curl -fsSL https://raw.githubusercontent.com/<your-username>/portable-devshell/main/install.sh | sh
```

Pass arguments after `--`:

```bash
curl -fsSL https://shell.vanity.net/hello | sh -- --help
```

### Build from source (requires Nix)

Enter the dev shell:

```bash
nix develop
```

Build the nix-portable bundle:

```bash
# Linux hosts — one-liner:
nix bundle --bundler github:DavHau/nix-portable -o bundle .#hello

# macOS hosts — see "Darwin" section below
```

Run it:

```bash
./bundle
# Hello, world!
```

## ── What's in this flake ──────────────────────────────────────────

| Attribute               | Description                                    |
|-------------------------|------------------------------------------------|
| `devShells.default`     | [numtide/devshell](https://github.com/numtide/devshell) with `hello` on `PATH` |
| `packages.hello`        | Plain GNU Hello from nixpkgs                   |
| `packages.default`      | (same as `hello`)                                  |
| `packages.bundle-hello` | Nix-portable bundle (Linux only)               |

To bundle your own package, add it to this flake's `packages` and
register a bundle in the `mkBundle` call.

## ── Dev shell ────────────────────────────────────────────────────

The dev shell uses [numtide/devshell](https://github.com/numtide/devshell)
— a per-project developer environment that keeps your shell clean by
avoiding all the `stdenv` noise (`AR`, `CC`, `CXX`, `LD`, etc.).
It's configured entirely in Nix — no TOML required.

Enter it as usual:

```bash
nix develop
```

Once inside, run `menu` to see available commands, or just:

```bash
hello
# Hello, world!
```

## ── How it works ──────────────────────────────────────────────────

### nix-portable

[nix-portable](https://github.com/DavHau/nix-portable) **ships a minimal Nix
store** alongside your package.  The output is a single shell script that:

1. Extracts an embedded zip archive containing:
   - A static `busybox` / `proot` / `bubblewrap` runtime
   - A static `nix` binary
   - Your package + its entire dependency closure
   - A tar of the Nix store (compressed)
2. Picks a runtime (`proot`, `bwrap`, or naive) based on the host
3. Sets up a chroot-like environment with proot/bwrap
4. Runs your binary inside it — no Nix daemon required

The result is ~50–300 MB depending on the package's closure, works on any
Linux kernel ≥2.6.32, any distro, any glibc (or musl for static builds).

### This flake

The bundling is expressed as a Nix override on nix-portable's own package:

```nix
nix-portable.packages."aarch64-linux".nix-portable.override {
  bundledPackage = pkgs.hello;
}
```

`nix bundle` is a built-in Nix command that applies a *bundler function* (a
derivation → derivation transform) to a package.  It does exactly the
same `override` shown above, but through a CLI interface:

```bash
nix bundle --bundler github:DavHau/nix-portable  pkgs#hello
```

**`nix bundle` only works on Linux** — the Nix CLI enforces this
because the resulting derivations reference Linux-only system calls
and binaries.  On macOS you must use one of the strategies below.

## ── Darwin (macOS) ────────────────────────────────────────────────

On Apple Silicon / Intel Macs, all builds happen on a **remote Linux
builder** — typically a lightweight QEMU/Linux VM managed by
[nix-darwin](https://daiderd.com/nix-darwin)'s `nix.linux-builder.enable`, or [Colima](https://github.com/abiosoft/colima)/[OrbStack](https://orbstack.dev).

### Strategy 1: Remote builder (recommended)

Uses Nix's built-in [remote build](https://nix.dev/manual/nix/2.18/advanced-topics/distributed-builds)
mechanism.  The evaluation happens locally, but all derivation builds run on the
VM.  Results are copied back.

```bash
# Build the bundle — evaluation is local, building is on the VM
nix build ".#packages.aarch64-linux.bundle-hello" \
  --builders "ssh-ng://builder@linux-builder aarch64-linux /etc/nix/builder_ed25519 3 1"

# The result is a Darwin symlink to a store path on the local machine
ls -l result/bin/hello
# → Bourne-Again shell script text executable

# Copy it out of the store
cp result/bin/hello ./bundle
```

If your `/etc/nix/machines` is missing the SSH port (common with
nix-darwin), add an SSH config entry:

```
# /etc/ssh/ssh_config.d/linux-builder.conf
Host linux-builder
  HostName localhost
  Port 31022
  User builder
  IdentityFile /etc/nix/builder_ed25519
```

Then `nix store info --store "ssh-ng://builder@linux-builder"` should
work without flags.

### Strategy 2: SSH into the builder directly

Rsync the project to the VM and build natively:

```bash
# Copy the flake to the builder
sudo rsync -avz . builder@linux-builder:/tmp/portable-devshell/

# Build inside the VM
sudo ssh builder@linux-builder \
  "cd /tmp/portable-devshell && nix bundle --bundler github:DavHau/nix-portable -o bundle .#hello"

# Copy the bundle back
sudo scp builder@linux-builder:/tmp/portable-devshell/bundle .
```

### Strategy 3: GitHub Actions / CI

On a Linux CI runner (GitHub Actions, GitLab CI, Buildkite, etc.):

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
          nix bundle --bundler github:DavHau/nix-portable -o bundle .#hello
      - uses: actions/upload-artifact@v4
        with:
          name: hello-portable
          path: bundle
```

## ── Linux ───────────────────────────────────────────────────────

On any Linux machine with Nix installed, it's a single command:

```bash
nix bundle --bundler github:DavHau/nix-portable -o bundle nixpkgs#hello
```

No remote builder, no VM, no extra config.  The bundler evaluates and
builds natively.

## ── Adding more packages ──────────────────────────────────────────

Add a new entry to `packages` in `flake.nix` and register a bundle:

```nix
packages = forAllSystems (pkgs: {
  # ...existing packages...
  my-tool = pkgs.my-tool;  # or a custom derivation

  bundle-my-tool =
    if builtins.elem s linuxSystems
    then mkBundle s pkgs.my-tool
    else unsupportedMsg s;
});
```

Then build with:

```bash
nix build ".#packages.aarch64-linux.bundle-my-tool" \
  --builders "ssh-ng://builder@linux-builder ...'
```

Or on Linux:

```bash
nix bundle --bundler github:DavHau/nix-portable -o bundle .#my-tool
```

## ── Publishing to GitHub ─────────────────────────────────────────

Set up your repo to enable the `curl | sh` workflow above:

1. Push this repo to GitHub:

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

5. Users can then

   ```bash
   # via raw script (always latest)
   curl -fsSL https://raw.githubusercontent.com/<your-username>/portable-devshell/main/install.sh | sh

   # or download the bundle directly
   curl -fsSL https://github.com/<your-username>/portable-devshell/releases/latest/download/nix-portable-bundle -o hello
   chmod +x hello
   ./hello
   ```

## ── Vanity domain ───────────────────────────────────────────────

Instead of the long `raw.githubusercontent.com` URL, point a short domain
at the install script.  Two options:

Just add this to your Caddyfile (already running `shell.vanity.net`):

```caddy
shell.vanity.net {
    handle_path /hello {
        redir https://raw.githubusercontent.com/<user>/portable-devshell/main/install.sh
    }

    handle_path /bundle {
        redir https://github.com/<user>/portable-devshell/releases/latest/download/nix-portable-bundle
    }

    # ── Your existing site below ──
    root * /var/www
    file_server
}
```

A `Caddyfile.example` is included in the repo.  This keeps the one-liner
short and friendly:

```bash
curl -fsSL https://shell.vanity.net/hello | sh
```

## ── Links ──────────────────────────────────────────────────────

- [nix-portable](https://github.com/DavHau/nix-portable)
- [numtide/devshell](https://github.com/numtide/devshell)
- [nix-darwin linux-builder](https://daiderd.com/nix-darwin/manual/index.html#opt-nix.linux-builder.enable)
- [Nix distributed builds](https://nix.dev/manual/nix/2.18/advanced-topics/distributed-builds.html)
- [Nix bundle command](https://nixos.org/manual/nix/stable/command-ref/new-cli/nix3-bundle)
- [softprops/action-gh-release](https://github.com/softprops/action-gh-release)
