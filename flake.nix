{
  description = "Portable devShell — bundle a devshell environment into a standalone executable";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nix-portable.url = "github:DavHau/nix-portable";
    devshell.url = "github:numtide/devshell";
  };

  outputs = { self, nixpkgs, nix-portable, devshell, }:
  let
    forAllSystems = f:
      nixpkgs.lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ]
      (system: f (import nixpkgs {
        inherit system;
        overlays = [ devshell.overlays.default ];
      }));

    linuxSystems = [ "x86_64-linux" "aarch64-linux" ];

    # Build a nix-portable portable executable from any package (Linux only)
    mkBundle = system: pkg:
      nix-portable.packages.${system}.nix-portable.override {
        bundledPackage = pkg;
        compression = "zstd -3 -T0";
      };

    # Define the devshell configuration (used for both `nix develop`nix develop` and bundles)
    mkDevShell = pkgs: pkgs.devshell.mkShell {
      name = "portable-devshell";

      packages = with pkgs; [
        hello
      ];

      commands = [
        { package = "hello"; help = "print a friendly greeting"; }
      ];

      motd = ''
        {202}🐚 portable-devshell{reset}
        {202}─────────────────────{reset}
        {202}hello: $(hello --version 2>&1){reset}
      '';
    };
  in
  {
    # ── Dev shell  Dev shell  ───────────────────────────────────────────
    devShells = forAllSystems (pkgs: {
      default = mkDevShell pkgs;
    });

    # ── Packages ──────────────────────────────────────────────
    packages = forAllSystems (pkgs:
      let
        s = pkgs.stdenv.hostPlatform.system;
        devshell = mkDevShell pkgs;
      in
      {
        hello = pkgs.hello;
        default = devshell;

        # nix-portable bundle of the devshell
        bundle =
          if builtins.elem s linuxSystems
          then mkBundle s devshell
          else pkgs.runCommand "bundle-unsupported" { }''
            mkdir -p $out
            echo "nix-portable bundles are Linux-only; skipping ${s}" > $out/info
          '';
      });
  };
}
