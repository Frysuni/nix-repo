{
  lib,
  stdenv,
  fetchurl,
  appimageTools,
  runCommand,
  patchelf,
  python3,
  zlib,
  glibc,
  source,
}:
let
  pname = "codex-web-gpt";
  inherit (source) version;
  src = if source.kind == "head" then ./payload.AppImage else fetchurl { inherit (source) url hash; };
  extracted = appimageTools.extract { inherit pname version src; };

  patched =
    runCommand "${pname}-${version}-patched"
      {
        nativeBuildInputs = [
          patchelf
          python3
        ];
      }
      ''
        mkdir -p "$out"
        cp -a ${extracted}/. "$out/"

        bun="$(find "$out" -type f -path '*/resources/runtime/runtime/bun' -print -quit)"
        test -n "$bun"
        runtime="$(dirname "$(dirname "$bun")")"
        chmod u+w "$bun" "$runtime/manifest.json"

        if patchelf --print-interpreter "$bun" >/dev/null 2>&1; then
          patchelf --set-interpreter ${stdenv.cc.bintools.dynamicLinker} \
            --set-rpath ${
              lib.makeLibraryPath [
                stdenv.cc.cc.lib
                zlib
                glibc
              ]
            } \
            "$bun"
        fi

        python3 - "$runtime" <<'PY'
        import hashlib
        import json
        import sys
        from pathlib import Path

        root = Path(sys.argv[1])
        binary = root / "runtime/bun"
        manifest_path = root / "manifest.json"
        manifest = json.loads(manifest_path.read_text())
        for entry in manifest["files"]:
            if entry["path"] == "runtime/bun":
                entry["size"] = binary.stat().st_size
                entry["sha256"] = hashlib.sha256(binary.read_bytes()).hexdigest()
                break
        else:
            raise SystemExit("Bun missing from runtime manifest")

        records = "".join(
            f'{f["path"]}\0{f["size"]}\0{f["sha256"]}\0'
            for f in manifest["files"]
        ).encode()
        manifest["bundleId"] = hashlib.sha256(records).hexdigest()
        manifest_path.write_text(json.dumps(manifest, indent=2) + "\n")
        PY
      '';
in
appimageTools.wrapAppImage {
  inherit pname version;
  contents = patched;

  extraInstallCommands = ''
    mkdir -p "$out/share/applications"
    cat > "$out/share/applications/${pname}.desktop" <<'DESKTOP'
    [Desktop Entry]
    Type=Application
    Name=Codex Web GPT
    Comment=ChatGPT Web models for Codex
    Exec=codex-web-gpt
    Icon=codex-web-gpt
    Terminal=false
    Categories=Development;
    StartupWMClass=codex-web-gpt
    DESKTOP

    icon="$(find ${patched} -type f -path '*/512x512/apps/*.png' -print -quit)"
    if [ -n "$icon" ]; then
      install -Dm644 "$icon" "$out/share/icons/hicolor/512x512/apps/${pname}.png"
    fi
  '';

  meta = {
    description = "Use ChatGPT Web models in Codex";
    homepage = "https://github.com/miuuyy/codex-chatgpt-web";
    license = lib.licenses.mit;
    mainProgram = "codex-web-gpt";
    platforms = [ "x86_64-linux" ];
  };
}
