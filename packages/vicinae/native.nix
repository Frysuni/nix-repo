{
  lib,
  stdenv,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  qt6,
  kdePackages,
  libglvnd,
  libqalculate,
  libxcb,
  libxkbcommon,
  nodejs,
  openssl,
  openssl_4_1,
  pulseaudio,
  udev,
  vulkan-loader,
  wayland,
  xcbutilkeysyms,
  source,
}:

stdenvNoCC.mkDerivation {
  pname = "vicinae";
  inherit (source) version;
  src = fetchurl { inherit (source) url hash; };
  sourceRoot = ".";
  nativeBuildInputs = [
    autoPatchelfHook
    qt6.wrapQtAppsHook
  ];
  buildInputs = [
    stdenv.cc.cc.lib
    qt6.qtbase
    qt6.qtdeclarative
    qt6.qtimageformats
    qt6.qtmultimedia
    qt6.qtsvg
    qt6.qtwayland
    kdePackages.layer-shell-qt
    kdePackages.qtkeychain
    kdePackages.syntax-highlighting
    libglvnd
    libqalculate
    libxcb
    libxkbcommon
    openssl
    openssl_4_1
    udev
    vulkan-loader
    wayland
    xcbutilkeysyms
  ];
  dontBuild = true;
  dontStrip = true;
  dontWrapQtApps = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -r bin libexec share "$out/"
    runHook postInstall
  '';

  postFixup = ''
    wrapQtApp "$out/libexec/vicinae/vicinae-server" \
      --prefix PATH : ${
        lib.makeBinPath [
          nodejs
          pulseaudio
        ]
      }
  '';

  meta = {
    description = "Desktop launcher with native Wayland support";
    homepage = "https://github.com/vicinaehq/vicinae";
    license = lib.licenses.gpl3Only;
    mainProgram = "vicinae";
    platforms = [ "x86_64-linux" ];
  };
}
