local overview = require("lua.overview")
local M = {}


function M.setup(programs)
  local mainMod = "SUPER"
  local split = require("lua.split-workspaces").load()

  local function program(name, fallback)
    return programs[name] or fallback
  end

  -- Help / launchers.
  hl.bind(mainMod .. " + ALT + Y", hl.dsp.exec_cmd("orgm-send-youtube"))
  hl.bind(mainMod .. " + ALT + F12", hl.dsp.exec_cmd("orgm-shell-preview"))
  hl.bind(mainMod .. " + slash", hl.dsp.exec_cmd("hypr-keybindings-help"))
  hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd("kitty"))
  hl.bind(mainMod .. " + SHIFT + Return", hl.dsp.exec_cmd("kitty-servidores"))
  hl.bind(mainMod .. " + CTRL + Return", hl.dsp.exec_cmd("kitty -e tmux -u new-session -A -s main"))
  hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(programs.fileManager))
  hl.bind(mainMod .. " + B", hl.dsp.exec_cmd("chromium"))
  hl.bind(mainMod .. " + SHIFT + W", hl.dsp.exec_cmd("firefox-open-tab --focus"))
  hl.bind(mainMod .. " + W", hl.dsp.exec_cmd("firefox-open-tab --restore-or-focus"))

  hl.bind(mainMod .. " + Z", hl.dsp.exec_cmd("woomer"))

  -- Personal workflows retained on top of the Sway-based desktop bindings.
  hl.bind(mainMod .. " + O", hl.dsp.exec_cmd("hypr-obsidian-open-or-focus"))
  hl.bind(mainMod .. " + CTRL + W", hl.dsp.exec_cmd("windows-rdp toggle"))
  hl.bind(mainMod .. " + A", hl.dsp.exec_cmd("kitty-codex"))
  hl.bind(mainMod .. " + SHIFT + A", hl.dsp.exec_cmd("kitty --class orgmai-config -o remember_window_size=no -o initial_window_width=132c -o initial_window_height=38c -e orgmai prev"))
  hl.bind(mainMod .. " + CTRL + SHIFT + A", hl.dsp.exec_cmd("kitty --class orgmai-config -o remember_window_size=no -o initial_window_width=132c -o initial_window_height=38c -e orgmai config"))
  hl.bind(mainMod .. " + D", hl.dsp.exec_cmd("hypr-rofi-ssh-host"))
  hl.bind(mainMod .. " + Print", hl.dsp.exec_cmd("record_screen_mp4"))
  hl.bind(mainMod .. " + SHIFT + Print", hl.dsp.exec_cmd("record_screen_gif"))
  hl.bind(mainMod .. " + SHIFT + Tab", hl.dsp.exec_cmd("hypr-video-timer"))

  -- Launchers and control center.
  hl.bind(mainMod .. " + Space", hl.dsp.exec_cmd(program("app_launcher", "hypr-app-launcher")))
  hl.bind(mainMod .. " + ALT + Space", hl.dsp.exec_cmd(program("control_center", "hypr-main-menu")))
  hl.bind(mainMod .. " + CTRL + R", hl.dsp.layout("togglesplit"))
  hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("firefox-open-tab --new-tab --prompt"))
  hl.bind(mainMod .. " + CTRL + M", hl.dsp.exec_cmd("hypr-rofi-open-file-dir"))
  hl.bind(mainMod .. " + SHIFT + M", hl.dsp.exec_cmd("hypr-rofi-open-file-terminal"))
  hl.bind(mainMod .. " + CTRL + G", hl.dsp.exec_cmd("hypr-shader-menu"))
  hl.bind(mainMod .. " + Escape", hl.dsp.exec_cmd("firefox-tabs"))
  hl.bind(mainMod .. " + C", hl.dsp.exec_cmd("hypr-rofi-calc"))
  hl.bind(mainMod .. " + CTRL + period", hl.dsp.exec_cmd("rofi-symbols"))
  hl.bind(mainMod .. " + ALT + E", hl.dsp.exec_cmd(program("power_menu", "wlogout_uniqe")))
  hl.bind(mainMod .. " + CTRL + P", hl.dsp.exec_cmd(program("power_menu", "wlogout_uniqe")))
  hl.bind(mainMod .. " + L", hl.dsp.exec_cmd(program("lock", "hypr-lock")))
  hl.bind(mainMod .. " + ALT + L", hl.dsp.exec_cmd(program("lock", "hyprlock")))
  hl.bind(mainMod .. " + V", hl.dsp.exec_cmd("orgm-hyprland clipboard"))
  hl.bind(mainMod .. " + F10", hl.dsp.exec_cmd("kitty --class pulsemixer -e pulsemixer"))
  hl.bind("CTRL + Space", hl.dsp.exec_cmd("hyprctl switchxkblayout all next"))

  -- Scratchpad equivalent: special workspace.
  hl.bind(mainMod .. " + S", hl.dsp.workspace.toggle_special("magic"))
  hl.bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic", follow = false }))
  hl.bind(mainMod .. " + CTRL + S", hl.dsp.window.move({ workspace = "current" }))

  -- Media keys.
  hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("volume-osd up"), { repeating = true, locked = true })
  hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("volume-osd down"), { repeating = true, locked = true })
  hl.bind("XF86AudioMute", hl.dsp.exec_cmd("volume-osd mute"), { locked = true })
  hl.bind("CTRL + XF86AudioRaiseVolume", hl.dsp.exec_cmd("mic-volume-osd up"), { repeating = true })
  hl.bind("CTRL + XF86AudioLowerVolume", hl.dsp.exec_cmd("mic-volume-osd down"), { repeating = true })
  hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("mic-volume-osd mute"), { locked = true })
  hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
  hl.bind("XF86AudioStop", hl.dsp.exec_cmd("playerctl stop"), { locked = true })
  hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })
  hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
  hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightness-osd up"), { repeating = true, locked = true })
  hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightness-osd down"), { repeating = true, locked = true })
  hl.bind("Print", hl.dsp.exec_cmd("orgm-hyprland screenshot region"))
  hl.bind("CTRL + Print", hl.dsp.exec_cmd("orgm-hyprland screenshot full"))
  hl.bind("ALT + Print", hl.dsp.exec_cmd("orgm-hyprland screenshot region"))
  -- Same shortcut on every compositor, for keyboards without a Print key.
  hl.bind(mainMod .. " + SHIFT + P", hl.dsp.exec_cmd("orgm-hyprland screenshot region"))

  hl.bind(mainMod .. " + P", hl.dsp.exec_cmd("orgm-hyprland wallpaper-pick"))
  hl.bind(mainMod .. " + ALT + W", hl.dsp.exec_cmd("orgm-hyprland wallpaper-random"))

  hl.bind(mainMod .. " + CTRL + O", hl.dsp.exec_cmd("orgm-osk toggle"))

  -- Window/session controls.
  hl.bind(mainMod .. " + Tab", overview.toggle("orgm-hyprland windows"))
  overview.bind_navigation(mainMod)
  hl.bind("ALT + Tab", overview.toggle("orgm-hyprland windows"))
  hl.bind("ALT + SHIFT + Tab", overview.toggle("orgm-hyprland windows prev"))
  hl.bind(mainMod .. " + Q", hl.dsp.window.close())
  hl.bind(mainMod .. " + SHIFT + Q", hl.dsp.exec_cmd("hypr-kill-windows"))
  hl.bind(mainMod .. " + SHIFT + E", hl.dsp.exit())
  hl.bind("CTRL + ALT + Delete", hl.dsp.exit())
  hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen({ mode = 1 }))
  hl.bind(mainMod .. " + SHIFT + F", hl.dsp.window.fullscreen({ mode = 0 }))
  hl.bind(mainMod .. " + SHIFT + Space", hl.dsp.window.float({ action = "toggle" }))
  hl.bind(mainMod .. " + G", hl.dsp.group.toggle())
  hl.bind(mainMod .. " + T", hl.dsp.layout("togglesplit"))
  hl.bind(mainMod .. " + CTRL + C", hl.dsp.window.center())
  hl.bind(mainMod .. " + R", hl.dsp.layout("colresize +conf"))

  -- Group navigation (tabbed windows): Win+` next, Win+Shift+` back
  hl.bind(mainMod .. " + grave", hl.dsp.group.next())
  hl.bind(mainMod .. " + SHIFT + grave", hl.dsp.group.prev())
  hl.bind(mainMod .. " + CTRL + minus", hl.dsp.window.resize({ x = -20, y = 0, relative = true }))
  hl.bind(mainMod .. " + CTRL + equal", hl.dsp.window.resize({ x = 20, y = 0, relative = true }))
  hl.bind(mainMod .. " + SHIFT + minus", hl.dsp.window.resize({ x = 0, y = -20, relative = true }))
  hl.bind(mainMod .. " + SHIFT + equal", hl.dsp.window.resize({ x = 0, y = 20, relative = true }))
  hl.bind(mainMod .. " + ALT + left", hl.dsp.window.resize({ x = -40, y = 0, relative = true }), { repeating = true })
  hl.bind(mainMod .. " + ALT + right", hl.dsp.window.resize({ x = 40, y = 0, relative = true }), { repeating = true })
  hl.bind(mainMod .. " + ALT + up", hl.dsp.window.resize({ x = 0, y = -40, relative = true }), { repeating = true })
  hl.bind(mainMod .. " + ALT + down", hl.dsp.window.resize({ x = 0, y = 40, relative = true }), { repeating = true })

  -- Focus / move.
  local dirs = { left = "left", down = "down", up = "up", right = "right", h = "left", j = "down", k = "up" }
  local moveDirs = { left = "l", down = "d", up = "u", right = "r", h = "l", j = "d", k = "u", l = "r" }
  for key, dir in pairs(dirs) do
    hl.bind(mainMod .. " + " .. key, hl.dsp.focus({ direction = dir }))
  end


  for key, dir in pairs(moveDirs) do
    hl.bind(mainMod .. " + CTRL + " .. key, hl.dsp.window.move({ direction = dir }))
  end

  -- Match Sway/i3: Shift+arrows move windows; keep Ctrl aliases above.
  for _, key in ipairs({ "left", "down", "up", "right" }) do
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ direction = moveDirs[key] }), { repeating = true })
  end

  -- Workspaces.
  hl.bind(mainMod .. " + Home", hl.dsp.focus({ workspace = 1 }))
  hl.bind(mainMod .. " + End", hl.dsp.focus({ workspace = 10 }))
  hl.bind(mainMod .. " + CTRL + Home", hl.dsp.window.move({ workspace = 1 }))
  hl.bind(mainMod .. " + CTRL + End", hl.dsp.window.move({ workspace = 10 }))
  hl.bind(mainMod .. " + Page_Down", hl.dsp.focus({ workspace = "r-1" }))
  hl.bind(mainMod .. " + Page_Up", hl.dsp.focus({ workspace = "r+1" }))
  hl.bind(mainMod .. " + U", hl.dsp.focus({ workspace = "r-1" }))
  hl.bind(mainMod .. " + I", hl.dsp.focus({ workspace = "r+1" }))
  hl.bind(mainMod .. " + CTRL + Page_Down", hl.dsp.window.move({ workspace = "r-1" }))
  hl.bind(mainMod .. " + CTRL + Page_Up", hl.dsp.window.move({ workspace = "r+1" }))
  hl.bind(mainMod .. " + CTRL + U", hl.dsp.window.move({ workspace = "r-1" }))
  hl.bind(mainMod .. " + CTRL + I", hl.dsp.window.move({ workspace = "r+1" }))

  for i = 1, 10 do
    local key = i % 10
    hl.bind(mainMod .. " + " .. key, split and split.workspace(tostring(i)) or hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. key, split and split.move_to_workspace(tostring(i)) or hl.dsp.window.move({ workspace = i }))
  end

  -- Mouse.
  hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
  hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })
  hl.bind(mainMod .. " + mouse_up", split and split.cycle_workspaces("next") or hl.dsp.focus({ workspace = "r+1" }))
  hl.bind(mainMod .. " + mouse_down", split and split.cycle_workspaces("prev") or hl.dsp.focus({ workspace = "r-1" }))
end

return M
