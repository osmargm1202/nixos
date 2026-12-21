# fifrex: replaces the Arch Linux host reachable as `aj@server.fifrex.com` / Tailscale `fifrex`
# (HP EliteBook 8570p used as a server). Built by the `terminal` role (same shell, tmux,
# Syncthing and Claude Code / Codex user setup as every other host); this file adds only
# server concerns. See README.md for the remote install (nixos-anywhere) and the cutover.
{ config, lib, pkgs, inputs, userName, ... }:
let
  storageUuid = "EE4064E04064B0CF";
  # uid/gid fixed so restored /home ownership and the NTFS mount options stay stable.
  ajUid = 1001;
in
{
  imports = [
    inputs.disko.nixosModules.disko
    inputs.sops-nix.nixosModules.sops
    ./disk.nix
    ./services.nix
    ./stacks.nix
    ./dota-bot.nix
    ./storage-recovery.nix
    ./home-backup.nix
    ../../tmux
    ../../apps/sops.nix
    ../../apps/cloudflared-token.nix
    ../../apps/orgm-agents.nix
  ];

  # Same toolbox as the other servers, but only Claude Code and Codex as AI agents
  # (Hermes, Pi, Oh My Pi, OpenCode and Copilot do not continue here).
  orgm.user.programs = lib.mkForce [
    "shell" "git" "tmux" "development" "personal-development" "syncthing"
    "orgm" "ai" "sops" "tailscale" "neovim" "bitwarden-cli"
  ];
  orgm.ai.extraAgents = false;

  # System sops decrypts during activation; the age identity lives on the system disk
  # (installed with nixos-anywhere --extra-files), the user keeps its own copy in ~/.config.
  sops.age.keyFile = "/var/lib/sops-nix/key.txt";

  # This server's own agent hub (Codeman), tailnet only. fifrex.com lives in a different
  # Cloudflare zone than or-gm.com, so DNS and the ACME DNS-01 challenge use their own
  # token (secrets/shared/cloudflare-fifrex.yaml) instead of the shared one.
  services.orgm-agents = {
    enable = true;
    dns.manage = true;
    domain = "fifrex.fifrex.com";
    description = "Servidor de casa: multimedia, DNS, bot de Dota y Samba";
    settings.CODEMAN_NEW_SESSION_AGENTS = "claude,codex";
  };
  sops.secrets.CLOUDFLARE_DNS_API_TOKEN.sopsFile =
    lib.mkForce ../../../secrets/shared/cloudflare-fifrex.yaml;

  system.nixos.label = "fifrex";
  systemd.defaultUnit = "multi-user.target";

  # ---- Boot: legacy BIOS (GRUB in the MBR gap; disk.nix has no EF02/ESP) ------------
  boot.loader.systemd-boot.enable = lib.mkForce false;
  boot.loader.efi.canTouchEfiVariables = lib.mkForce false;
  boot.loader.grub = {
    enable = true;
    device = "/dev/disk/by-id/ata-ADATA_SU630_7K1120022994";
    configurationLimit = 5;
  };
  # A server laptop: the lid never suspends it.
  services.logind.settings.Login = {
    HandleLidSwitch = "ignore";
    HandleLidSwitchExternalPower = "ignore";
    HandleLidSwitchDocked = "ignore";
  };
  zramSwap.enable = true; # next to the btrfs swap file (disk.nix)

  # ---- Accounts ----------------------------------------------------------------------
  # `osmarg` (userName) comes from the terminal profile with uid 1000. `aj` is the owner of
  # the services' data. Each one logs in with its own SSH key. Console/sudo passwords are
  # temporary development ones, stored as sops-encrypted hashes (secrets/shared/fifrex.yaml)
  # so the console always works; replace them with real ones later. SSH never accepts passwords.
  users.groups.aj.gid = ajUid;
  users.groups.storage.gid = 1500;
  users.users.aj = {
    isNormalUser = true;
    uid = ajUid;
    group = "aj";
    description = "aj";
    shell = pkgs.bashInteractive;
    extraGroups = [ "wheel" "docker" "networkmanager" "storage" ];
    openssh.authorizedKeys.keys = [
      # aj's own key (the one his account on the old host used to reach GitHub and other hosts).
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHxEsAPOZTl+GF9gYh8253cJ91p5pLFrfRpvYGG5AWIz aj@fifrex"
    ];
  };
  sops.secrets."osmarg-password-hash" = { sopsFile = ../../../secrets/shared/fifrex.yaml; neededForUsers = true; };
  sops.secrets."aj-password-hash" = { sopsFile = ../../../secrets/shared/fifrex.yaml; neededForUsers = true; };
  users.users.${userName} = {
    extraGroups = [ "docker" "storage" ];
    hashedPasswordFile = config.sops.secrets."osmarg-password-hash".path;
  };
  users.users.aj.hashedPasswordFile = config.sops.secrets."aj-password-hash".path;

  # ---- Remote access: SSH only through Tailscale, only with keys ----------------------
  services.openssh = {
    openFirewall = lib.mkForce false;
    settings = {
      PasswordAuthentication = lib.mkForce false;
      KbdInteractiveAuthentication = lib.mkForce false;
      PermitRootLogin = lib.mkForce "no";
      AllowUsers = [ userName "aj" ];
      MaxAuthTries = 3;
    };
  };
  # Tailscale keeps the node identity (installed with --extra-files) and name.
  # No --accept-routes: peers (slci) advertise 172.18.0.0/24, which would hijack the Docker
  # bridge subnets of this host and break published ports (MinIO).
  services.tailscale.extraSetFlags = [ "--hostname=fifrex" "--accept-routes=false" ];

  # ---- Firewall ("bloqueador") --------------------------------------------------------
  # Nothing is open to the Internet: SSH and every service answer on tailscale0 only.
  # The LAN (10.0.0.0/24, matched by SOURCE address so traffic the router forwards from the
  # Internet does not match) reaches DNS, Jellyfin, the Pi-hole page and Samba. Public web
  # access goes through the Cloudflare Tunnel (outbound connection, no open port).
  networking.firewall = {
    enable = true;
    allowedTCPPorts = lib.mkForce [ ];
    allowedUDPPorts = lib.mkForce [ ];
    checkReversePath = "loose";
    trustedInterfaces = [ "tailscale0" ];
    extraCommands = ''
      iptables -A nixos-fw -s 10.0.0.0/24 -p tcp -m multiport --dports 53,8096,8086,8082,445,139 -j nixos-fw-accept
      iptables -A nixos-fw -s 10.0.0.0/24 -p udp -m multiport --dports 53,7359,137,138 -j nixos-fw-accept
    '';
  };
  # Pi-hole owns port 53: switch the resolved stub off.
  services.resolved.settings.Resolve = {
    DNSStubListener = "no";
    DNS = [ "1.1.1.1" "8.8.8.8" ];
  };

  # ---- External WD disk (NTFS) --------------------------------------------------------
  # Never in disko. `nofail` keeps the host booting without it; the services that read it
  # declare RequiresMountsFor, and storage-recovery remounts it and restarts them.
  boot.supportedFilesystems = [ "ntfs" ];
  fileSystems."/mnt/storage" = {
    device = "/dev/disk/by-uuid/${storageUuid}";
    fsType = "ntfs3";
    options = [
      "nofail" "x-systemd.automount" "x-systemd.device-timeout=30s"
      "uid=${toString ajUid}" "gid=${toString config.users.groups.storage.gid}" "umask=002" "force"
    ];
  };
  # Unmount as soon as the device vanishes, so the mount never goes stale unnoticed.
  systemd.mounts = [ {
    where = "/mnt/storage";
    what = "/dev/disk/by-uuid/${storageUuid}";
    type = "ntfs3";
    overrideStrategy = "asDropin";
    unitConfig = {
      BindsTo = "dev-disk-by\\x2duuid-${storageUuid}.device";
      After = "dev-disk-by\\x2duuid-${storageUuid}.device";
    };
    mountConfig.TimeoutSec = "30s";
  } ];
  orgm.storageRecovery = {
    enable = true;
    uuid = storageUuid;
    units = [ "samba-smbd.service" "jellyfin.service" "qbittorrent.service" ];
  };

  # ---- Automatic updates ----------------------------------------------------------------
  # Weekly: build and switch to whatever `main` of the GitHub repo holds (flake.lock as
  # committed, no input updates here; update the lock from a PC, test, push). Never reboots
  # by itself: a new kernel waits for a manual reboot. Root reaches the private flake
  # inputs through the access token in nix.conf. Low priority so the services stay snappy.
  system.autoUpgrade = {
    enable = true;
    flake = "github:osmargm1202/nixos#fifrex";
    operation = "switch";
    dates = "Sun 04:30";
    randomizedDelaySec = "45min";
    persistent = true;
    allowReboot = false;
    flags = [ "-L" ];
  };
  systemd.services.nixos-upgrade.serviceConfig = {
    Nice = 15;
    IOSchedulingClass = "idle";
  };

  # ---- Cloudflare Tunnel (remote-managed; token in sops) -------------------------------
  sops.secrets."cloudflared-fifrex-token" = {
    sopsFile = ../../../secrets/shared/cloudflared-fifrex.yaml;
    key = "token";
  };
  orgm.cloudflared = {
    enable = true;
    tokenFile = config.sops.secrets."cloudflared-fifrex-token".path;
  };

  # ---- Docker for the stacks that stay as containers ----------------------------------
  virtualisation.docker = {
    enable = true;
    autoPrune.enable = false; # never prune volumes automatically
    daemon.settings = {
      log-driver = "json-file";
      log-opts = { max-size = "10m"; max-file = "3"; };
    };
  };
  # Their bind mounts live under /home/aj: wait for it.
  systemd.services.docker.unitConfig.RequiresMountsFor = [ "/home" ];

  environment.systemPackages = with pkgs; [ docker-compose lazydocker ncdu duf smartmontools lm_sensors ];
  services.smartd.enable = true;
}
