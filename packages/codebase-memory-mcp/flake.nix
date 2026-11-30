{
  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      source = builtins.fromJSON (builtins.readFile ./source.json);
    in
    {
      packages.${system}.default = nixpkgs.legacyPackages.${system}.callPackage ./package.nix {
        inherit source;
        buildFromSource = source.kind == "head";
      };
    };
}
