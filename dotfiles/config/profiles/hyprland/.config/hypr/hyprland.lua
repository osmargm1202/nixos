-- Hyprland 0.55 Lua config.
-- Canonical config for this setup; legacy split .conf fallbacks were removed.

require("lua.monitors")
local programs = require("lua.programs")
require("lua.autostart")
require("lua.environment")
require("lua.permissions")
require("lua.look-and-feel")
require("lua.layout")
require("lua.input")
require("lua.keybindings").setup(programs)
require("lua.windows-workspaces")

local config_home = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
local local_config = config_home .. "/hypr/local.lua"
local local_file = io.open(local_config, "r")
if local_file then
  local_file:close()
  dofile(local_config)
end
