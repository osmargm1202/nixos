# orgm-dot seeds writable copies at activation. Explicit updates use the checkout.
{ config, pkgs, lib, userName ? "osmarg", profileName ? "hyprland", ... }:
let
  hostName = config.networking.hostName;
  browserDesktop = if config.orgm.browser.enable then "brave-origin.desktop" else "firefox.desktop";
  htmlDesktop =
    if !config.orgm.browser.enable && config.orgm.chromium.enable && userName != "osmarg"
    then "chromium-browser.desktop"
    else browserDesktop;
  programs = config.orgm.user.programs or [ ];
  programEnabled = name: builtins.elem name programs;
  openrgbEnabled = config.services.hardware.openrgb.enable;
  keyboardLighting = programEnabled "openrgb" && openrgbEnabled && hostName != "lenovo";
  wonderCommand = "${pkgs.python3}/bin/python3 ${./openrgb}/wonder.py ${./openrgb}/wonder-profiles.json";
  wonderSeatEnvironment = [
    "WONDER_LOGINCTL=${pkgs.systemd}/bin/loginctl"
    "WONDER_DESKTOP_USER=${userName}"
  ];
  ryokuEnabled = profileName == "ryoku" && (config.programs.ryoku.enable or false);
  # Policy for every desktop: background services run without tray icons.
  retireTrays = true;
  backgroundSyncthing = programEnabled "syncthing" && (
    profileName == "ryoku" || builtins.elem hostName [ "envy" "lenovo" ] || retireTrays
  );
  retiredTrayNames = [ "tailscale-systray.desktop" "syncthingtray.desktop" ];
  retiredTrayManifest = pkgs.writeText "orgm-retired-trays.json" (builtins.toJSON {
    autostart = retiredTrayNames;
    packageUnits = [
      ".config/systemd/user/default.target.wants/syncthing.service"
      ".config/systemd/user/syncthing.service"
    ];
  });
  orgmaiPackage = pkgs.callPackage ./orgm/orgm-ai.nix { };
  dotPackage = pkgs.callPackage ./orgm/orgm-dot.nix { };
  personalHyprland = config.orgm.hyprland.personalSession or false;
  desktopBaseline = config.orgm.desktopBaseline.enable or false;
  dotfilesSeed = pkgs.runCommand "orgm-dot-generation-seed" { } ''
    mkdir -p "$out/dotfiles"
    cp -r ${../dotfiles/apps} "$out/dotfiles/apps"
    cp -r ${../dotfiles/config} "$out/dotfiles/config"
  '';
  contextJSON = builtins.toJSON {
    repository = config.orgm.dotfiles.repository;
    user = userName;
    host = hostName;
    profile = if ryokuEnabled then "ryoku" else if profileName == "ryoku" then "terminal" else profileName;
    inherit programs;
  };
  contextFile = pkgs.writeText "orgm-dot-context.json" contextJSON;
  useKittyForNeovim = profileName != "terminal" && programEnabled "neovim" && programEnabled "kitty";
  directoryMimeHandlers = lib.toList (config.xdg.mime.defaultApplications."inode/directory" or [ ]);
  fileMimeHandlers = lib.genAttrs [
    "text/plain" "text/markdown" "text/x-markdown" "application/x-zerosize"
    "text/x-lua" "text/x-python" "application/json" "application/x-shellscript"
  ] (mime: lib.filter (name: name != "") (lib.splitString ";" (config.xdg.mime.defaultApplications.${mime} or "nvim.desktop")));
  # Mirrors *.desktop files Steam (and similar launchers) drop into
  # ~/Desktop over to ~/.local/share/applications so dock/launcher icons
  # actually see them. Run both at HM activation and via a systemd --user
  # path unit that reacts to ~/Desktop changes at runtime.
  syncDesktopShortcutsScript = pkgs.writeShellScript "sync-desktop-shortcuts" ''
    set -euo pipefail
    src="$HOME/Desktop"
    dst="$HOME/.local/share/applications"
    [ -d "$src" ] || exit 0
    mkdir -p "$dst"
    shopt -s nullglob
    for f in "$src"/*.desktop; do
      cp -f "$f" "$dst/$(basename "$f")"
    done
    ${pkgs.desktop-file-utils}/bin/update-desktop-database "$dst" 2>/dev/null || true
  '';

  # Python env for ~/.config/openrgb/lg213/main.py (notification RGB effects)
  lg213PythonEnv = pkgs.python3.withPackages (ps: [ ps.openrgb-python ]);


in {
  options.orgm.personalDesktop.enable = lib.mkEnableOption ''
    the shared personal desktop behaviour (session-specific native-Wayland
    webapps, GNOME-native file manager). One flag per host, no host-name lists'';
  options.orgm.dotfiles.repository = lib.mkOption {
    type = lib.types.str;
    default = "/home/${userName}/Hobby/nixos";
    description = "Mutable checkout used by orgm-dot; never imported into the Nix store.";
  };
  config = {
    # Syncthing must start at boot even if no user logs in and tmux is disabled.
    users.users.${userName}.linger = lib.mkIf backgroundSyncthing true;
    environment.systemPackages = [ dotPackage ] ++ lib.optionals (programEnabled "tmux") [
      pkgs.tmuxPlugins.resurrect pkgs.tmuxPlugins.continuum
    ];
    services.udev.packages = lib.optionals keyboardLighting [
      (pkgs.writeTextFile {
        name = "orgm-wonder-rgb-udev";
        destination = "/lib/udev/rules.d/70-orgm-wonder-rgb.rules";
        text = builtins.readFile ./openrgb/70-orgm-wonder-rgb.rules;
      })
    ];
    # Load hidraw's character major before systemd resolves DeviceAllow.
    boot.kernelModules = lib.optionals keyboardLighting [ "hid" ];
    systemd.services.wonder-rgb-console = lib.mkIf keyboardLighting {
      description = "Wonder keyboard lighting for the login screen and text consoles";
      wantedBy = [ "multi-user.target" ];
      after = [ "systemd-logind.service" "systemd-modules-load.service" ];
      serviceConfig = {
        ExecStart = "${wonderCommand} --console";
        Environment = wonderSeatEnvironment;
        Restart = "on-failure";
        RestartSec = 3;
        ProtectHome = true;
        ProtectSystem = "strict";
        NoNewPrivileges = true;
        CapabilityBoundingSet = "";
        DevicePolicy = "closed";
        DeviceAllow = "char-hidraw rw";
      };
    };
    environment.etc."orgm-dot/context.json".text = contextJSON;
    systemd.services.display-manager = {
      after = [ "home-manager-${userName}.service" ];
      wants = [ "home-manager-${userName}.service" ];
    };
    home-manager.users.${userName} = { config, lib, pkgs, ... }: {
      # Terminal=true lets GIO choose its own terminal (often xterm), ignoring
      # TERMINAL and xdg-terminal-exec. Launch Kitty explicitly for Neovim.
      xdg.desktopEntries.nvim = lib.mkIf useKittyForNeovim {
        name = "Neovim";
        genericName = "Text Editor";
        exec = "${pkgs.kitty}/bin/kitty -e nvim %F";
        icon = "nvim";
        terminal = false;
        categories = [ "Utility" "TextEditor" "Development" ];
        mimeType = [ "text/plain" "text/x-lua" "text/x-python" "application/json" "application/x-shellscript" ];
      };
      xdg.dataFile."applications/nvim.desktop" = lib.mkIf useKittyForNeovim {
        source = "${builtins.head (builtins.filter (p: p.name == "nvim.desktop") config.home.packages)}/share/applications/nvim.desktop";
      };
      xdg.configFile = lib.mkMerge [
        (lib.optionalAttrs (programEnabled "tailscale" && !ryokuEnabled && hostName != "envy" && !retireTrays) {
          # GNOME and Cinnamon launch this in the light variant. i3, Hyprland,
          # and Labwc start the same command explicitly.
          "autostart/tailscale-systray.desktop".text = ''
            [Desktop Entry]
            Type=Application
            Name=Tailscale
            Comment=Manage Tailscale from the system tray
            Exec=tailscale systray --theme light
            Terminal=false
            X-GNOME-Autostart-enabled=true
            OnlyShowIn=GNOME;X-Cinnamon;
          '';
        })
        (lib.optionalAttrs (programEnabled "syncthing" && !ryokuEnabled && hostName != "envy" && !retireTrays) {
          # The setup wizard can create this file before Home Manager owns it.
          # Replace only the autostart entry, not the user's syncthingtray.ini.
          "autostart/syncthingtray.desktop" = {
            force = true;
            text = ''
              [Desktop Entry]
              Type=Application
              Name=Syncthing Tray
              Comment=Manage Syncthing from the system tray
              Exec=syncthingtray --single-instance --wait
              Terminal=false
              X-GNOME-Autostart-enabled=true
              OnlyShowIn=GNOME;X-Cinnamon;
            '';
          };
        })
        (lib.optionalAttrs retireTrays (lib.genAttrs (map (name: "autostart/${name}") retiredTrayNames) (_: {
          force = true;
          text = "[Desktop Entry]\nType=Application\nHidden=true\n";
        })))
      ];

      # Archive existing launchers before Home Manager owns the two masks.
      # The small cleanup utility is shared with Ryoku; no Ryoku runtime is loaded.
      home.activation.orgmRetiredTrayBackups = lib.mkIf retireTrays (
        lib.hm.dag.entryBefore [ "checkLinkTargets" ] ''
          $DRY_RUN_CMD ${pkgs.python3}/bin/python3 ${./profiles/ryoku/cleanup.py} \
            "$HOME" "''${XDG_STATE_HOME:-$HOME/.local/state}/orgm-desktop" \
            ${retiredTrayManifest}
        ''
      );

      # Keep synchronization independent of the selected shell and tray.
      # Ryoku console modes, Lenovo's terminal server and Envy retain this unit.
      systemd.user.services.syncthing = lib.mkIf
        backgroundSyncthing
        (import ./syncthing/user-service.nix { inherit pkgs; });

      # Keep user-level MIME preferences in sync with declarative defaults,
      # which take precedence over /etc/xdg/mimeapps.list.
      home.activation.setPreferredFileHandlers = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        ${lib.optionalString (directoryMimeHandlers != [ ]) ''
          $DRY_RUN_CMD ${pkgs.xdg-utils}/bin/xdg-mime default ${lib.escapeShellArg (builtins.head directoryMimeHandlers)} inode/directory
        ''}
        ${lib.optionalString (profileName != "terminal") ''
          $DRY_RUN_CMD ${pkgs.xdg-utils}/bin/xdg-mime default ${htmlDesktop} text/html
          $DRY_RUN_CMD ${pkgs.xdg-utils}/bin/xdg-mime default ${htmlDesktop} application/xhtml+xml
          $DRY_RUN_CMD ${pkgs.xdg-utils}/bin/xdg-mime default ${browserDesktop} x-scheme-handler/http
          $DRY_RUN_CMD ${pkgs.xdg-utils}/bin/xdg-mime default ${browserDesktop} x-scheme-handler/https
        ''}
        ${lib.concatStringsSep "\n" (lib.mapAttrsToList (mime: handlers:
          lib.optionalString (handlers != [ ])
            "$DRY_RUN_CMD ${pkgs.xdg-utils}/bin/xdg-mime default ${lib.escapeShellArg (builtins.head handlers)} ${lib.escapeShellArg mime}"
        ) fileMimeHandlers)}
      '';


      # Run before old HM links are removed so backups retain their content.
      # Later activations are a no-op for already initialized applications.
      home.activation.orgmDotBootstrap = lib.hm.dag.entryBetween
        [ "linkGeneration" ] [ "writeBoundary" ] ''
          $DRY_RUN_CMD ${dotPackage}/bin/orgm-dot --context ${contextFile} \
            ${lib.optionalString personalHyprland "--repo ${dotfilesSeed}"} bootstrap
          ${lib.concatMapStringsSep "\n" (profile: ''
            $DRY_RUN_CMD ${dotPackage}/bin/orgm-dot --context ${contextFile} \
              --repo ${dotfilesSeed} --profile ${profile} bootstrap
          '') (lib.remove profileName (if desktopBaseline then [ "hyprland" "sway" "i3" ] else lib.optional personalHyprland "hyprland"))}
        '';

      # Steam writes desktop launchers to ~/Desktop; no non-Steam user needs
      # the copy-on-change service.
      home.activation.syncDesktopShortcuts = lib.mkIf (programEnabled "steam") (
        lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          $DRY_RUN_CMD ${syncDesktopShortcutsScript}
        ''
      );

      # Keep lid-close inhibition alive when a graphical compositor exits while
      # an external display remains physically connected.
      systemd.user.services.external-lid-inhibit = lib.mkIf (programEnabled "shell" && profileName != "ryoku") {
        Unit.Description = "Block laptop lid suspend with an external display";
        Service = {
          ExecStart = "%h/.local/bin/external-lid-inhibit";
          Restart = "on-failure";
          RestartSec = 5;
        };
        Install.WantedBy = [ "default.target" ];
      };

      systemd.user.services.desktop-shortcut-sync = lib.mkIf (programEnabled "steam") {
        Unit.Description = "Copy *.desktop shortcuts from ~/Desktop into ~/.local/share/applications";
        Service = {
          Type = "oneshot";
          ExecStart = "${syncDesktopShortcutsScript}";
        };
      };

      systemd.user.services.openrgb-notify = lib.mkIf keyboardLighting {
        Unit.Description = "Blink G213 keyboard zones on app notifications";
        Service = {
          ExecStart = "${lg213PythonEnv}/bin/python3 %h/.config/openrgb/lg213/main.py";
          Environment = [
            "PATH=${pkgs.dbus}/bin:${pkgs.openrgb}/bin:/run/current-system/sw/bin"
            "PYTHONPATH=${./openrgb}"
            "G213_RGB_DATA=${./openrgb}"
            "WONDER_FFMPEG=${lib.getExe pkgs.ffmpeg}"
          ];
          Restart = "on-failure";
          RestartSec = 10;
        };
        Install.WantedBy = [ "default.target" ];
      };

      systemd.user.services.wonder-rgb = lib.mkIf keyboardLighting {
        Unit = {
          Description = "Wonder keyboard lighting for the focused application";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session-pre.target" ];
        };
        Service = {
          ExecStart = wonderCommand;
          Environment = wonderSeatEnvironment ++ [ "WONDER_FFMPEG=${lib.getExe pkgs.ffmpeg}" ];
          Restart = "on-failure";
          RestartSec = 3;
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };

      home.activation.retireLocalWonder = lib.mkIf (keyboardLighting && desktopBaseline)
        (lib.hm.dag.entryBetween [ "reloadSystemd" ] [ "writeBoundary" ] ''
          orgmWonderMigrated=
          for legacy in \
            "${config.xdg.configHome}/systemd/user/wonder-rgb.service.d/80-wonder-profile.conf" \
            "${config.xdg.dataHome}/systemd/user/wonder-rgb.service"; do
            if [ -f "$legacy" ] && ${pkgs.gnugrep}/bin/grep -Eq \
              '^ExecStart=.*[/]orgm-wonder-rgb/wonder\.py ' "$legacy"; then
              backup="${config.xdg.stateHome}/orgm-desktop/wonder-backups/$(${pkgs.coreutils}/bin/date +%s%N)"
              $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -d -m 700 "$backup"
              $DRY_RUN_CMD ${pkgs.coreutils}/bin/mv -- "$legacy" "$backup/"
              orgmWonderMigrated=1
            fi
          done
        '');
      home.activation.restartMigratedWonder = lib.mkIf (keyboardLighting && desktopBaseline)
        (lib.hm.dag.entryAfter [ "retireLocalWonder" "reloadSystemd" ] ''
          if [ -n "$orgmWonderMigrated" ]; then
            $DRY_RUN_CMD ${pkgs.systemd}/bin/systemctl --user try-restart wonder-rgb.service
          fi
        '');

      systemd.user.services.g203-rgb = lib.mkIf (keyboardLighting && desktopBaseline) {
        Unit = {
          Description = "Logitech G203 desktop lighting";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session-pre.target" ];
        };
        Service = {
          ExecStart = "${lg213PythonEnv}/bin/python3 ${./openrgb}/g203_lighting.py ${./openrgb}";
          Environment = [
            "PATH=/run/current-system/sw/bin"
            "WONDER_FFMPEG=${lib.getExe pkgs.ffmpeg}"
          ];
          Restart = "on-failure";
          RestartSec = 3;
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };

      systemd.user.paths.desktop-shortcut-sync = lib.mkIf (programEnabled "steam") {
        Unit.Description = "Watch ~/Desktop for new .desktop shortcuts (e.g. from Steam)";
        Path.PathChanged = "%h/Desktop";
        Path.Unit = "desktop-shortcut-sync.service";
        Install.WantedBy = [ "default.target" ];
      };


      home.file =
        {
          ".local/bin/orgm-dot".source = "${dotPackage}/bin/orgm-dot";
          ".local/state/orgm-dot/runtime" = { source = "${dotPackage}"; force = true; };
          ".local/state/orgm-dot/context.json".text = contextJSON;
        }
        // lib.optionalAttrs (programEnabled "orgm") {
          ".local/bin/orgmai".source = "${orgmaiPackage}/bin/orgmai";
          ".local/bin/ai-chat".source = "${orgmaiPackage}/bin/ai-chat";
          # The user runtime can be activated without switching the whole OS.
          # Keep its live GC-root pointer on the same declared package thereafter.
          ".local/state/orgmai/runtime" = {
            source = "${orgmaiPackage}";
            force = true;
          };
        }
;
    };
  };
}
