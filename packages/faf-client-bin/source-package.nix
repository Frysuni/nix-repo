{
  pkgs,
  nix-gaming,
  source,
}:
let
  pins = builtins.mapAttrs (_: pin: pin { inherit pkgs; }) (import "${nix-gaming}/npins" { });
  src = pkgs.fetchzip { inherit (source) url hash; };
  client = pkgs.callPackage "${nix-gaming}/pkgs/faf-client" {
    unstable = true;
    pins = pins // {
      downlords-faf-client-unstable = src // {
        inherit (source) version;
      };
    };
  };
in
client.overrideAttrs (old: {
  postInstall = (old.postInstall or "") + ''
    rm -f "$out/lib/faf-client/lib/faf-ice-adapter.jar"
  '';
  meta.mainProgram = "faf-client";
})
