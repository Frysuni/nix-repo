{
  lib,
  stdenv,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  dbus,
  openssl,
  openssh,
  sqlite,
  zlib,
  source,
}:

stdenvNoCC.mkDerivation {
  pname = "sshub";
  inherit (source) version;
  src = fetchurl { inherit (source) url hash; };
  sourceRoot = ".";
  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];
  buildInputs = [
    dbus
    openssl
    sqlite
    stdenv.cc.cc.lib
    zlib
  ];
  dontBuild = true;
  dontStrip = true;
  dontGzipMan = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 bin/sshub "$out/bin/sshub"
    cp -r share "$out/share"
    runHook postInstall
  '';

  postFixup = ''
    wrapProgram "$out/bin/sshub" --set SSHUB_INSTALL_CHANNEL nix \
      --suffix PATH : ${lib.makeBinPath [ openssh ]}
  '';

  meta = {
    description = "TUI SSH host launcher, tunnels and key manager";
    homepage = "https://sshub.petruha.uk";
    license = lib.licenses.agpl3Plus;
    mainProgram = "sshub";
  };
}
