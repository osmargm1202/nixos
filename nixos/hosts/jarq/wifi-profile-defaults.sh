# Existing secrets stay in NetworkManager's private keyfiles, never in Nix.
set -eu
nmcli -g UUID connection show | while IFS= read -r profile; do
  [ -n "$profile" ] || continue
  kind=$(nmcli -g connection.type connection show uuid "$profile")
  [ "$kind" = 802-11-wireless ] || continue
  name=$(nmcli -g connection.id connection show uuid "$profile")
  nmcli connection modify uuid "$profile" \
    wifi.powersave 2 wifi.cloned-mac-address permanent \
    connection.autoconnect-retries 0
  case "$name" in
    ARCH) nmcli connection modify uuid "$profile" connection.autoconnect yes connection.autoconnect-priority 100 ;;
    ORGM|ORGM5G) nmcli connection modify uuid "$profile" connection.autoconnect-priority 0 ;;
  esac
done
