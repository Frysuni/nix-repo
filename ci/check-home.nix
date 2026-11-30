let
  repo = builtins.getFlake "path:${toString ../.}";
  hm = builtins.getFlake "github:nix-community/home-manager/3b8140d21fa0a70b1b38c2ed29853dfe686234a6";
  packages = repo.packages.x86_64-linux;
  pkgs = repo.inputs.nixpkgs.legacyPackages.x86_64-linux;
  inherit (pkgs) lib;
  vicinae = packages.vicinae or pkgs.vicinae;
  config =
    (hm.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        repo.homeModules.default
        {
          home = {
            username = "tester";
            homeDirectory = "/home/tester";
            stateVersion = "26.05";
          };
          programs.nix-repo = {
            faf-client-bin.enable = true;
            vicinae = {
              enable = true;
              package = vicinae;
            };
            onlinefix-linux-launcher.enable = true;
            serena.enable = true;
            codebase-memory-mcp.enable = true;
          };
        }
      ];
    }).config;
in
assert lib.hasInfix "vicinae://launch/core/refresh-apps"
  config.home.activation.vicinae-refresh-apps.data;
assert builtins.elem "${lib.getExe vicinae} server" (
  lib.toList config.systemd.user.services.vicinae.Service.ExecStart
);
assert lib.hasInfix "faf-game %s" config.home.activation.configureFaf.data;
assert builtins.elem "faf-game" (map lib.getName config.home.packages);
assert config.programs.mcp.servers.serena.startup_timeout_sec == 60;
assert config.programs.mcp.servers.codebase-memory-mcp.startup_timeout_sec == 60;
assert packages.online-fix-launcher.drvPath == packages.onlinefix-linux-launcher.drvPath;
true
