{
  stdenvNoCC,
  fetchurl,
  source,
}:

stdenvNoCC.mkDerivation {
  pname = "apple-color-emoji";
  inherit (source) version;
  src = fetchurl { inherit (source) url hash; };

  dontUnpack = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    install -Dm644 "$src" "$out/share/fonts/truetype/AppleColorEmoji.ttf"
    runHook postInstall
  '';

  meta = {
    description = "Apple Color Emoji font for Linux";
    homepage = "https://github.com/samuelngs/apple-emoji-ttf";
  };
}
