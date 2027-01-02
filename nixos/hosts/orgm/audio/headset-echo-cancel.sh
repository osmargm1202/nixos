source=alsa_input.pci-0000_00_1f.3.analog-stereo
sink=alsa_output.pci-0000_00_1f.3.analog-stereo
filtered_source=orgm_headset_filtered_mic
filtered_sink=orgm_headset_filter_playback

port=''
for _ in $(seq 1 30); do
  if port=$(pactl --format=json list sources | jq -er --arg source "$source" \
    '.[] | select(.name == $source) | .active_port'); then
    break
  fi
  sleep 0.3
done

# Front and rear jacks share the same codec, and both leak playback into the mic.
[[ "$port" == analog-input-rear-mic || "$port" == analog-input-front-mic ]] || exit 0
output_port=$(pactl --format=json list sinks | jq -er --arg sink "$sink" \
  '.[] | select(.name == $sink) | .active_port')
[[ "$output_port" == analog-output-lineout || "$output_port" == analog-output-headphones ]] || exit 0
default_source=$(pactl get-default-source)
default_sink=$(pactl get-default-sink)
[[ "$default_source" == "$source" || "$default_source" == "$filtered_source" ]] || exit 0
[[ "$default_sink" == "$sink" || "$default_sink" == "$filtered_sink" ]] || exit 0

# At 100% the codec applies +60 dB, which clips the mic and amplifies the leakage.
pactl set-source-volume "$source" 40%

if ! pactl get-source-mute "$filtered_source" >/dev/null 2>&1; then
  pactl load-module module-echo-cancel \
    source_master="$source" sink_master="$sink" \
    source_name="$filtered_source" sink_name="$filtered_sink" \
    rate=48000 channels=2 channel_map=front-left,front-right aec_method=webrtc
fi

pactl set-default-sink "$filtered_sink"
pactl set-default-source "$filtered_source"
