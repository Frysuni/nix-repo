{
  lib,
  pkgs,
  source,
}:

let
  # AUR liberica-jdk-8-full-bin at 11242b667d1915e46436c4c19002c86f8e5ed701.
  javaVersion = "8u514+5";
  runtimePkgs = import pkgs.path {
    inherit (pkgs.stdenv.hostPlatform) system;
    overlays = [ (_: _: { inherit (pkgs) buildFHSEnv; }) ];
    config.allowUnfreePredicate =
      pkg:
      builtins.elem (lib.getName pkg) [
        "unrar"
        "steam-run"
        "steam"
        "steam-unwrapped"
      ];
  };

  # BellSoft Full includes JavaFX 8.
  libericaJre8Full = pkgs.stdenvNoCC.mkDerivation {
    pname = "liberica-jre8-full";
    version = lib.replaceStrings [ "+" ] [ "-" ] javaVersion;

    src = pkgs.fetchurl {
      url = "https://download.bell-sw.com/java/${javaVersion}/bellsoft-jdk${javaVersion}-linux-amd64-full.tar.gz";
      sha1 = "a611d052fc5dc3171e8c4d6e12fbe42af2b8c367";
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
      runtimePkgs.steam-run
      runtimePkgs.unrar
      winetricks
    ];
    text = ''
      export GDK_BACKEND=x11
      # JavaFX probes GTK by library name before loading libglassgtk3.
      export LD_LIBRARY_PATH="${lib.makeLibraryPath [ pkgs.gtk3 ]}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

      if printf '%s' "''${LANG:-}" | grep -q '^tr_TR'; then
        export LANG="en_US.UTF-8"
      fi

      cd "$HOME"
      # The launcher reads its PID file before writing it on first startup.
      exec ${runtimePkgs.steam-run}/bin/steam-run ${pkgs.runtimeShell} \
        -c 'touch /tmp/ofllpid && exec "$@"' -- ${libericaJre8Full}/bin/java \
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
