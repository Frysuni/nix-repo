{
  lib,
  callPackage,
  fetchurl,
  appimageTools,
  runtimeShell,
  source,
}:
if lib.hasSuffix ".tar.gz" source.url then
  callPackage ./native.nix { inherit source; }
else
  let
    pname = "vicinae";
    inherit (source) version;
    contents = appimageTools.extract {
      inherit pname version;
      src = fetchurl { inherit (source) url hash; };
    };
  in
  appimageTools.wrapAppImage {
    inherit pname version contents;
    chdirToPwd = false;

    extraInstallCommands = ''
      mkdir -p "$out/share" "$out/libexec/vicinae"
      cp -r ${contents}/usr/share/{applications,icons} "$out/share/"
      helper=${contents}/usr/libexec/vicinae/vicinae-browser-link
      test -x "$helper"
      cat > "$out/libexec/vicinae/vicinae-browser-link" <<EOF
      #!${runtimeShell}
      export APPIMAGE_DEBUG_EXEC="$helper"
      exec "$out/bin/vicinae"
      EOF
      chmod +x "$out/libexec/vicinae/vicinae-browser-link"
    '';

    meta = {
      description = "Desktop launcher with native Wayland support";
      homepage = "https://github.com/vicinaehq/vicinae";
      license = lib.licenses.gpl3Only;
      mainProgram = "vicinae";
      platforms = [ "x86_64-linux" ];
    };
  }
