local game_mode = require("lua.game-mode").enabled()
local performance = require("lua.game-mode").preferences()
local visual_effects = not game_mode

local focus_plugin = io.open("/etc/orgm-hyprland/hyprfocus.so", "rb")
if focus_plugin then
  focus_plugin:close()
  hl.plugin.load("/etc/orgm-hyprland/hyprfocus.so")
  -- Config verification parses Lua without loading native plugins.
  if hl.get_config("plugin.hyprfocus.keyboard_focus_animation") ~= nil then
    hl.config({ plugin = { hyprfocus = {
      enable = visual_effects,
      keyboard_focus_animation = "flash",
      mouse_focus_animation = "flash",
    } } })
  end
end

if hl.plugin and hl.plugin.scrolloverview then
  hl.plugin.scrolloverview.configure({
    gesture_distance = 300,
    scale = 0.5,
    workspace_gap = 24,
    layout = "vertical",
    wallpaper = 0,
    blur = visual_effects,
  })
end

local glass_path = "/etc/orgm-hyprland/hyprglass.so"
local glass_file = io.open(glass_path, "rb")
if not glass_file then
  local state = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")
  glass_path = state .. "/orgm-hyprland-tools/hyprglass/lib/hyprglass.so"
  glass_file = io.open(glass_path, "rb")
end
if glass_file then
  glass_file:close()
  hl.plugin.load(glass_path)
end
local hg = hl.plugin and hl.plugin.hyprglass
if hg then
  hg.config({
    enabled = visual_effects,
    manage_window_blur = visual_effects,
    default_theme = "dark",
    default_preset = "glass",
    layers = { enabled = visual_effects },
  })
  hg.preset("glass", {
    blur_strength = 1.2,
    refraction_strength = 10.0,
    fresnel_strength = 0.72,
    specular_strength = 1.05,
    bevel_strength = 0.65,
    bevel_size = 4.0,
    focus_light = 0.55,
    dark = { brightness = 1.03, adaptive_dim = 0.12 },
  })
  -- Share the layer allowlist across the shells; wallpapers stay outside it.
  -- ORGM and HyDE
  hg.layer("waybar", { preset = "glass", mask_threshold = 0.1 })
  hg.layer("rofi", { preset = "glass", mask_threshold = 0.1 })
  hg.layer("nwg-dock", { preset = "glass", mask_threshold = 0.1 })
  hg.layer("nwg-dock-hyprland", { preset = "glass", mask_threshold = 0.1 })
  -- Noctalia
  hg.layer("noctalia-bar-default", { mask_threshold = 0.1 })
  hg.layer("noctalia-panel", { mask_threshold = 0.15 })
  hg.layer("noctalia-attached-panel", { mask_threshold = 0.15 })
  hg.layer("noctalia-dock", { mask_threshold = 0.15 })
  -- Caelestia draws its bar and panels together on one fullscreen surface.
  hg.layer("caelestia-drawers", { mask_mode = "contour", mask_threshold = 0.15 })
  -- ML4W
  hg.layer("ml4w-statusbar", { mask_mode = "alpha", mask_threshold = 0.15 })
  hg.layer("ml4w-sidebar", { mask_mode = "alpha", mask_threshold = 0.15 })
  hg.layer("ml4w-dock", { mask_mode = "alpha", mask_threshold = 0.15 })
  -- MinFlair draws the Convex style and the Island bar on separate surfaces.
  hg.layer("minflair-bar", { mask_mode = "contour", mask_threshold = 0.15 })
  hg.layer("minflair-convex", { mask_mode = "contour", mask_threshold = 0.15 })
  hg.layer("minflair-widget", { mask_mode = "contour", mask_threshold = 0.15 })
end

hl.config({
  general = {
    gaps_in = game_mode and 0 or 5,
    -- The exclusive-zone dock reserves its own width. Keep only the normal
    -- inter-window gap here, instead of reserving the dock a second time.
    gaps_out = game_mode and 0 or { top = 5, right = 5, bottom = 5, left = 5 },
    border_size = 0,
    col = {
      active_border = { colors = { "rgba(8aadf4ee)", "rgba(f5a97fee)" }, angle = 45 },
      inactive_border = "rgba(363a4faa)",
    },
    resize_on_border = false,
    allow_tearing = game_mode and performance.tearing,
    layout = "scrolling",
  },


  -- Preserve normal presentation when Game Mode is off. VRR is opt-in and
  -- fullscreen-only; the monitor/driver still decide whether it can engage.
  misc = { vrr = game_mode and performance.vrr and 2 or 0 },

  group = {
    col = {
      border_active = { colors = { "rgba(ff3355ee)", "rgba(b455ffee)" }, angle = 45 },
      border_inactive = { colors = { "rgba(80305099)", "rgba(5a3d8a99)" }, angle = 45 },
      border_locked_active = { colors = { "rgba(ff6b35ee)", "rgba(b455ffee)" }, angle = 45 },
      border_locked_inactive = { colors = { "rgba(5a223899)", "rgba(3f2a6099)" }, angle = 45 },
    },
    groupbar = {
      font_size = 24,
      height = 42,
      gradients = visual_effects,
      col = {
        active = "rgba(8aadf4ee)",
        inactive = "rgba(00161acc)",
        locked_active = "rgba(f5a97fee)",
        locked_inactive = "rgba(00161acc)",
      },
    },
  },

  decoration = {
    rounding = game_mode and 0 or 8,
    rounding_power = 2,
    active_opacity = game_mode and 1.0 or 0.97,
    inactive_opacity = game_mode and 1.0 or 0.91,
    fullscreen_opacity = 1.0,
    shadow = {
      enabled = visual_effects,
      range = 10,
      render_power = 3,
      color = "rgba(00000070)",
    },
    blur = {
      enabled = visual_effects and not hg,
    },
  },

  animations = {
    enabled = visual_effects,
  },
})




hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } })
hl.curve("almostLinear", { type = "bezier", points = { { 0.5, 0.5 }, { 0.75, 1 } } })
hl.curve("quick", { type = "bezier", points = { { 0.15, 0 }, { 0.1, 1 } } })
hl.curve("wind", { type = "bezier", points = { { 0.05, 0.9 }, { 0.1, 1.05 } } })
hl.curve("overshot", { type = "bezier", points = { { 0.18, 0.95 }, { 0.22, 1.03 } } })

local function hypr_menu_env_path()
  local config_home = os.getenv("XDG_CONFIG_HOME")
  if config_home == nil or config_home == "" then
    local home = os.getenv("HOME")
    if home == nil or home == "" then
      return nil
    end
    config_home = home .. "/.config"
  end
  return config_home .. "/rofi/hypr-menu.env"
end

local function read_workspace_animation_env_file()
  local path = hypr_menu_env_path()
  if path == nil then
    return nil
  end

  local file = io.open(path, "r")
  if file == nil then
    return nil
  end

  for line in file:lines() do
    local value = line:match("^%s*HYPR_WORKSPACE_ANIMATION%s*=%s*(.-)%s*$")
    if value ~= nil and value ~= "" then
      file:close()
      return value
    end
  end

  file:close()
  return nil
end

local function workspace_animation_preset()
  local value = os.getenv("HYPR_WORKSPACE_ANIMATION")
  if value == nil or value == "" then
    value = read_workspace_animation_env_file()
  end
  if value == nil or value == "" then
    value = "fade"
  end

  local presets = {
    fade = { enabled = true, speed = 1.94, bezier = "almostLinear", style = "fade" },
    slide = { enabled = true, speed = 5, bezier = "wind", style = "slide" },
    slidevert = { enabled = true, speed = 5, bezier = "wind", style = "slidevert" },
    slidefade = { enabled = true, speed = 5, bezier = "wind", style = "slidefade 20%" },
    slidefadevert = { enabled = true, speed = 5, bezier = "wind", style = "slidefadevert 20%" },
    hyde = { enabled = true, speed = 5, bezier = "wind" },
    limefrenzy = { enabled = true, speed = 5, bezier = "overshot", style = "slidevert" },
    off = { enabled = false, speed = 1, bezier = "default" },
  }
  return presets[value] or presets.fade
end

local workspace_animation = workspace_animation_preset()

hl.animation({ leaf = "global", enabled = visual_effects, speed = 10, bezier = "default" })
hl.animation({ leaf = "border", enabled = visual_effects, speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows", enabled = visual_effects, speed = 4.79, bezier = "easeOutQuint" })
hl.animation({ leaf = "windowsIn", enabled = visual_effects, speed = 4.1, bezier = "easeOutQuint", style = "popin 87%" })
hl.animation({ leaf = "windowsOut", enabled = visual_effects, speed = 1.49, bezier = "almostLinear", style = "popin 87%" })
hl.animation({ leaf = "fade", enabled = visual_effects, speed = 3.03, bezier = "quick" })
hl.animation({ leaf = "layers", enabled = visual_effects, speed = 3.81, bezier = "easeOutQuint" })
hl.animation({
  leaf = "workspaces",
  enabled = visual_effects and workspace_animation.enabled,
  speed = workspace_animation.speed,
  bezier = workspace_animation.bezier,
  style = workspace_animation.style,
})
