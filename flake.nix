{
  description = "Portable devShell — bundle any package into a standalone executable";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nix-portable.url = "github:DavHau/nix-portable";
  };

  outputs = { self, nixpkgs, nix-portable, }:
  let
    forAllSystems = f:
      nixpkgs.lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ]
      (system: f (import nixpkgs { inherit system; }));

    linuxSystems = [ "x86_64-linux" "aarch64-linux" ];

    # Build a nix-portable portable executable from any package (Linux only)
    mkBundle = system: pkg:
      nix-portable.packages.${system}.nix-portable.override {
        bundledPackage = pkg;
        compression = "zstd -3 -T0";
      };
  in
  {
    # ── Packages ──────────────────────────────────────────────
    packages = forAllSystems (pkgs:
      let
        s = pkgs.stdenv.hostPlatform.system;
      in
      {
        hello = pkgs.hello;
        default = pkgs.hello;

        # Nix-portable bundle — a self-extracting portable ./hello
        bundle-hello =
          if builtins.elem s linuxSystems
          then mkBundle s pkgs.hello
          else pkgs.runCommand "bundle-hello-unsupported" { } ''
            mkdir -p $out
            echo "nix-portable bundles are Linux-only; skipping ${s}" > $out/info
          '';
      });

    # ── Dev shell  ───────────────────────────────────────────
    devShells = forAllSystems (pkgs: {
      default = pkgs.mkShell {
        name = "portable-devshell";
        buildInputs = with pkgs; [
          hello
        ];

        shellHook = ''
          echo ""
          echo "  🐚 portable-devshell"
          echo "  ─────────────────────"
          echo "  hello: $(hello --version 2>&1)"
          echo ""
        '';
      };
    });
  };
}
