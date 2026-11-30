{
  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

  inputs.nix-gaming.url = "github:fufexan/nix-gaming";
  inputs.nix-gaming.inputs.nixpkgs.follows = "nixpkgs";

  outputs =
    { nixpkgs, nix-gaming, ... }:
    let
      system = "x86_64-linux";
      source = builtins.fromJSON (builtins.readFile ./source.json);
      recipe = if source.kind == "head" then ./source-package.nix else ./package.nix;
    in
    {
      packages.${system}.default = nixpkgs.legacyPackages.${system}.callPackage recipe (
        { inherit source; } // nixpkgs.lib.optionalAttrs (source.kind == "head") { inherit nix-gaming; }
      );
    };
}
