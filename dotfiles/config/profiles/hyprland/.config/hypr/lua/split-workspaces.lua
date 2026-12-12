-- The system profile supplies the version paired with this compositor.
local M = {}
local home = os.getenv("HOME") or ""
local state = os.getenv("XDG_STATE_HOME") or home .. "/.local/state"
local data = os.getenv("XDG_DATA_HOME") or home .. "/.local/share"

function M.load()
  local declared = io.open("/etc/orgm-hyprland/split-monitor-workspaces/init.lua", "r")
  if declared then
    declared:close()
    package.path = package.path .. ";/etc/orgm-hyprland/?/init.lua;/etc/orgm-hyprland/?.lua"
    local split = require("split-monitor-workspaces")
    local options = { workspace_count = 10 }
    local primary = hl.get_config("cursor.default_monitor")
    if type(primary) == "string" and primary ~= "" and primary ~= "[[EMPTY]]" then
      options.monitor_priority = { primary }
    end
    split.setup(options)
    return split
  end

  local enabled = io.open(state .. "/orgm-shell-trials/split-workspaces", "r")
  if not enabled then return nil end
  enabled:close()

  local directory = data .. "/orgm-shell-trials/plugins"
  local installed = io.open(directory .. "/split-monitor-workspaces/init.lua", "r")
  if not installed then return nil end
  installed:close()
  package.path = package.path .. ";" .. directory .. "/?/init.lua;" .. directory .. "/?.lua"
  local split = require("split-monitor-workspaces")
  split.setup({ workspace_count = 10 })
  return split
end

return M
