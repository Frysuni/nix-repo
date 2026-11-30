{
  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      source = builtins.fromJSON (builtins.readFile ./source.json);
      recipe = if source.kind == "head" then ./source-package.nix else ./package.nix;
    in
    {
      packages.${system}.default = nixpkgs.legacyPackages.${system}.callPackage recipe {
        inherit source;
      };
    };
}
