{ pkgs }:
let
  inherit (pkgs) lib gsettings-desktop-schemas;
  buildPkgs = pkgs.pkgsBuildBuild;
  desktopSchemas = "${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}";

  # GNOME already ships these legacy schemas in its compiled database.
  compiler = buildPkgs.writeShellScriptBin "glib-compile-schemas" ''
    for schema in org.gnome.system.locale.gschema.xml org.gnome.system.proxy.gschema.xml; do
      file="$1/$schema"
      if [[ -L "$file" && "$(readlink -f "$file")" == */share/gsettings-schemas/gsettings-desktop-schemas-*/glib-2.0/schemas/"$schema" ]]; then
        unlink "$file"
      fi
    done
    exec ${buildPkgs.glib.dev}/bin/glib-compile-schemas "$@"
  '';
in
lib.extendMkDerivation {
  constructDrv = pkgs.buildFHSEnv.override {
    callPackage =
      file: args:
      let
        makeEnv = import file;
        # Preserve Nixpkgs' spliced packages and replace only the schema compiler.
        withCompiler = lib.setFunctionArgs (
          inputs:
          makeEnv (
            inputs
            // {
              pkgs = inputs.pkgs // {
                pkgsBuildBuild = inputs.pkgs.pkgsBuildBuild // {
                  glib = inputs.pkgs.pkgsBuildBuild.glib // {
                    dev = compiler;
                  };
                };
              };
            }
          )
        ) (lib.functionArgs makeEnv);
      in
      pkgs.callPackage withCompiler args;
  };
  extendDrvArgs = _: args: {
    profile = (args.profile or "") + ''
      export XDG_DATA_DIRS="$XDG_DATA_DIRS''${XDG_DATA_DIRS:+:}${desktopSchemas}"
    '';
  };
}
