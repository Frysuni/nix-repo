{
  lib,
  pkgs,
  source,
  liberica,
}:

let
  # Use the AUR package metadata to find BellSoft's binary release.
  metadata = lib.splitString "\n" (builtins.readFile "${liberica}/.SRCINFO");
  field =
    name:
    let
      prefix = "\t${name} = ";
    in
    lib.removePrefix prefix (
      lib.findFirst (lib.hasPrefix prefix) (throw "Missing ${name} in Liberica metadata") metadata
    );
  archive = field "source_x86_64";

  # BellSoft Full includes JavaFX 8.
  libericaJre8Full = pkgs.stdenvNoCC.mkDerivation {
    pname = "liberica-jre8-full";
    version = lib.replaceStrings [ "+" ] [ "-" ] (field "pkgver");

    src =
      assert lib.hasPrefix "https://download.bell-sw.com/java/" archive;
      pkgs.fetchurl {
        url = archive;
        sha1 = field "sha1sums_x86_64";
      };

    nativeBuildInputs = [ pkgs.autoPatchelfHook ];
    buildInputs = with pkgs; [
      alsa-lib
      fontconfig
      freetype
      glib
      gtk3
      libGL
      libx11
      libxext
      libxi
      libxrender
      libxtst
      libxxf86vm
      zlib
    ];

    autoPatchelfIgnoreMissingDeps = [
      "libavcodec.so.54"
      "libavcodec.so.56"
      "libavcodec.so.57"
      "libavcodec.so.58"
      "libavcodec.so.59"
      "libavcodec.so.60"
      "libavcodec-ffmpeg.so.56"
      "libavformat.so.54"
      "libavformat.so.56"
      "libavformat.so.57"
      "libavformat.so.58"
      "libavformat.so.59"
      "libavformat.so.60"
      "libavformat-ffmpeg.so.56"
    ];

    installPhase = ''
      runHook preInstall
      mkdir -p "$out"
      cp -r jre/. "$out/"
      find "$out/lib" -name libglassgtk2.so -delete
      mkdir -p "$out/lib/fonts"
      ln -s ${pkgs.dejavu_fonts}/share/fonts/truetype/DejaVu/*.ttf "$out/lib/fonts/"
      runHook postInstall
    '';
  };

  launcher = pkgs.writeShellApplication {
    name = "onlinefix-linux-launcher";
    runtimeInputs = with pkgs; [
      aria2
      ffmpeg
      icoextract
      steam-run
      unrar
      winetricks
    ];
    text = ''
      export GDK_BACKEND=x11
      # JavaFX probes GTK by library name before loading libglassgtk3.
      export LD_LIBRARY_PATH="${lib.makeLibraryPath [ pkgs.gtk3 ]}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

      if printf '%s' "''${LANG:-}" | grep -q '^tr_TR'; then
        export LANG="en_US.UTF-8"
      fi

      exec ${pkgs.steam-run}/bin/steam-run ${libericaJre8Full}/bin/java \
        -Djdk.gtk.version=3 \
        -Dprism.forceGPU=true \
        -jar ${pkgs.fetchurl { inherit (source) url hash; }} "$@"
    '';
  };
  desktop = pkgs.makeDesktopItem {
    name = "onlinefix-linux-launcher";
    desktopName = "OnlineFix Linux Launcher";
    genericName = "Launch OnlineFixes on Linux";
    exec = "onlinefix-linux-launcher";
    categories = [
      "Game"
      "Network"
    ];
  };
in
pkgs.symlinkJoin {
  name = "onlinefix-linux-launcher-${source.version}";
  paths = [
    launcher
    desktop
  ];
  meta.mainProgram = "onlinefix-linux-launcher";
  inherit (source) version;
}
