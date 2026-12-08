-- Recovery layout; NWG Displays owns ~/.config/hypr/monitors.lua after edits.
-- The external monitor is the desktop. The internal panel (partly damaged) is the
-- isolated clock screen: it sits 20000 px away so the pointer can never reach it.
hl.monitor({ output = "eDP-1", mode = "preferred", position = "20000x0", scale = 2 })
hl.monitor({ output = "", mode = "preferred", position = "0x0", scale = 1 })
