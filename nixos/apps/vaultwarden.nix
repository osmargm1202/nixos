# Vaultwarden nativo (reemplaza el contenedor vaultwarden/server de orgm).
#
# Portable: para mover el servicio a otro NixOS basta importar este módulo,
# activar `orgm.vaultwarden.enable` y copiar el directorio de datos
# (db.sqlite3, rsa_key.pem, config.json, attachments/, sends/) a
# /var/lib/vaultwarden con propietario vaultwarden:vaultwarden.
#
# config.json (guardado desde /admin) prevalece sobre estas variables; incluye
# el token de administración y el SMTP, por lo que no se declaran secretos aquí.
{ config, lib, ... }:
let
  cfg = config.orgm.vaultwarden;
in
{
  options.orgm.vaultwarden = {
    enable = lib.mkEnableOption "Vaultwarden nativo con copia SQLite periódica";
    domain = lib.mkOption {
      type = lib.types.str;
      default = "https://vw.or-gm.com";
      description = "URL pública (la usan enlaces de correo y clientes).";
    };
    address = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Dirección de escucha; el ingreso (Cloudflare/nginx) llega por aquí.";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 8222;
    };
    backupDir = lib.mkOption {
      type = lib.types.path;
      default = "/var/backup/vaultwarden";
    };
  };

  config = lib.mkIf cfg.enable {
    services.vaultwarden = {
      enable = true;
      dbBackend = "sqlite";
      backupDir = cfg.backupDir;
      config = {
        DOMAIN = cfg.domain;
        ROCKET_ADDRESS = cfg.address;
        ROCKET_PORT = cfg.port;
        IP_HEADER = "X-Real-IP";
      };
    };
  };
}
