{
  description = "Development environment for garmin-otp-authenticator";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      connectiq = pkgs.callPackage ./nix/connectiq.nix { };
    in
    {
      packages.${system} = {
        inherit (connectiq) ciq-tools connect-iq-sdk-manager;
        default = connectiq.ciq-tools;
      };

      devShells.${system}.default = pkgs.mkShell {
        name = "garmin-otp-authenticator";
        packages = [
          connectiq.ciq-tools
          connectiq.connect-iq-sdk-manager
          pkgs.just
          # Interact with the simulator, e.g. on a ciq-headless display
          pkgs.xdotool
          pkgs.imagemagick
        ];
        shellHook = ''
          # Use SDKs and devices from a project-local .Garmin/, if present
          if [ -d "$PWD/.Garmin" ]; then
            export CIQ_USER_HOME="$PWD"
          fi
          # Welcome banner with the most important commands, see justfile
          if [ -z "''${CI:-}" ] && [ -f "$PWD/justfile" ]; then
            just >&2
          fi
        '';
      };
    };
}
