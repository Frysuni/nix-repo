{
  lib,
  stdenv,
  stdenvNoCC,
  autoPatchelfHook,
  fetchurl,
  zlib,
  ccache,
  pkg-config,
  source,
  buildFromSource ? false,
}:
(if buildFromSource then stdenv.mkDerivation else stdenvNoCC.mkDerivation) {
  pname = "codebase-memory-mcp";
  inherit (source) version;
  src = fetchurl { inherit (source) url hash; };
  sourceRoot = if buildFromSource then null else ".";
  nativeBuildInputs =
    if buildFromSource then
      [
        pkg-config
        ccache
      ]
    else
      lib.optional (source.kind == "head") autoPatchelfHook;
  buildInputs = lib.optionals (source.kind == "head") [
    zlib
    stdenv.cc.cc.lib
  ];
  dontBuild = !buildFromSource;
  dontStrip = !buildFromSource;
  dontPatchELF = !buildFromSource;
  buildPhase = ''
    runHook preBuild
    patchShebangs scripts
    export CCACHE_DIR="$TMPDIR/ccache"
    scripts/build.sh --version "${source.version}" "CC=$CC" "CXX=$CXX"
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    install -Dm755 ${
      if buildFromSource then "build/c/codebase-memory-mcp" else "codebase-memory-mcp"
    } "$out/bin/codebase-memory-mcp"
    for notice in LICENSE THIRD_PARTY_NOTICES.md; do
      if [ -f "$notice" ]; then
        install -Dm644 "$notice" "$out/share/licenses/codebase-memory-mcp/$notice"
      fi
    done
    runHook postInstall
  '';
  meta.mainProgram = "codebase-memory-mcp";
}
