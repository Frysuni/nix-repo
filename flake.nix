{
  description = "Prebuilt packages for NixOS and Home Manager";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;
      catalog = builtins.fromJSON (builtins.readFile ./catalog.json);
      published = lib.filterAttrs (name: _: builtins.hasAttr name catalog) (
        builtins.fromJSON (builtins.readFile ./published.json)
      );
      cache = "https://frysuni.github.io/nix-repo/cache";
      key = lib.trim (builtins.readFile ./cache.pub);
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      unpack =
        name: entry:
        let
          fetch =
            fromPath:
            builtins.fetchClosure {
              fromStore = cache;
              inherit fromPath;
              inputAddressed = true;
            };
          installOutput = output: path: ''
            ln -s ${fetch path} "${"$"}${output}"
          '';
        in
        pkgs.runCommand "${name}-${entry.version}" {
          pname = name;
          inherit (entry) version;
          outputs = [ "out" ] ++ lib.remove "out" (builtins.attrNames entry.outputs);
          meta = {
            platforms = [ system ];
            homepage = "https://github.com/${entry.repo}";
          }
          // lib.optionalAttrs (entry ? mainProgram) { inherit (entry) mainProgram; };
        } (lib.concatStrings (lib.mapAttrsToList installOutput entry.outputs));

      makeModule =
        home: name: spec:
        { config, pkgs, ... }:
        let
          cfg = config.programs.nix-repo.${name};
          host = pkgs.stdenv.hostPlatform.system;
          integration = spec.integration or null;
        in
        {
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
            if integration == "steam" then
              if home then
                { xdg.dataFile."Steam/compatibilitytools.d/${name}".source = cfg.package.steamcompattool; }
              else
                {
                  programs.steam = {
                    enable = true;
                    extraCompatPackages = [ cfg.package ];
                  };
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
                environment.systemPackages = [ cfg.package ];
              }
              // lib.optionalAttrs (name == "strata") {
                services.gvfs.enable = lib.mkDefault true;
              }
          );
        };

      modules = home: lib.mapAttrs (makeModule home) catalog;
    in
    {
      packages.${system} = lib.mapAttrs (
        name: entry:
        if entry ? archive then
          pkgs.callPackage (./packages + "/${name}/install.nix") {
            inherit (entry) version;
            python = pkgs.${entry.archive.python or "python311"};
            src = pkgs.fetchurl { inherit (entry.archive) url hash; };
          }
        else
          unpack name entry
      ) published;
      apps.${system} = lib.mapAttrs (name: entry: {
        type = "app";
        program = lib.getExe self.packages.${system}.${name};
        meta.description = "Run ${name}";
      }) (lib.filterAttrs (_: entry: entry ? mainProgram) published);

      formatter.${system} = pkgs.nixfmt;
      nixosModules = modules false // {
        cache = {
          nix.settings.extra-experimental-features = [ "fetch-closure" ];
          nix.settings.extra-trusted-public-keys = [ key ];
        };
        default = {
          imports = [ self.nixosModules.cache ] ++ lib.attrValues (modules false);
        };
      };
      homeModules = modules true // {
        default = {
          imports = lib.attrValues (modules true);
        };
      };
    };
}
