{
  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      source = builtins.fromJSON (builtins.readFile ./source.json);
      upstream = builtins.getFlake "github:Petyok/SSHub/${source.sha}";
      package = upstream.packages.${system}.default;
    in
    {
      packages.${system} = {
        default = package;
        archive = pkgs.runCommand "sshub-linux-x64.tar.gz" { nativeBuildInputs = [ pkgs.patchelf ]; } ''
          mkdir -p bundle/bin
          install -m755 ${package}/bin/.sshub-wrapped bundle/bin/sshub
          cp -rL ${package}/share bundle/share
          chmod -R u+w bundle/share
          install -Dm644 ${upstream.outPath}/LICENSE bundle/share/licenses/sshub/LICENSE
          patchelf --set-interpreter /lib64/ld-linux-x86-64.so.2 --remove-rpath bundle/bin/sshub
          tar --sort=name --mtime=@0 --owner=0 --group=0 -czf "$out" -C bundle bin share
        '';
      };
    };
}
