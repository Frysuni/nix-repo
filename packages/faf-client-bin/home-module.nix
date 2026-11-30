{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.nix-repo.faf-client-bin;
  inherit (cfg.game) steamRoot;
  game = "${steamRoot}/steamapps/common/Supreme Commander Forged Alliance";
  prefix = "${steamRoot}/steamapps/compatdata/9420/pfx";
  launcher = pkgs.writeShellScriptBin "faf-game" ''
    set -eu
    export WINEPREFIX=${lib.escapeShellArg prefix}
    export PROTONPATH=${lib.escapeShellArg (toString cfg.game.protonPackage.steamcompattool)}
    export GAMEID=0 PROTON_NO_ESYNC=1 PROTON_NO_FSYNC=1
    if [[ ! -d "$WINEPREFIX" ]]; then
      printf '%s\n' 'Start Supreme Commander: Forged Alliance through Steam once to create its Proton prefix.' >&2
      exit 1
    fi
    exec ${lib.getExe' pkgs.umu-launcher "umu-run"} "$@"
  '';

  configure = pkgs.writeShellScript "configure-faf" ''
    set -euo pipefail
    export PATH=${
      lib.makeBinPath [
        pkgs.coreutils
        pkgs.jq
      ]
    }:$PATH
    ${builtins.readFile ./configure-game.sh}
  '';
in
{
  options.programs.nix-repo.faf-client-bin.game = {
    enable = lib.mkEnableOption "launching Forged Alliance through UMU" // {
      default = true;
    };
    steamRoot = lib.mkOption {
      type = lib.types.str;
      default = "${config.xdg.dataHome}/Steam";
      description = "Steam library containing Forged Alliance and its Proton prefix.";
    };
    protonPackage = lib.mkOption {
      type = lib.types.package;
      default = pkgs.proton-ge-bin;
      defaultText = lib.literalExpression "pkgs.proton-ge-bin";
      description = "Proton package with a steamcompattool output.";
    };
  };

  config = lib.mkIf (cfg.enable && cfg.game.enable) {
    home.packages = [ launcher ];
    home.activation.configureFaf = lib.hm.dag.entryAfter [ "installPackages" ] ''
      run ${configure} ${
        lib.escapeShellArgs [
          game
          prefix
          "${lib.getExe launcher} %s"
        ]
      }
    '';
  };
}
