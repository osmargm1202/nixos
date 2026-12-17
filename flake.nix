{
  description = "Modular NixOS flake for orgm";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    # Keep the existing Hyprland plugin ABI while the desktop config uses Hyprlang.
    nixpkgs-2605.url = "github:NixOS/nixpkgs/26f4107e47e3ad0ffd0db220469ba83b6f6d96e8";
    # Native Origin package, isolated from the system package/kernel pin.
    nixpkgs-browser.url = "github:NixOS/nixpkgs/ac588ef1c914865dad517b337ea0eb9694a4021c";
    # Track current Tailscale releases without moving the system off stable.
    nixpkgs-tailscale.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    # Pinned to the nixos-25.11 rev that shipped zen 7.0.10 -- current
    # nixpkgs' zen (7.1.2) dropped linux/of_gpio.h, breaking the NVIDIA
    # driver build. Only linuxPackages_zen is pulled from this input.
    nixpkgs-zen70.url = "github:NixOS/nixpkgs/25f538306313eae3927264466c70d7001dcea1df";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Keep Ryoku's compositor, plugins and Quickshell on its own locked package set.
    ryoku.url = "github:aethctl/Ryoku-on-NixOS/28c5207586babb136aecf8568ce3ed873fa8f8fd";
    skwd-wall.url = "github:liixini/skwd-wall/3f80b1922aa6674065970dc6b78fc948960e84d5";
    nixpkgs-hyprland.url = "github:NixOS/nixpkgs/dd3cfcafd3168dacca0c76edcb40f60247041ade";
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Declarative disk layout for remote installs (nixos-anywhere) of orgm-server.
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-flatpak.url = "github:gmodena/nix-flatpak";
    orgm-multimedia = {
      url = "github:osmargm1202/orgm-multimedia/188a69777ca7adf1f0a98d8346cffad9c34403b2";
      flake = false;
    };
    cinnamon-spices-extensions = {
      url = "github:linuxmint/cinnamon-spices-extensions";
      flake = false;
    };
    dms = {
      url = "github:AvengeMedia/DankMaterialShell/stable";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # qylock = {
    #   # SDDM/quickshell lockscreen themes. Pins its own nixpkgs-unstable
    #   # (quickshell isn't in stable nixpkgs) -- do not add nixpkgs.follows.
    #   url = "github:Darkkal44/qylock";
    # };
    # ORGM agent hub (amux packaged as a NixOS module). Private repo, fetched
    # over HTTPS with the user's gh credential helper (build with nh / as osmarg).
    orgm-automation.url = "git+https://github.com/osmargm1202/orgm-automation";
    orgm-amux = {
      url = "git+https://github.com/osmargm1202/orgm-amux";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # ORGM Admin backend as a NixOS module (private repo). Pinned by flake.lock to the
    # production revision on main; uses the git credential helper.
    orgm-admin = {
      url = "git+https://github.com/osmargm1202/orgm-admin-backend?ref=main";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    app-login = {
      url = "git+https://github.com/osmargm1202/app-login";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Dota 2 GSI dashboard (private repo): `dota-stats` command and menu entry.
    dota-stats = {
      url = "git+https://github.com/osmargm1202/dota-stats";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Dota 2 Discord bot (Go). Source only: fifrex builds it natively (nixos/hosts/fifrex/dota-bot.nix).
    discord-dota = {
      url = "github:osmargm1202/discord-dota";
      flake = false;
    };
    herdr = {
      # tmux replacement (agent multiplexer). Retain upstream's own nixpkgs
      # pin so its Zig toolchain follows the version tested by the project.
      url = "github:ogulcancelik/herdr";
    };
  };

  outputs =
    inputs@{
      flake-parts,
      nixpkgs,
      ...
    }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [ "x86_64-linux" ];

      flake =
        let
          # NixOS configurations are host outputs, not perSystem outputs.
          hostSystem = "x86_64-linux";
          # Generic profile outputs use eval-only hardware so pure flake checks do not
          # depend on /etc or any real host. Host-specific outputs pass real hardware.
          defaultHardware = ./nixos/hosts/generic/hardware-configuration.nix;
          configurationInventory = import ./configurations.nix;
          systemBuilders = import ./lib/mk-system.nix {
            inherit
              inputs
              nixpkgs
              defaultHardware
              ;
            system = hostSystem;
            inherit (configurationInventory) profiles;
          };
          builtConfigurations = nixpkgs.lib.mapAttrs (
            _: systemBuilders.mkSystem
          ) configurationInventory.configurations;
          configurationAliases = nixpkgs.lib.mapAttrs (
            _: target: builtConfigurations.${target}
          ) configurationInventory.aliases;
        in
        {
          lib = systemBuilders;

          nixosModules = {
            orgm = ./nixos/orgm/default.nix;
            multimedia = ./nixos/profiles/multimedia.nix;
            gpu = {
              intel = ./nixos/hardware/gpu/intel.nix;
              radeon = ./nixos/hardware/gpu/radeon.nix;
              nvidia = ./nixos/hardware/gpu/nvidia.nix;
            };

            kernel = {
              zen = ./nixos/hardware/kernel/zen.nix;
              lts = ./nixos/hardware/kernel/lts.nix;
            };
          };

          nixosConfigurations = builtConfigurations // configurationAliases;
        };

      perSystem =
        {
          pkgs,
          system,
          ...
        }:
        let
          # Separate pkgs instance with allowUnfree for devShells (nix develop does not
          # inherit nixpkgs.config from NixOS modules — needs explicit config here).
          pkgsDev = import nixpkgs {
            inherit system;
            config.allowUnfree = true;
          };
          braveOrigin = import ./nixos/apps/brave-origin.nix { inherit inputs system; };
          orgmPackages = import ./nixos/orgm/packages.nix { inherit pkgs; };
          fingerprintPackages = import ./nixos/hardware/fingerprint/synatudor.nix { inherit pkgs; };
        in
        {
          formatter = pkgs.nixfmt-rfc-style;

          packages = orgmPackages // {
            orgm-carpetas = pkgs.callPackage ./nixos/orgm/orgm-carpetas.nix { };
            orgm-multimedia = pkgs.callPackage "${inputs.orgm-multimedia}/package.nix" { };
            # Installer USB for the HP Elite x2 (no Ethernet): see nixos/hosts/hpelite/README.md.
            # Not a nixosConfiguration: it has no Home Manager user like the hosts do.
            hpelite-installer-iso =
              (nixpkgs.lib.nixosSystem {
                inherit system;
                modules = [ ./nixos/hosts/hpelite/installer.nix ];
              }).config.system.build.isoImage;
            # PXE installer for fifrex (no USB stick): kernel + initrd + iPXE script.
            fifrex-netboot =
              let
                sys = (nixpkgs.lib.nixosSystem {
                  inherit system;
                  modules = [ ./nixos/hosts/fifrex/netboot.nix ];
                }).config.system.build;
              in
              pkgs.runCommand "fifrex-netboot" { } ''
                mkdir -p $out
                cp ${sys.kernel}/bzImage $out/bzImage
                cp ${sys.netbootRamdisk}/initrd $out/initrd
                cat > $out/boot.ipxe <<IPXE
                #!ipxe
                kernel bzImage init=${sys.toplevel}/init initrd=initrd console=tty0 loglevel=4
                initrd initrd
                boot
                IPXE
              '';
            inherit
              braveOrigin
              ;
            "brave-origin" = braveOrigin;
            # Build-only outputs; not installed on Envy unless explicitly enabled.
            libfprint-synatudor = fingerprintPackages.libfprint;
            fprintd-synatudor = fingerprintPackages.fprintd;
            envy-fingerprint-test = fingerprintPackages.probe;
            default = braveOrigin;
          };

          checks.multimedia-boot = import ./tests/multimedia-boot.nix {
            inherit pkgs inputs;
          };

          # Dev shell for hacking on this NixOS repo. Enter with `nix develop`.
          devShells.default = pkgsDev.mkShell {
            packages = with pkgsDev; [
              # Nix tooling
              nixfmt-rfc-style
              nil
              statix # lint anti-patterns
              deadnix # find dead Nix code
              nix-output-monitor # prettier nix build output (nom)
              nvd # diff derivations between generations
              # Git
              git
              lazygit # TUI for git
              # General
              just # command runner
              typos # spell check
            ];
          };
        };
    };
}
