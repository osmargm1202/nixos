-- Evaluate the real visual config at the compositor API boundary.
local root = assert(arg[1])
for _, game_mode in ipairs({ false, true }) do
  package.loaded["lua.game-mode"] = { enabled = function() return game_mode end, preferences = function() return {vrr=false,tearing=false} end }
  local config, animations = nil, {}
  local glass, glass_layers = nil, {}
  hl = {
    get_config = function() end,
    plugin = { load = function() end },
    config = function(value) config = value end,
    curve = function() end,
    animation = function(value) animations[value.leaf] = value end,
  }
  dofile(root .. "/dotfiles/config/profiles/hyprland/.config/hypr/lua/look-and-feel.lua")
  assert(config.general.layout == "scrolling", "Hyprland must retain the scrolling layout")
  assert(config.animations.enabled == not game_mode,
    "global animations must be enabled outside game mode and disabled inside it")
  for _, leaf in ipairs({ "windows", "windowsIn", "windowsOut", "fade", "layers" }) do
    assert(animations[leaf].enabled == not game_mode, leaf .. " must follow game mode")
  end
  assert(config.decoration.blur.enabled == not game_mode, "native blur must work without HyprGlass")

  hl.plugin.hyprglass = {
    config = function(value) glass = value end,
    layer = function(namespace, settings) glass_layers[namespace] = settings end,
    preset = function() end,
  }
  dofile(root .. "/dotfiles/config/profiles/hyprland/.config/hypr/lua/look-and-feel.lua")
  assert(glass.enabled == not game_mode and glass.layers.enabled == not game_mode,
    "HyprGlass windows and layers must follow game mode")
  assert(not config.decoration.blur.enabled, "HyprGlass must own blur when loaded")
  for _, namespace in ipairs({
    "waybar", "rofi", "nwg-dock", "nwg-dock-hyprland",
    "noctalia-bar-default", "noctalia-panel", "noctalia-attached-panel", "noctalia-dock",
    "caelestia-drawers", "ml4w-statusbar", "ml4w-sidebar", "ml4w-dock",
    "minflair-bar", "minflair-convex", "minflair-widget",
  }) do
    assert(glass_layers[namespace], namespace .. " must be eligible for glass")
  end
  for _, namespace in ipairs({ "*", "quickshell", "noctalia-wallpaper", "caelestia-background" }) do
    assert(not glass_layers[namespace], namespace .. " must stay outside the glass allowlist")
  end
end
print("PASS: native transitions and shared HyprGlass layers follow game mode")
