{
  description = "Prebuilt packages for NixOS and Home Manager";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;
      catalog = builtins.fromJSON (builtins.readFile ./catalog.json);
      published = lib.filterAttrs (name: entry: builtins.hasAttr name catalog && entry ? archive) (
        builtins.fromJSON (builtins.readFile ./published.json)
      );
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system}.extend (
        _: prev: {
          buildFHSEnv = import ./lib/build-fhs-env.nix { pkgs = prev; };
        }
      );

      install =
        name: entry:
        let
          directory = catalog.${name}.directory or name;
          recipe = ./packages + "/${directory}";
          source = {
            inherit (entry) version kind;
            inherit (entry.archive) url hash;
          };
        in
        if catalog.${name}.head or null == "python-archive" then
          pkgs.callPackage (recipe + "/install.nix") {
            inherit (entry) version;
            python = pkgs.${entry.archive.python or "python311"};
            src = pkgs.fetchurl { inherit (source) url hash; };
          }
        else
          pkgs.callPackage (recipe + "/package.nix") { inherit source; };

      makeModule =
        home: name: spec:
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          cfg = config.programs.nix-repo.${name};
          host = pkgs.stdenv.hostPlatform.system;
          integration = spec.integration or null;
        in
        {
          imports =
            lib.optional (home && name == "faf-client-bin") ./packages/faf-client-bin/home-module.nix
            ++ lib.optional (!home && integration == "steam") ./packages/proton-cachyos/nixos-module.nix;

          options.programs.nix-repo.${name} = {
            enable = lib.mkEnableOption name;
            package = lib.mkOption {
              type = lib.types.package;
              default =
                self.packages.${host}.${name} or (throw "nix-repo: ${name} has no published package for ${host}");
              defaultText = lib.literalExpression "inputs.nix-repo.packages.${host}.${name}";
              description = "Published package to install.";
            };
          };

          config = lib.mkIf cfg.enable (
            if integration == "font" then
              let
                fonts = [
                  cfg.package
                  pkgs.noto-fonts-color-emoji
                ];
              in
              lib.mkMerge [
                (if home then { home.packages = fonts; } else { fonts.packages = fonts; })
                {
                  fonts.fontconfig.enable = lib.mkDefault true;
                  fonts.fontconfig.defaultFonts.emoji = lib.mkBefore [
                    spec.fontFamily
                    "Noto Color Emoji"
                  ];
                }
              ]
            else if integration == "steam" then
              if home then
                { xdg.dataFile."Steam/compatibilitytools.d/${name}".source = cfg.package.steamcompattool; }
              else
                { programs.steam.extraCompatPackages = [ cfg.package ]; }
            else if home && integration == "vicinae" then
              {
                programs.vicinae = {
                  enable = true;
                  package = cfg.package;
                  systemd.enable = lib.mkDefault true;
                };
                home.activation.vicinae-refresh-apps = lib.mkOverride 90 (
                  lib.hm.dag.entryAfter [ "installPackages" ] ''
                    run ${lib.getExe config.programs.vicinae.package} deeplink vicinae://launch/core/refresh-apps || true
                  ''
                );
              }
            else if home then
              {
                home.packages = [ cfg.package ];
              }
              // lib.optionalAttrs (integration == "mcp") {
                programs.mcp = {
                  enable = true;
                  servers.${name} = {
                    command = lib.getExe cfg.package;
                    inherit (spec) args;
                    startup_timeout_sec = 60;
                  };
                };
              }
            else
              {
                environment.systemPackages = [
                  cfg.package
                ]
                ++ lib.optionals (name == "strata") (cfg.package.hostTools or [ ]);
              }
              // lib.optionalAttrs (name == "strata") {
                services.gvfs.enable = lib.mkDefault true;
              }
          );
        };

      modules = home: lib.mapAttrs (makeModule home) catalog;
    in
    {
      packages.${system} = lib.mapAttrs install published;
      apps.${system} = lib.mapAttrs (name: entry: {
        type = "app";
        program = lib.getExe self.packages.${system}.${name};
        meta.description = "Run ${name}";
      }) (lib.filterAttrs (_: entry: entry ? mainProgram) published);

      formatter.${system} = pkgs.nixfmt;
      nixosModules = modules false // {
        default = {
          imports = lib.attrValues (modules false);
        };
      };
      homeModules = modules true // {
        default = {
          imports = lib.attrValues (modules true);
        };
      };
    };
}
