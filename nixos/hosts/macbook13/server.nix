# macbook13 as an unattended server: automations and administrative processes
# (hub orgm.or-gm.com). Replaces the desktop test of phase A (default.nix, still
# available as the `macbook13-desktop` configuration). See README.md.
#
# Two stages, one flag:
#   standby (orgm.macbook13.services.enable = false): base server, Tailscale, Codeman hub
#           and Podman ready; nothing of Lenovo's production is running here.
#   cutover (orgm.macbook13.services.enable = true): ORGM Admin + Postgres + MinIO,
#           Vaultwarden, the Cloudflare tunnel and the Automation proxy. Flip it only
#           when the owner authorises the move from Lenovo (README, "Cutover").
{ config, lib, pkgs, inputs, userName, ... }:
let
  cfg = config.orgm.macbook13;
in
{
  imports = [
    inputs.disko.nixosModules.disko
    inputs.sops-nix.nixosModules.sops
    ./disk.nix
    ../../tmux
    ../../apps/sops.nix
    ../../apps/tailscale-authkey.nix
    ../../apps/wifi-profiles.nix
    ../../apps/orgm-agents.nix
    ../../apps/orgm-admin-host.nix
    ../../apps/vaultwarden.nix
    ../../apps/orgm-automation.nix
    ../../apps/agentmemory-server.nix
    ./pihole.nix
  ];

  options.orgm.macbook13 = {
    services.enable = lib.mkEnableOption "the services that Lenovo hands over (admin, Vaultwarden, tunnel, automation proxy)";
    hubDns = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Keep orgm.or-gm.com pointed at this host's Tailscale IP. Lenovo's hub moved to
        dis.or-gm.com on 2026-12-09; before that move both hosts fought over the record.
      '';
    };
    internalDisplay = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether the internal Retina panel is used. It goes black after a while, so it is
        disabled at boot (video=eDP-1:d); this is a headless server anyway.
      '';
    };
  };

  config = lib.mkMerge [
    {
      system.nixos.label = "macbook13-server";
      systemd.defaultUnit = "multi-user.target";

      # Same toolbox as Lenovo and orgm-server, no desktop programs.
      orgm.user.programs = lib.mkForce [
        "shell" "git" "tmux" "development" "personal-development" "syncthing"
        "containers" "orgm" "ai" "sops" "tailscale" "neovim" "bitwarden-cli"
      ];

      # Stock kernel: fully cached; brcmfmac, applesmc and nvme are in-tree.
      boot.kernelPackages = lib.mkForce pkgs.linuxPackages;
      boot.initrd.kernelModules = [ "i915" ];
      boot.plymouth.enable = lib.mkForce false;
      boot.loader.timeout = lib.mkForce 1;
      boot.loader.systemd-boot.configurationLimit = 3;
      boot.kernelParams =
        [
          # Deep (S3) sleep never resumes on this MacBookPro14,1 and the NVMe does not
          # come back from D3/APST states: keep it awake and out of low-power states.
          "mem_sleep_default=s2idle"
          "nvme.noacpi=1"
          "nvme_core.default_ps_max_latency_us=0"
        ]
        ++ lib.optional (!cfg.internalDisplay) "video=eDP-1:d";
      hardware.enableRedistributableFirmware = true;
      # Wi-Fi only (BCM4350). Power saving adds latency and drops to a server's sockets.
      networking.networkmanager.wifi.powersave = false;

      # 2c/4t 15 W laptop running around the clock: follow the SMC sensors.
      services.thermald.enable = true;
      services.mbpfan.enable = true;
      zramSwap.enable = true;
      services.smartd.enable = true;
      environment.systemPackages = with pkgs; [ smartmontools lm_sensors ncdu duf podman-compose ];

      # No sleep state resumes here: refuse suspend/hibernate and ignore the lid.
      systemd.sleep.settings.Sleep = {
        AllowSuspend = "no";
        AllowHibernation = "no";
        AllowSuspendThenHibernate = "no";
        AllowHybridSleep = "no";
      };
      services.logind.settings.Login = {
        HandleLidSwitch = "ignore";
        HandleLidSwitchExternalPower = "ignore";
        HandleLidSwitchDocked = "ignore";
        IdleAction = "ignore";
      };

      # Tailscale node name; unattended join with the sops auth key.
      orgm.tailscale.authKey.enable = true;
      services.tailscale.extraSetFlags = [ "--hostname=macbook13" ];
      services.tailscale.extraUpFlags = [ "--hostname=macbook13" ];

      users.users.${userName} = {
        openssh.authorizedKeys.keys = [ (builtins.readFile ./authorized_keys) ];
        # Rootless Podman containers (automation, orgm-nextcloud) must outlive logins.
        linger = true;
      };
      # Account password is set privately at install time, never in the repo.
      users.mutableUsers = true;
      services.openssh.settings.PermitRootLogin = lib.mkForce "no";

      # The system sops identity lives on the root disk: with the systemd initrd the
      # activation runs before /home is mounted (see lenovo PENDING.md, 2026-12-07).
      sops.age.keyFile = "/var/lib/sops-nix/key.txt";
      # Wi-Fi only machine: the office networks join by themselves (apps/wifi-profiles.nix).
      orgm.wifi.profiles.enable = true;

      # Rootless Podman only (no Docker): the projects ship Compose files run with
      # `podman-compose`, as on Lenovo. Images live under the user's home.

      # Containers with `restart: unless-stopped` (orgm-automation) come back after a reboot:
      # the user's podman-restart.service runs at boot thanks to linger.
      systemd.user.services.podman-restart.wantedBy = [ "default.target" ];

      # Unified memory for every agent on every host (Claude, Codex, pi, omp): see agentmemory-server.nix.
      orgm.agentmemory.server.enable = true;

      # Codeman itself is off since 2026-12-21 (the only hub is lenovo). The module stays enabled
      # because it also provides the app-login page (login-macbook13), the certificate for
      # adm.or-gm.com and the ACME credentials; only the Codeman service and its backup are stopped.
      systemd.user.services.codeman.enable = false;
      services.orgm-agents = {
        enable = true;
        backup.enable = false;
        dns.manage = cfg.hubDns;
        domain = "orgm.or-gm.com";
        description = "Automatizaciones y procesos administrativos";
        settings.CODEMAN_NEW_SESSION_AGENTS = "codex,claude,pi";
      };
    }

    (lib.mkIf cfg.services.enable {
      orgm.adminHost.enable = true;
      orgm.vaultwarden.enable = true;
      # Emailed-code login for automation.or-gm.com (login-orgm.or-gm.com).
      services.app-login.enable = true;
    })
    (lib.mkIf (!cfg.services.enable) {
      services.orgm-automation.proxy.enable = lib.mkForce false;
    })
  ];
}
