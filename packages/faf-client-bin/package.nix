{
  lib,

  fetchurl,
  autoPatchelfHook,
  jsoncpp,
  cryptopp,
  stdenv,
  stdenvNoCC,
  makeWrapper,
  makeDesktopItem,
  openjdk21,
  openjdk25,
  xrandr,
  libx11,
  libxtst,
  libxxf86vm,
  libGL,
  gtk3,
  glib,
  alsa-lib,
  fontconfig,
  freetype,
  pango,
  coreutils,
  pciutils,
  util-linux,
  source,
  python3,
}:
let
  pname = "faf-client-bin";
  head = source.kind == "head";

  meta = {
    description = "Official client for Forged Alliance Forever";
    homepage = "https://github.com/FAForever/downlords-faf-client";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ chayleaf ];
    mainProgram = "faf-client";
  };

  icon = "faf-client";
  iconHashes = {
    "256" = "0zc2npsiqanw1kwm78n25g26f9f0avr9w05fd8aisk191zi7mj5r";
    "128" = "0gcxvvxpkrjrxz43jjw71pmppap361zzz76pad5slqyl5p506n1a";
    "64" = "09mi8k36xzk0sfp1wfzhhzavnwgwki4ziidjkv9z3p5vb6vkdc6j";
    "48" = "1kgjgk4h02nlwrwqf5l4laww28sgz3ywrzffkx1zzwwwxdfxb2fc";
    "32" = "1ra5b1z6f39f7mdnphz6v6lkxfjpw56k44z91mn1n58pvkzdf22r";
    "16" = "0sp7k88h1kq6bz8rvz8hyd9dgxbl5db6q1f9ypg3dkg03fh53rjw";
  };
  icons = builtins.mapAttrs (
    k: v:
    fetchurl {
      name = "faf-client-${k}.png";
      url = "https://github.com/FAForever/downlords-faf-client/raw/11f5d9a7a728883374510cdc0bec51c9aa4126d7/src/media/appicon/${k}.png";
      sha256 = v;
    }
  ) iconHashes;
  desktopItem = makeDesktopItem {
    inherit icon;
    name = "faf-client";
    exec = "faf-client";
    comment = meta.description;
    desktopName = "Forged Alliance Forever";
    categories = [ "Game" ];
    keywords = [
      "FAF"
      "Supreme Commander"
    ];
  };

  path = [
    # uname
    coreutils
    # lspci
    pciutils
  ]
  ++ lib.optionals stdenvNoCC.hostPlatform.isLinux [
    # lsblk
    util-linux
    xrandr
  ];

  libs = [
    alsa-lib
    fontconfig
    freetype
    glib
    gtk3
    libGL
    pango
    libx11
    libxtst
    libxxf86vm
  ];
in
stdenvNoCC.mkDerivation rec {
  inherit pname meta desktopItem;
  inherit (source) version;
  src = fetchurl { inherit (source) url hash; };

  openjdk = if head || lib.versionAtLeast version "2025.9.3" then openjdk25 else openjdk21;

  preferLocalBuild = true;
  nativeBuildInputs = [ makeWrapper ] ++ lib.optional head autoPatchelfHook;
  buildInputs = lib.optionals head [
    jsoncpp
    cryptopp
    stdenv.cc.cc.lib
  ];

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/lib/faf-client" "$out/bin"
    ${
      if head then
        ''
          cp -r lib natives steam_appid.txt "$out/lib/faf-client/"
          ln -s ../natives/faf-uid "$out/lib/faf-client/lib/faf-uid"
          wrapProgram "$out/lib/faf-client/natives/faf-uid" --suffix PATH : ${lib.makeBinPath path}

          makeWrapper ${openjdk}/bin/java "$out/bin/faf-client" \
            --chdir "$out/lib/faf-client" \
            --run 'export LOG_DIR="''${LOG_DIR:-$HOME/.faforever/logs}"' \
            --run 'export FAF_JFX_CACHE="''${XDG_CACHE_HOME:-$HOME/.cache}/openjfx"' \
            --suffix LD_LIBRARY_PATH : ${lib.makeLibraryPath libs} \
            --add-flags "-Xmx712m -XX:ConcGCThreads=1 -XX:ParallelGCThreads=1 -XX:+UseG1GC -XX:+HeapDumpOnOutOfMemoryError" \
            --add-flags "-Djava.net.preferIPv4Stack=true -DnativeDir=$out/lib/faf-client/natives -Dprism.forceGPU=true" \
            --add-flags "-Djava.library.path=$out/lib/faf-client/lib --add-opens=java.base/java.lang=ALL-UNNAMED" \
            --add-flags '-Djavafx.cachedir="$FAF_JFX_CACHE"' \
            --add-flags "-classpath '$out/lib/faf-client/lib/*' com.faforever.client.Main"
          install -Dm644 LICENSE "$out/share/licenses/faf-client/LICENSE"
        ''
      else
        ''
          cp -rf * .install4j $out/lib/faf-client

          makeWrapper $out/lib/faf-client/faf-client $out/bin/faf-client \
            --chdir $out/lib/faf-client \
            --set-default INSTALL4J_ADD_VM_PARAMS '~/.cache/openjfx' \
            --set-default LOG_DIR '~/.faforever/logs' \
            --set INSTALL4J_JAVA_HOME ${openjdk} \
            --suffix PATH : ${lib.makeBinPath path} \
            --suffix LD_LIBRARY_PATH : ${lib.makeLibraryPath libs}
          sed -i "s#'~/.faforever/logs'#"'"$HOME/.faforever/logs"#' $out/bin/faf-client
          sed -i "s#'~/.cache/openjfx'#"'"-Djavafx.cachedir=''${XDG_CACHE_HOME:-$HOME/.cache}/openjfx"#' $out/bin/faf-client

          rm $out/lib/faf-client/natives/faf-uid.exe
          ln -s ../natives/faf-uid $out/lib/faf-client/lib/faf-uid
        ''
    }
    cp ${./faf-client-setup.py} $out/bin/faf-client-setup
    chmod +x $out/bin/faf-client-setup
    sed -i '1,2c\#!${
      python3.withPackages (ps: [
        ps.vdf
        ps.xdg
      ])
    }/bin/python3' "$out/bin/faf-client-setup"

    mkdir -p $out/share
    cp -r ${desktopItem}/share/* $out/share/
    ${
      if head then
        ''
          for file in icons/*.png; do
            size="$(basename "$file" .png)"
            install -Dm644 "$file" "$out/share/icons/hicolor/''${size}x''${size}/apps/${icon}.png"
          done
        ''
      else
        lib.concatStringsSep "\n" (
          lib.mapAttrsToList (
            res: file:
            let
              dir = "$out/share/icons/hicolor/${res}x${res}/apps";
            in
            ''
              mkdir -p ${dir}
              cp ${file} ${dir}/${icon}.png
            ''
          ) icons
        )
    }

    runHook postInstall
  '';

}
