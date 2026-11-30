{
  stdenvNoCC,
  fetchurl,
  source,
}:
stdenvNoCC.mkDerivation {
  pname = "proton-cachyos";
  inherit (source) version;
  src = fetchurl { inherit (source) url hash; };
  outputs = [
    "out"
    "steamcompattool"
  ];
  dontBuild = true;
  dontFixup = true;
  installPhase = ''
    runHook preInstall
    test -f compatibilitytool.vdf
    mkdir -p "$out" "$steamcompattool"
    cp -a . "$steamcompattool/"
    ln -s "$steamcompattool" "$out/proton-cachyos"
    runHook postInstall
  '';
  passthru = {
    compatToolName = "proton-cachyos";
  };
}
