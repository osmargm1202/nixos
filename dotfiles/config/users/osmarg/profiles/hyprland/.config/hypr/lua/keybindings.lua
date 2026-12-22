local overview = require("lua.overview")
local M = {}

local function bind_shell_actions(actions)
  local home = os.getenv("HOME") or ""
  local config = os.getenv("XDG_CONFIG_HOME") or home .. "/.config"
  local runtime = os.getenv("XDG_RUNTIME_DIR")
  local load_overrides = loadfile(config .. "/hypr/shell-keys.lua")
  local overrides = load_overrides and load_overrides() or {}
  local chords = {}

  for _, profile in ipairs({ "base", "noctalia", "caelestia", "ml4w", "hyde", "minflair", "lickintosh" }) do
    local keys = overrides[profile] or {}
    for _, action in ipairs(actions) do
      local chord = keys[action.name] or action.key
      chords[chord] = chords[chord] or {}
      local fallback = "'" .. action.fallback:gsub("'", "'\\''") .. "'"
      local command = "orgm-shell-preview action " .. action.name .. " " .. fallback
      chords[chord][profile] = profile == "base" and action.base_handler or function() hl.exec_cmd(command) end
    end
  end

  for chord, commands in pairs(chords) do
    hl.bind(chord, function()
      local active = runtime and io.open(runtime .. "/orgm-shell-preview.mode", "r")
      local profile = active and active:read("*l") or "base"
      if active then active:close() end
      if commands[profile] then commands[profile]() end
    end)
  end
end


function M.setup(programs)
  local mainMod = "SUPER"
  local split = require("lua.split-workspaces").load()

  local function program(name, fallback)
    return programs[name] or fallback
  end

  local function toggle_split()
    local workspace = hl.get_active_special_workspace() or hl.get_active_workspace()
    local layout = workspace and workspace.tiled_layout
    if layout == "scrolling" then
      hl.dispatch(hl.dsp.layout("consume_or_expel prev"))
    elseif layout == "dwindle" then
      hl.dispatch(hl.dsp.layout("togglesplit"))
    end
  end

  -- Help / launchers.
  hl.bind(mainMod .. " + ALT + Y", hl.dsp.exec_cmd("orgm-send-youtube"))
  hl.bind(mainMod .. " + ALT + P", hl.dsp.exec_cmd("orgm-shell-hub"))
  hl.bind(mainMod .. " + slash", hl.dsp.exec_cmd("hypr-keybindings-help"))
  hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd("kitty"))
  hl.bind(mainMod .. " + SHIFT + Return", hl.dsp.exec_cmd("kitty-servidores"))
  hl.bind(mainMod .. " + CTRL + Return", hl.dsp.exec_cmd("kitty -e tmux -u new-session -A -s main"))
  hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(programs.fileManager))
  hl.bind(mainMod .. " + B", hl.dsp.exec_cmd("chromium"))
  hl.bind(mainMod .. " + A", hl.dsp.exec_cmd("kitty-codex"))
  hl.bind(mainMod .. " + SHIFT + A", hl.dsp.exec_cmd("kitty --class orgmai-config -o remember_window_size=no -o initial_window_width=132c -o initial_window_height=38c -e orgmai prev"))
  hl.bind(mainMod .. " + CTRL + SHIFT + A", hl.dsp.exec_cmd("kitty --class orgmai-config -o remember_window_size=no -o initial_window_width=132c -o initial_window_height=38c -e orgmai config"))
  -- Personal workflows kept from the Osmar user layer.
  hl.bind(mainMod .. " + O", hl.dsp.exec_cmd("hypr-obsidian-open-or-focus"))
  hl.bind(mainMod .. " + CTRL + W", hl.dsp.exec_cmd("windows-rdp toggle"))
  hl.bind(mainMod .. " + D", hl.dsp.exec_cmd("hypr-rofi-ssh-host"))
  hl.bind(mainMod .. " + Print", hl.dsp.exec_cmd("record_screen_mp4"))
  hl.bind(mainMod .. " + SHIFT + Print", hl.dsp.exec_cmd("record_screen_gif"))
  hl.bind(mainMod .. " + SHIFT + Tab", hl.dsp.exec_cmd("hypr-video-timer"))
  hl.bind(mainMod .. " + SHIFT + W", hl.dsp.exec_cmd("firefox-open-tab --focus"))
  hl.bind(mainMod .. " + W", hl.dsp.exec_cmd("firefox-open-tab --restore-or-focus"))

  hl.bind(mainMod .. " + Z", hl.dsp.exec_cmd("woomer"))

  -- Launchers and control center.
  bind_shell_actions({
    { name = "launcher", key = mainMod .. " + Space", fallback = program("app_launcher", "hypr-app-launcher") },
    { name = "control", key = mainMod .. " + ALT + Space", fallback = program("control_center", "hypr-main-menu") },
    { name = "clipboard", key = mainMod .. " + V", fallback = "orgm-hyprland clipboard" },
    { name = "wallpaper", key = mainMod .. " + P", fallback = "orgm-hyprland wallpaper-pick" },
    { name = "wallpaper-random", key = mainMod .. " + ALT + W", fallback = "orgm-hyprland wallpaper-random" },
    { name = "screenshot", key = mainMod .. " + SHIFT + P", fallback = "orgm-hyprland screenshot region" },
    { name = "gaming", key = mainMod .. " + ALT + G", fallback = "hypr-game-mode toggle" },
    { name = "caffeine", key = mainMod .. " + ALT + C", fallback = "orgm-hyprland-desktop control-action caffeine" },
    { name = "switcher", key = "ALT + Tab", fallback = "orgm-hyprland windows", base_handler = function() hl.exec_cmd("orgm-window-switcher") end },
    { name = "switcher-prev", key = "ALT + SHIFT + Tab", fallback = "orgm-hyprland windows prev", base_handler = function() hl.exec_cmd("orgm-window-switcher") end },
  })
  hl.bind(mainMod .. " + ALT + T", hl.dsp.exec_cmd("orgm-shell-preview appearance"))
  hl.bind(mainMod .. " + SHIFT + T", hl.dsp.exec_cmd("orgm-shell-preview action themes"))
  hl.bind(mainMod .. " + CTRL + T", hl.dsp.exec_cmd("orgm-shell-preview action import-themes"))
  hl.bind(mainMod .. " + CTRL + R", toggle_split)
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
  hl.bind(mainMod .. " + CTRL + O", hl.dsp.exec_cmd("orgm-osk toggle"))

  -- Window/session controls.
  hl.bind(mainMod .. " + Tab", hl.dsp.focus({ last = true }), { description = "Focus previous window" })
  overview.bind_navigation(mainMod)
  hl.bind(mainMod .. " + Q", hl.dsp.window.close())
  hl.bind(mainMod .. " + SHIFT + Q", hl.dsp.exec_cmd("hypr-kill-windows"))
  hl.bind(mainMod .. " + SHIFT + E", hl.dsp.exit())
  hl.bind("CTRL + ALT + Delete", hl.dsp.exit())
  hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen({ mode = 1 }))
  hl.bind(mainMod .. " + SHIFT + F", hl.dsp.window.fullscreen({ mode = 0 }))
  hl.bind(mainMod .. " + SHIFT + Space", hl.dsp.window.float({ action = "toggle" }))
  hl.bind(mainMod .. " + G", hl.dsp.group.toggle())
  hl.bind(mainMod .. " + T", toggle_split, { description = "Toggle window split or column stacking" })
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
