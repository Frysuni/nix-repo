{
  stdenv,
  stdenvNoCC,
  fetchurl,
  zlib,
  ccache,
  pkg-config,
  source,
}:
let
  head = source.kind == "head";
in
(if head then stdenv.mkDerivation else stdenvNoCC.mkDerivation) {
  pname = "codebase-memory-mcp";
  inherit (source) version;
  src = fetchurl { inherit (source) url hash; };
  sourceRoot = if head then null else ".";
  nativeBuildInputs =
    if head then
      [
        pkg-config
        ccache
      ]
    else
      [ ];
  buildInputs = if head then [ zlib ] else [ ];
  dontBuild = !head;
  dontStrip = !head;
  dontPatchELF = !head;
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
      if head then "build/c/codebase-memory-mcp" else "codebase-memory-mcp"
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
