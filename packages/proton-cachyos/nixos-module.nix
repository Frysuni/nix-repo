{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.nix-repo;
  enable = (cfg.proton-cachyos.enable or false) || (cfg.proton-cachyos-nightly.enable or false);
in
{
  config.programs.steam = lib.mkIf enable {
    enable = true;
    remotePlay.openFirewall = lib.mkDefault true;
    dedicatedServer.openFirewall = lib.mkDefault true;
    gamescopeSession.enable = lib.mkDefault true;

    package = lib.mkDefault (
      pkgs.steam.override {
        extraPkgs =
          p: with p; [
            git
            curl
            jq
            cabextract
            wget
            pkgsi686Linux.libpulseaudio
            pkgsi686Linux.freetype
            pkgsi686Linux.libxcursor
            pkgsi686Linux.libxcomposite
            pkgsi686Linux.libxi
          ];
      }
    );
  };
}
