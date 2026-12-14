{
  description = "wardn - now part of valt: shows the valt command for a wardn command";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-26.05-darwin";
    flake-utils.url = "github:numtide/flake-utils";
    rayvn = {
      url = "github:phoggy/rayvn";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-utils.follows = "flake-utils";
    };
    valt = {
      url = "github:phoggy/valt";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-utils.follows = "flake-utils";
      inputs.rayvn.follows = "rayvn";
    };
  };

  outputs = { self, nixpkgs, flake-utils, rayvn, valt }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        rayvnPkg = rayvn.packages.${system}.default;
        valtPkg = valt.packages.${system}.default;

        # Runtime dependencies: valt, so that installing or upgrading wardn brings the valt it points to
        runtimeDeps = [
          pkgs.bash
          rayvnPkg
          valtPkg
        ];

        wardn = pkgs.stdenv.mkDerivation {
          pname = "wardn";
          version = "0.4.0";
          src = self;

          nativeBuildInputs = [ pkgs.makeWrapper ];

          dontBuild = true;

          installPhase = ''
            runHook preInstall

            # Install bin/
            install -Dm755 bin/wardn "$out/bin/wardn"

            # Install rayvn.pkg with version metadata
            mkdir -p "$out/share/wardn"
            sed '/^projectVersion=/d; /^projectReleaseDate=/d; /^projectFlake=/d; /^projectBuildRev=/d; /^projectNixpkgsRev=/d' \
                rayvn.pkg > "$out/share/wardn/rayvn.pkg"
            cat >> "$out/share/wardn/rayvn.pkg" <<EOF

# Version metadata (added by Nix build)
projectVersion='$version'
projectReleaseDate='$(date "+%Y-%m-%d %H:%M:%S %Z")'
projectFlake='github:phoggy/wardn/v$version'
projectBuildRev='${self.shortRev or "dev"}'
projectNixpkgsRev='${nixpkgs.shortRev}'
EOF

            # Wrap wardn with runtime dependencies on PATH.
            # Include $out/bin so rayvn.up can find 'rayvn.up' and 'wardn' via
            # PATH lookup for project root resolution.
            wrapProgram "$out/bin/wardn" \
              --prefix PATH : "$out/bin:${pkgs.lib.makeBinPath runtimeDeps}"

            runHook postInstall
          '';

          # patchShebangs rewrites #!/usr/bin/env bash to the non-interactive
          # bash, which lacks builtins like compgen. Restore the shebangs so
          # they resolve via PATH, where the wrapper provides bash-interactive.
          postFixup = ''
            for f in "$out/bin/.wardn-wrapped"; do
              if [ -f "$f" ]; then
                sed -i "1s|^#\\!.*/bin/bash.*|#!/usr/bin/env bash|" "$f"
              fi
            done
          '';

          meta = with pkgs.lib; {
            description = "Now part of valt: shows the valt command for a wardn command";
            homepage = "https://github.com/phoggy/wardn";
            license = licenses.gpl3Only;
            platforms = platforms.unix;
          };
        };

      in
      {
        packages = {
          default = wardn;
          wardn = wardn;
          restore = wardn; # for the restore command that earlier versions documented
        };

        apps = {
          default = {
            type = "app";
            program = "${wardn}/bin/wardn";
          };
          wardn = {
            type = "app";
            program = "${wardn}/bin/wardn";
          };
          restore = {
            type = "app";
            program = "${wardn}/bin/wardn";
          };
        };

        devShells.default = pkgs.mkShell {
          buildInputs = runtimeDeps ++ [
            pkgs.shellcheck
          ];
          shellHook = ''
            export PATH="${self}/bin:$PATH"
            [[ $- == *i* ]] && echo "wardn dev shell ready"
          '';
        };
      }
    );
}
