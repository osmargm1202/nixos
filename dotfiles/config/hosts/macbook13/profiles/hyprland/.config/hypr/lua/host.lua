-- Isolated clock screen on the internal panel (see lua/monitors/macbook13.lua).
-- Its own workspace is named, so it is never one of 1-10, never a scratchpad,
-- and "r-1"/"r+1" navigation (relative to the focused monitor) cannot reach it.
local output = "eDP-1"
local class = "^clock-screen$"

hl.workspace_rule({
  workspace = "name:clock", monitor = output, default = true, persistent = true,
  no_border = true, no_rounding = true, no_shadow = true, decorate = false,
  gaps_in = 0, gaps_out = 0,
})

hl.window_rule({
  match = { class = class },
  workspace = "name:clock silent",
  no_focus = true,
  no_initial_focus = true,
  no_follow_mouse = true,
  opacity = "1.0 override 1.0 override 1.0 override",
  tag = "-hyprglass_enabled",
  suppress_event = "activate activatefocus",
})

-- The static fullscreen rule does not stick on a silent, unfocused workspace.
hl.on("window.open", function(w)
  if w.class == "clock-screen" then
    hl.dispatch(hl.dsp.window.fullscreen({ window = w, action = "set", mode = "fullscreen" }))
  end
end)

hl.on("hyprland.start", function()
  hl.exec_cmd("kitty --class clock-screen -o confirm_os_window_close=0 peaclock")
end)
