{
  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  inputs.upstream.url = "github:lgse/strata";

  outputs =
    { nixpkgs, upstream, ... }:
    let
      system = "x86_64-linux";
      source = builtins.fromJSON (builtins.readFile ./source.json);
    in
    {
      packages.${system}.default =
        if source.kind == "head" then
          upstream.packages.${system}.strata
        else
          nixpkgs.legacyPackages.${system}.callPackage ./package.nix { inherit source; };
    };
}
