{
  description = "Developer CLI tools and Home Manager profiles";

  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixpkgs-26.11/nixexprs.tar.zst";
    home-manager.url = "git+https://github.com/nix-community/home-manager.git?ref=release-26.11";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    # Keep mise at the same release on both supported platforms.
    mise-release = {
      url = "tarball+https://mise.jdx.dev/v2026.12.7/mise-v2026.12.7-linux-x64.tar.gz";
      flake = false;
    };
    mise-darwin = {
      url = "tarball+https://mise.jdx.dev/v2026.12.7/mise-v2026.12.7-macos-arm64.tar.gz";
      flake = false;
    };
  };

  outputs = { nixpkgs, home-manager, mise-release, mise-darwin, ... }:
    let
      miseSources = {
        x86_64-linux = mise-release;
        aarch64-darwin = mise-darwin;
      };
      toolsFor = pkgs:
        let
          mise = pkgs.stdenvNoCC.mkDerivation {
            pname = "mise";
            version = "2026.12.7";
            src = miseSources.${pkgs.stdenv.hostPlatform.system};
            dontUnpack = true;
            nativeBuildInputs = nixpkgs.lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.autoPatchelfHook ];
            buildInputs = nixpkgs.lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.stdenv.cc.cc.lib ];
            installPhase = ''
              runHook preInstall
              install -Dm755 "$src/bin/mise" "$out/bin/mise"
              runHook postInstall
            '';
          };
        in {
          inherit mise;
          packages = [ pkgs.gh pkgs.jq pkgs.git pkgs.direnv pkgs.ripgrep mise ];
        };

      # Agent CLIs: one declaration (agents.toml) shared with Git Bash machines.
      agents = builtins.fromTOML (builtins.readFile ./agents.toml);
      agentPlatforms = {
        x86_64-linux = "linux-x64";
        aarch64-darwin = "darwin-arm64";
      };
      agentSourcesFor = pkgs:
        let key = agentPlatforms.${pkgs.stdenv.hostPlatform.system};
        in {
          codex = pkgs.fetchurl {
            name = "codex-package-${agents.codex.version}-${key}.tar.gz";
            inherit (agents.codex.${key}) url sha256;
          };
          claude = pkgs.fetchurl {
            name = "claude-${agents.claude.version}-${key}";
            inherit (agents.claude.${key}) url sha256;
          };
        };

      machine = let
        home = builtins.getEnv "HOME";
        xdgConfig = builtins.getEnv "XDG_CONFIG_HOME";
        configDir = if xdgConfig == "" then "${home}/.config" else xdgConfig;
        machineFile = "${configDir}/dotfiles/machine.nix";
      in
        if builtins.pathExists machineFile then import machineFile
        else throw "Create dotfiles/machine.nix under your user configuration directory and evaluate with --impure.";

      mkHomeConfiguration = { system, machine }:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          tools = toolsFor pkgs;
          agentSources = agentSourcesFor pkgs;
          syncPath = nixpkgs.lib.makeBinPath (with pkgs; [ coreutils gnutar gzip gawk gnused jq curl ]);
        in home-manager.lib.homeManagerConfiguration {
          inherit pkgs;
          modules = [({ config, lib, ... }: {
            home = {
              inherit (machine) username homeDirectory;
              stateVersion = "26.11";
              packages = tools.packages;
              file.".local/share/dotfiles/bin".source = "${config.home.path}/bin";
              # Installs the hash-pinned agent releases into their official
              # versioned layouts and switches the links (see agents-sync).
              activation.agentClis = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
                ( PATH="${syncPath}:$PATH"
                  run ${pkgs.bash}/bin/bash ${./bin/agents-sync} --manifest ${./agents.toml} \
                    --codex-archive ${agentSources.codex} --claude-binary ${agentSources.claude} )
              '';
            };
          })];
        };
    in {
      lib = { inherit mkHomeConfiguration agents; };
      homeConfigurations = {
        linux = mkHomeConfiguration { system = "x86_64-linux"; inherit machine; };
        darwin = mkHomeConfiguration { system = "aarch64-darwin"; inherit machine; };
      };
      devShells = nixpkgs.lib.genAttrs (builtins.attrNames miseSources) (system:
        let pkgs = nixpkgs.legacyPackages.${system};
        in { default = pkgs.mkShell { packages = (toolsFor pkgs).packages; }; }
      );
    };
}
