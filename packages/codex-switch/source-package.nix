{
  rustPlatform,
  fetchzip,
  source,
}:
let
  src = fetchzip { inherit (source) url hash; };
in
rustPlatform.buildRustPackage {
  pname = "codex-switch";
  inherit (source) version;
  inherit src;
  cargoLock.lockFile = "${src}/Cargo.lock";
  doCheck = false;
  postInstall = ''
    install -Dm644 LICENSE "$out/share/licenses/codex-switch/LICENSE"
  '';
  meta.mainProgram = "codex-switch";
}
