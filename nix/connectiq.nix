# Run the Garmin Connect IQ SDK from a nix devshell, without docker.
#
# The SDK itself is not packaged: SDKs and devices are downloaded into
# ~/.Garmin (or $CIQ_USER_HOME/.Garmin) with connect-iq-sdk-manager, as they
# require accepting a license and (for devices) a Garmin account.
#
# The SDK targets Ubuntu, so its tools are run through the 'ciq' multi-call
# wrapper (see ciq.sh) which patches the native executables on first use to
# work with the libraries provided here.
{ lib
, stdenv
, stdenvNoCC
, fetchurl
, writeShellApplication
, makeFontsConf
, runCommand
  # runtime
, coreutils
, findutils
, gnused
, util-linux
, gawk
, patchelf
, jdk21
, xvfb
, dejavu_fonts
, librsvg
, gsettings-desktop-schemas
  # libraries needed by the native SDK executables (simulator, shell, monkeymotion)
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
, libusb1
, libx11
, libxext
, libxkbcommon
, libxxf86vm
, pango
, systemdLibs
, zlib
}:

let
  simulatorLibraries = [
    stdenv.cc.libc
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
    libusb1
    libx11
    libxext
    libxkbcommon
    libxxf86vm
    pango
    systemdLibs # libudev
    zlib
  ];

  # Helper to rename symbols in / list symbols of the native SDK executables.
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
      gnused
      util-linux
      gawk
      patchelf
      stdenv.cc
      ciq-elfpatch
      xvfb
    ];
    runtimeEnv = {
      CIQ_JAVA_DIR = "${java}/bin";
      CIQ_INTERPRETER = stdenv.cc.bintools.dynamicLinker;
      CIQ_LIBRARY_PATH = lib.makeLibraryPath simulatorLibraries;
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
    "monkeymotion"
    "simulator"
    "ciq-headless"
  ];
in
{
  inherit ciq ciq-elfpatch;

  ciq-tools = runCommand "ciq-tools" { } ''
    mkdir -p $out/bin
    ln -s ${ciq}/bin/ciq $out/bin/ciq
    ${lib.concatMapStrings (c: ''
      ln -s ${ciq}/bin/ciq $out/bin/${c}
    '') commands}
  '';

  # CLI to download SDKs and devices (instead of Garmin's GUI SDK manager),
  # managing .Garmin/ in $CIQ_USER_HOME like the 'ciq' tools.
  connect-iq-sdk-manager = writeShellApplication {
    name = "connect-iq-sdk-manager";
    text = ''
      HOME="''${CIQ_USER_HOME:-$HOME}" exec ${lib.getExe connect-iq-sdk-manager-unwrapped} "$@"
    '';
  };
}
