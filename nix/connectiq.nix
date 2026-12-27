# Run the Garmin Connect IQ SDK from a nix devshell, without docker.
#
# The SDK is built for Ubuntu, so its native executables (simulator, shell,
# monkeymotion) are patched at build time to use libraries from nixpkgs. The
# SDK tools are run through the 'ciq' multi-call wrapper (see ciq.sh), which
# sets up their environment and manages the simulator.
#
# Devices are not packaged, as downloading them requires a Garmin account:
# they are downloaded into $CIQ_USER_HOME/.Garmin (or ~/.Garmin) with
# connect-iq-sdk-manager.
{ lib
, stdenv
, stdenvNoCC
, fetchurl
, unzip
, autoPatchelfHook
, writeShellApplication
, makeFontsConf
, runCommand
  # runtime
, coreutils
, findutils
, gnugrep
, gnused
, util-linux
, gawk
, jdk21
, xvfb
, dejavu_fonts
, librsvg
, gsettings-desktop-schemas
  # libraries needed by the native SDK executables
, at-spi2-core
, cairo
, expat
, fontconfig
, freetype
, gdk-pixbuf
, glib
, gtk3
, libjpeg8
, libpng
, libsecret
, libsm
, libsoup_3
, libusb1
, libx11
, libxext
, libxkbcommon
, libxxf86vm
, pango
, systemdLibs
, webkitgtk_4_1
, zlib
}:

let
  # Helper to hide symbols embedded in the native SDK executables.
  ciq-elfpatch = stdenv.mkDerivation {
    name = "ciq-elfpatch";
    src = ./ciq-elfpatch.c;
    dontUnpack = true;
    buildPhase = ''
      $CC -O2 -Wall -Werror -o ciq-elfpatch $src
    '';
    installPhase = ''
      install -Dm755 ciq-elfpatch $out/bin/ciq-elfpatch
    '';
  };

  connectiq-sdk = stdenv.mkDerivation rec {
    pname = "connectiq-sdk";
    version = "9.3.1";
    # Releases are listed in https://developer.garmin.com/downloads/connect-iq/sdks/sdks.json
    src = fetchurl {
      url = "https://developer.garmin.com/downloads/connect-iq/sdks/connectiq-sdk-lin-${version}-2026-12-07-7ab200325.zip";
      hash = "sha256-NUe7VDwnahvfmlwoY46+yDy0c82SF0mUwuCCl4gkiPQ=";
    };
    nativeBuildInputs = [ unzip autoPatchelfHook ciq-elfpatch ];
    buildInputs = [
      stdenv.cc.cc.lib # libstdc++, libgcc_s
      at-spi2-core # libatk
      cairo
      expat
      fontconfig
      freetype
      gdk-pixbuf
      glib
      gtk3
      libjpeg8
      libpng
      libsecret
      libsm
      libsoup_3
      libusb1
      libx11
      libxext
      libxkbcommon
      libxxf86vm
      pango
      systemdLibs # libudev
      webkitgtk_4_1
      zlib
    ];
    dontUnpack = true;
    # Scripts get their shebangs patched and native executables their
    # interpreter and libraries (autoPatchelfHook) in the fixup phase.
    installPhase = ''
      runHook preInstall
      mkdir -p $out
      unzip -q $src -d $out
      # Embedded copies of FreeType, libpng and libjpeg, see ciq-elfpatch.c
      for f in $out/bin/*; do
        if isELF "$f"; then
          ciq-elfpatch "$f" FT_ TT_ png_ jpeg_ jinit_ jcopy_ jzero_ jround_ jdiv_
        fi
      done
      runHook postInstall
    '';
    meta = {
      description = "Garmin Connect IQ SDK";
      homepage = "https://developer.garmin.com/connect-iq/sdk/";
      license = lib.licenses.unfree;
      platforms = [ "x86_64-linux" ];
    };
  };

  # Java as used by the SDK scripts, but honoring $HOME (like the native
  # tools) to find .Garmin/ instead of the home directory from /etc/passwd.
  java = writeShellApplication {
    name = "java";
    text = ''
      exec ${jdk21}/bin/java -Duser.home="$HOME" "$@"
    '';
  };

  ciq = writeShellApplication {
    name = "ciq";
    runtimeInputs = [
      coreutils
      findutils
      gnugrep
      gnused
      util-linux
      gawk
      xvfb
    ];
    runtimeEnv = {
      CIQ_SDK = connectiq-sdk;
      CIQ_JAVA_DIR = "${java}/bin";
      CIQ_FONTCONFIG_FILE = makeFontsConf { fontDirectories = [ dejavu_fonts ]; };
      CIQ_GDK_PIXBUF_MODULE_FILE = "${librsvg}/${gdk-pixbuf.moduleDir}.cache";
      CIQ_XDG_DATA_DIRS = lib.concatStringsSep ":" [
        "${gtk3}/share/gsettings-schemas/${gtk3.name}"
        "${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}"
      ];
    };
    text = builtins.readFile ./ciq.sh;
  };

  # https://github.com/lindell/connect-iq-sdk-manager-cli (static Go binary)
  connect-iq-sdk-manager-unwrapped = stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "connect-iq-sdk-manager";
    version = "0.8.4";
    src = fetchurl {
      url = "https://github.com/lindell/connect-iq-sdk-manager-cli/releases/download/v${finalAttrs.version}/connect-iq-sdk-manager-cli_${finalAttrs.version}_Linux_x86_64.tar.gz";
      hash = "sha256-XVe4+c/NAtOz9I4Z1trKBIDkxvYnkm8V2GF++Kb1fgs=";
    };
    sourceRoot = ".";
    installPhase = ''
      install -Dm755 connect-iq-sdk-manager $out/bin/connect-iq-sdk-manager
    '';
    meta.mainProgram = "connect-iq-sdk-manager";
  });

  # Commands provided by 'ciq' (see ciq.sh), named like the SDK tools.
  commands = [
    "barrelbuild"
    "barreltest"
    "connectiq"
    "era"
    "mdd"
    "monkeyc"
    "monkeydo"
    "monkeydoc"
    "monkeygraph"
    "monkeym"
    "monkeymotion"
    "simulator"
    "ciq-headless"
  ];
in
{
  inherit ciq connectiq-sdk;

  ciq-tools = runCommand "ciq-tools" { } ''
    mkdir -p $out/bin
    ln -s ${ciq}/bin/ciq $out/bin/ciq
    ${lib.concatMapStrings (c: ''
      ln -s ${ciq}/bin/ciq $out/bin/${c}
    '') commands}
  '';

  # CLI to download devices (instead of Garmin's GUI SDK manager), managing
  # .Garmin/ in $CIQ_USER_HOME like the 'ciq' tools.
  connect-iq-sdk-manager = writeShellApplication {
    name = "connect-iq-sdk-manager";
    text = ''
      HOME="''${CIQ_USER_HOME:-$HOME}" exec ${lib.getExe connect-iq-sdk-manager-unwrapped} "$@"
    '';
  };
}
