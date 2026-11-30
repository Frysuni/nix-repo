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
client.overrideAttrs (_: {
  installPhase = ''
    mkdir -p "$out/lib" "$out/natives" "$out/icons"
    find build/install/faf-client -type f -name '*.jar' ! -name 'faf-ice-adapter.jar' \
      -exec install -m644 -t "$out/lib" {} +
    test -n "$(ls -A "$out/lib")"
    install -m755 ${client.uid}/bin/.faf-uid-wrapped "$out/natives/faf-uid"
    install -m644 ${client.ice-adapter} "$out/natives/faf-ice-adapter.jar"
    install -m644 build/resources/main/steam_appid.txt "$out/steam_appid.txt"
    cp src/media/appicon/*.png "$out/icons/"
    install -m644 LICENSE "$out/LICENSE"
  '';
  dontFixup = true;
})
