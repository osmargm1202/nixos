hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })
hl.config({
  general = {
    gaps_in = 5,
    gaps_out = 5,
    border_size = 2,
    col = { active_border = "rgba(8bd5caff)", inactive_border = "rgba(363a4fff)" },
  },
  input = {
    kb_layout = "us,latam",
    kb_variant = "altgr-intl,",
    kb_options = "grp:ctrl_space_toggle",
    numlock_by_default = true,
    touchpad = { tap_to_click = true, natural_scroll = false },
  },
})

hl.on("hyprland.start", function()
  hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_SESSION_TYPE XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE")
  hl.exec_cmd("@polkitAgent@")
  hl.exec_cmd("hypridle")
  hl.exec_cmd("swaybg -c '#181926'")
end)

local function launch(key, command)
  hl.bind("SUPER + " .. key, hl.dsp.exec_cmd(command))
end

launch("RETURN", "kitty")
launch("SPACE", "$HOME/.local/bin/orgm-rofi --compositor hyprland -- -show drun")
launch("W", "orgm-browser --restore-or-focus")
launch("M", "orgm-browser --new-tab --prompt")
launch("E", "nautilus --new-window")
launch("A", "kitty --class orgmai-chat -e orgmai new")
launch("L", "orgm-qylock lock")
hl.bind("SUPER + Q", hl.dsp.window.close())
hl.bind("SUPER + SHIFT + E", hl.dsp.exit())

for _, direction in ipairs({ "left", "right", "up", "down" }) do
  local key = direction:upper()
  hl.bind("SUPER + " .. key, hl.dsp.focus({ direction = direction }))
  hl.bind("SUPER + SHIFT + " .. key, hl.dsp.window.move({ direction = direction }))
end

for workspace = 1, 10 do
  local key = tostring(workspace % 10)
  hl.bind("SUPER + " .. key, hl.dsp.focus({ workspace = workspace }))
  hl.bind("SUPER + SHIFT + " .. key, hl.dsp.window.move({ workspace = workspace }))
end
