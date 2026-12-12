-- Native plugin registration runs during every config evaluation, not exec-once.
local M = {}
local registered_path

local function readable(path)
  local file = io.open(path, "rb")
  if not file then return false end
  file:close()
  return true
end

function M.register()
  if registered_path then return registered_path end
  local config = os.getenv("XDG_CONFIG_HOME")
  if not config or config == "" then config = (os.getenv("HOME") or "") .. "/.config" end
  if readable("/etc/orgm-hyprland/disable-scrolloverview")
      or readable(config .. "/hypr/disable-scrolloverview") then return nil end
  if not (hl.plugin and type(hl.plugin.load) == "function") then return nil end
  local state = os.getenv("XDG_STATE_HOME")
  if not state or state == "" then state = (os.getenv("HOME") or "") .. "/.local/state" end
  for _, path in ipairs({
    "/etc/scrolloverview.so",
    state .. "/orgm-hyprland-tools/scrolloverview/lib/libscrolloverview.so",
  }) do
    if readable(path) then
      hl.plugin.load(path)
      registered_path = path
      return path
    end
  end
  return nil
end

function M.toggle(fallback)
  return function()
    local plugin = hl.plugin and hl.plugin.scrolloverview
    if plugin and type(plugin.overview) == "function" then
      local ok, action = pcall(plugin.overview, "toggle")
      -- The pinned API executes directly inside a keybind, but returns a
      -- dispatcher callback outside it; support either without a silent no-op.
      if ok and type(action) == "function" then ok = pcall(action) end
      if ok then return end
    end
    hl.exec_cmd(fallback)
  end
end

function M.bind_navigation(mod)
  local plugin = hl.plugin and hl.plugin.scrolloverview
  if not (plugin and plugin.navigate and hl.define_submap) then return end
  hl.define_submap("scrolloverview", function()
    local function navigate(key, direction)
      hl.bind(key, function() plugin.navigate(direction) end)
    end
    navigate(mod .. " + mouse_up", "right")
    navigate(mod .. " + mouse_down", "left")
    for _, key in ipairs({ "left", "right", "up", "down" }) do navigate(key, key) end
    hl.bind("Return", function() plugin.overview("select") end)
    hl.bind("Escape", function() plugin.overview("off") end)
    hl.bind("mouse:272", function()
      plugin.overview("select")
      plugin.window("select")
      plugin.overview("off")
    end)
    hl.bind(mod .. " + Tab", function() plugin.overview("off") end)
  end)
end

return M
