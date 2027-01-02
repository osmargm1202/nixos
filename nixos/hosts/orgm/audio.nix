{ lib, pkgs, ... }:

let
  # Scope the ACP profile and mixer path to this exact USB adapter. Old saved
  # IEC958 profiles cannot be restored because they are not exposed by this set.
  mpowMic = pkgs.writeTextDir "orgm-mpow-mic.conf" (builtins.readFile ./audio/mpow-mic.conf);
  mpowProfile = pkgs.writeText "orgm-mpow-profile.conf" ''
    [General]
    auto-profiles = no

    [Mapping analog-stereo]
    device-strings = front:%f hw:%f
    channel-map = left,right
    direction = output
    paths-output = analog-output analog-output-headphones
    priority = 15

    [Mapping mono-fallback]
    device-strings = hw:%f
    channel-map = mono
    direction = input
    paths-input = ${mpowMic}/orgm-mpow-mic
    priority = 1

    [Profile output:analog-stereo+input:mono-fallback]
    description = Mpow headset (analog stereo + microphone)
    output-mappings = analog-stereo
    input-mappings = mono-fallback
    priority = 6501
  '';
  headsetEchoCancel = pkgs.writeShellApplication {
    name = "orgm-headset-echo-cancel";
    runtimeInputs = [ pkgs.pulseaudio pkgs.jq pkgs.coreutils ];
    text = builtins.readFile ./audio/headset-echo-cancel.sh;
  };
  setOrgmDefaultAudio = pkgs.writeShellApplication {
    name = "pipewire-orgm-default-audio";
    runtimeInputs = [
      pkgs.pipewire
      pkgs.coreutils
      pkgs.alsa-utils
    ];
    text = ''
      set -euo pipefail

      # Codec auto-mute keeps the rear speakers off while front headphones are
      # plugged in. PipeWire already mutes whichever output is not selected.
      amixer -q -c PCH sset 'Auto-Mute Mode' Disabled ||
        printf '%s\n' 'Could not disable codec auto-mute.' >&2

      for _ in $(seq 1 50); do
        if
          pw-metadata --name default 0 default.configured.audio.sink \
            '{"name":"alsa_output.pci-0000_00_1f.3.analog-stereo"}' Spa:String:JSON &&
            pw-metadata --name default 0 default.audio.sink \
              '{"name":"alsa_output.pci-0000_00_1f.3.analog-stereo"}' Spa:String:JSON &&
            pw-metadata --name default 0 default.configured.audio.source \
              '{"name":"alsa_input.pci-0000_00_1f.3.analog-stereo"}' Spa:String:JSON &&
            pw-metadata --name default 0 default.audio.source \
              '{"name":"alsa_input.pci-0000_00_1f.3.analog-stereo"}' Spa:String:JSON
        then
          exit 0
        fi

        sleep 0.1
      done

      printf '%s\n' 'PipeWire default metadata did not become available after 50 attempts.' >&2
      exit 1
    '';
  };
in
{
  imports = [ ../../profiles/usb-audio-monitor-mute.nix ];

  # Corsair HS55 SURROUND (1b1c:0a86) disconnects when Discord cycles audio
  # due to USB autosuspend (default: 2s). Setting to -1 disables it.
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="1b1c", ATTR{idProduct}=="0a86", ATTR{power/autosuspend}="-1"
  '';

  services.pipewire.wireplumber.extraConfig."90-orgm-audio-policy" = {
    "monitor.alsa.rules" = [
      {
        matches = [ {
          "device.name" = "alsa_card.usb-C-Media_Electronics_Inc._Mpow_HC_20170817-00";
        } ];
        actions.update-props = {
          "api.alsa.use-acp" = true;
          "api.alsa.use-ucm" = false;
          "device.profile-set" = "${mpowProfile}";
          "device.profile" = "output:analog-stereo+input:mono-fallback";
        };
      }

      {
        matches = [
          {
            "node.name" = "alsa_output.usb-Corsair_Corsair_HS55_SURROUND-00.analog-stereo";
          }
        ];
        actions = {
          update-props = {
            "priority.driver" = 1100;
            "priority.session" = 1100;
            "session.suspend-timeout-seconds" = 0;
            "node.pause-on-idle" = false;
            "api.alsa.period-size" = 2048;
            "api.alsa.period-num" = 2;
            "api.alsa.headroom" = 1024;
            "clock.allowed-rates" = "[ 48000 ]";
          };
        };
      }
      {
        matches = [
          {
            "media.class" = "Audio/Sink";
            "node.name" = "alsa_output.pci-0000_00_1f.3.analog-stereo";
          }
        ];
        actions.update-props."priority.session" = 3000;
      }
      {
        matches = [
          {
            "media.class" = "Audio/Source";
            "node.name" = "alsa_input.pci-0000_00_1f.3.analog-stereo";
          }
        ];
        actions.update-props."priority.session" = 3000;
      }
    ];
  };

  systemd.user.services.wireplumber-orgm-default-audio = {
    description = "Set ORGM PipeWire default audio devices";
    wantedBy = [
      "graphical-session.target"
      "wireplumber.service"
    ];
    after = [ "wireplumber.service" ];
    partOf = [ "wireplumber.service" ];
    startLimitBurst = 5;
    startLimitIntervalSec = 10;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${setOrgmDefaultAudio}/bin/pipewire-orgm-default-audio";
    };
  };

  systemd.user.services.orgm-headset-echo-cancel = {
    description = "Cancel desktop audio leaking into the ORGM rear headset microphone";
    wantedBy = [ "pipewire-pulse.service" ];
    after = [ "pipewire-pulse.service" "wireplumber-orgm-default-audio.service" ];
    partOf = [ "pipewire-pulse.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = lib.getExe headsetEchoCancel;
    };
  };
}
