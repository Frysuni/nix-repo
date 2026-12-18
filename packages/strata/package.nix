{
  lib,
  pkgs,
  source,
}:

let
  inherit (source) version;

  # GStreamer runtime.
  #
  # gst-plugins-base нужен не только для кодеков:
  # Strata 0.19 использует GStreamer appsrc/raw audio непосредственно.
  gstPlugins = with pkgs.gst_all_1; [
    gst-plugins-base
    gst-plugins-good
    gst-libav
  ];

  # ВАЖНО:
  #
  # Часть этих программ Strata запускает извне.
  # v0.19.0 для host-side helper'ов намеренно НЕ доверяет $PATH,
  # а ищет их в /run/current-system/sw/bin и других trusted roots.
  #
  # Поэтому этот набор ниже добавляется не только в wrapper,
  # но и в environment.systemPackages.
  runtimeTools = with pkgs; [
    # Обязателен для sandboxed previews.
    bubblewrap

    # Strata требует tar для ряда операций и ищет его как trusted helper.
    gnutar
    util-linux
    coreutils

    # Video/audio previews + metadata.
    ffmpeg
    ffmpegthumbnailer

    # Более полная поддержка изображений / RAW.
    imagemagick
    libraw

    # Извлечение иконок из AppImage.
    squashfsTools

    # Desktop/XDG integration.
    xdg-utils
  ];

  strata = pkgs.stdenv.mkDerivation {
    pname = "strata";
    inherit version;

    src = pkgs.fetchurl { inherit (source) url hash; };

    nativeBuildInputs = with pkgs; [
      autoPatchelfHook
      wrapGAppsHook4
    ];

    # Dynamic libraries required by the official release binary.
    #
    # autoPatchelfHook rewrites the normal Linux ELF interpreter/RPATH
    # to the appropriate objects in /nix/store.
    buildInputs =
      with pkgs;
      [
        glib
        gtk4
        gtksourceview5

        cairo
        pango
        gdk-pixbuf
        fontconfig
        poppler
        librsvg
        oniguruma
        adwaita-icon-theme

        wayland
        libxkbcommon

        # Strata builds both Wayland and X11 GDK support.
        libx11
        libxcursor
        libxi
        libxrandr

        # Useful for binaries containing C/C++ dependencies such as unrar.
        stdenv.cc.cc.lib

        gst_all_1.gstreamer
      ]
      ++ gstPlugins;

    # Rune loads these libraries by name instead of linking them directly.
    runtimeDependencies = with pkgs; [
      wayland
      libxkbcommon
      vulkan-loader
      fontconfig
      libpulseaudio
      alsa-lib
      libx11
      libxcursor
      libxi
      libxrandr
      libxcb
    ];

    installPhase = ''
      runHook preInstall

      install -Dm755 \
        strata \
        "$out/bin/strata"

      install -Dm644 \
        io.github.lgse.Strata.svg \
        "$out/share/icons/hicolor/scalable/apps/io.github.lgse.Strata.svg"

      install -Dm644 \
        io.github.lgse.Strata.desktop \
        "$out/share/applications/io.github.lgse.Strata.desktop"

      # Use the exact Nix-store binary rather than relying on launcher PATH.
      substituteInPlace \
        "$out/share/applications/io.github.lgse.Strata.desktop" \
        --replace-fail \
        "Exec=strata %U" \
        "Exec=$out/bin/strata %U"

      # Keep FileManager1 service as an INACTIVE template.
      #
      # Do NOT put this under share/dbus-1/services automatically,
      # because KDE/Dolphin can already provide org.freedesktop.FileManager1.
      if [ -f io.github.lgse.Strata.FileManager1.service ]; then
        install -Dm644 \
          io.github.lgse.Strata.FileManager1.service \
          "$out/share/strata/io.github.lgse.Strata.FileManager1.service"

        substituteInPlace \
          "$out/share/strata/io.github.lgse.Strata.FileManager1.service" \
          --replace-fail \
          "Exec=/usr/bin/strata " \
          "Exec=$out/bin/strata "
      fi

      # Useful for knowing exactly which upstream commit built the binary.
      if [ -f SOURCE_COMMIT ]; then
        install -Dm644 \
          SOURCE_COMMIT \
          "$out/share/strata/SOURCE_COMMIT"
      fi

      for notice in LICENSE THIRD_PARTY_LICENSES.md UnRAR.txt; do
        if [ -f "$notice" ]; then
          install -Dm644 -t "$out/share/licenses/strata" "$notice"
        fi
      done

      runHook postInstall
    '';

    # wrapGAppsHook4 sets up GTK/GIO/GdkPixbuf/etc.
    #
    # Explicitly provide GStreamer plugin discovery because on NixOS
    # plugins do not live in a global /usr/lib/gstreamer-1.0 directory.
    #
    # Host-side helpers are exported separately for the NixOS module.
    preFixup = ''
      gappsWrapperArgs+=(
        --prefix PATH : "${lib.makeBinPath runtimeTools}"
        --set STRATA_SANDBOX_ROOT /nix/store
        --set STRATA_SANDBOX_PATH "${lib.makeBinPath runtimeTools}"
        --set STRATA_SANDBOX_PRLIMIT "${pkgs.util-linux}/bin/prlimit"
        --set STRATA_SANDBOX_GDK_PIXBUF_MODULE_FILE "${pkgs.librsvg}/lib/gdk-pixbuf-2.0/2.10.0/loaders.cache"
        --prefix GST_PLUGIN_SYSTEM_PATH_1_0 : "${
          lib.makeSearchPathOutput "lib" "lib/gstreamer-1.0" gstPlugins
        }"
      )
    '';

    passthru.hostTools = runtimeTools;

    meta = {
      description = "Fast, keyboard-first file manager for modern Linux desktops";
      homepage = "https://github.com/lgse/strata";
      license = lib.licenses.mit;
      mainProgram = "strata";
      platforms = [ "x86_64-linux" ];
    };
  };

  strataDesktop = pkgs.makeDesktopItem {
    name = "io.github.lgse.Strata";
    desktopName = "Strata";
    genericName = "File Manager";
    comment = "Fast file manager for Linux";

    exec = "${strata}/bin/strata %U";

    # Пока используем стандартную иконку файлового менеджера.
    # Она точно есть практически в любой Plasma icon theme.
    icon = "system-file-manager";

    terminal = false;

    categories = [
      "System"
      "FileTools"
      "FileManager"
    ];

    mimeTypes = [
      "inode/directory"
    ];

    startupNotify = true;
  };

in
strata
