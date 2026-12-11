-- Optional split-monitor-workspaces release for this compositor.
local M = {}
local home = os.getenv("HOME") or ""
local state = os.getenv("XDG_STATE_HOME") or home .. "/.local/state"
local data = os.getenv("XDG_DATA_HOME") or home .. "/.local/share"

function M.load()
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
