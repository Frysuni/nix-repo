{
  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      source = builtins.fromJSON (builtins.readFile ./source.json);
      upstream = builtins.fetchTree {
        type = "tarball";
        inherit (source) url;
        narHash = source.hash;
      };
    in
    {
      packages.${system}.default =
        if source.kind == "head" then
          (pkgs.callPackage "${upstream}/package.nix" {
            buildCommit = builtins.substring 0 12 source.sha;
          }).overrideAttrs
            (_: {
              # Use the upstream portable defaults for helpers, then wrap on installation.
              STRATA_SANDBOX_ROOT = null;
              STRATA_TRUSTED_COMMAND_PATH = null;
              STRATA_SANDBOX_PATH = null;
              STRATA_SANDBOX_PRLIMIT = null;
              STRATA_SANDBOX_GDK_PIXBUF_MODULE_FILE = null;
              dontWrapGApps = true;
              postFixup = "";
              postInstall = ''
                install -Dm644 -t "$out/assets" data/io.github.lgse.Strata.desktop \
                  data/io.github.lgse.Strata.FileManager1.service \
                  data/icons/scalable/apps/io.github.lgse.Strata.svg LICENSE THIRD_PARTY_LICENSES.md
              '';
            })
        else
          pkgs.callPackage ./package.nix { inherit source; };
    };
}
