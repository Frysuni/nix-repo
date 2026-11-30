{
  lib,
  stdenv,
  stdenvNoCC,
  python311,
  autoPatchelfHook,
  makeWrapper,
  wrapGAppsHook3,
  gobject-introspection,
  gtk3,
  zlib,
  libayatana-appindicator,
  version,
  src,
}:
let
  python = python311.withPackages (ps: [ ps.pygobject3 ]);
in
stdenvNoCC.mkDerivation {
  pname = "serena";
  inherit version src;

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
    wrapGAppsHook3
    gobject-introspection
  ];
  buildInputs = [
    stdenv.cc.cc.lib
    gtk3
    zlib
    libayatana-appindicator
  ];
  dontBuild = true;
  dontStrip = true;
  dontWrapGApps = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/libexec/serena"
    cp -R site-packages "$out/libexec/serena/"
    install -Dm755 -t "$out/libexec/serena" bin/serena bin/serena-hooks
    runHook postInstall
  '';

  preFixup = ''
    addAutoPatchelfSearchPath "$out/libexec/serena/site-packages"
    for program in serena serena-hooks; do
      makeWrapper "${python}/bin/python3" "$out/bin/$program" \
        --set PYTHONPATH "$out/libexec/serena/site-packages" \
        --set PYTHONNOUSERSITE 1 \
        --add-flags "$out/libexec/serena/$program" \
        "''${gappsWrapperArgs[@]}"
    done
  '';

  meta = {
    description = "Semantic code tools for coding agents";
    homepage = "https://github.com/oraios/serena";
    license = lib.licenses.gpl3Plus;
    mainProgram = "serena";
    platforms = [ "x86_64-linux" ];
  };
}
