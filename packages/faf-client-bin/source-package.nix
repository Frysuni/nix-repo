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
    sed -i '1,2c\#!${
      pkgs.python3.withPackages (ps: [
        ps.vdf
        ps.xdg
      ])
    }/bin/python3' "$out/bin/faf-client-setup"
  '';
  meta.mainProgram = "faf-client";
})
