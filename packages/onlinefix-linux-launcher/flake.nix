{
  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  inputs.liberica = {
    url = "git+https://aur.archlinux.org/liberica-jdk-8-full-bin.git?ref=master";
    flake = false;
  };

  outputs =
    { nixpkgs, liberica, ... }:
    let
      system = "x86_64-linux";
      source = builtins.fromJSON (builtins.readFile ./source.json);
    in
    {
      packages.${system}.default =
        (import nixpkgs {
          inherit system;
          config.allowUnfreePredicate =
            pkg:
            builtins.elem (nixpkgs.lib.getName pkg) [
              "unrar"
              "steam-run"
              "steam"
              "steam-unwrapped"
            ];
        }).callPackage
          ./package.nix
          { inherit source liberica; };
    };
}
