hl.config({
  input = {
    kb_layout = "us,latam",
    kb_variant = "altgr-intl,",
    kb_model = "",
    kb_options = "grp:ctrl_space_toggle",
    kb_rules = "",
    numlock_by_default = true,
    follow_mouse = 1,
    sensitivity = 0,
    touchpad = {
      natural_scroll = true,
    },
  },
})

-- Touchpad gestures (3 fingers), both continuous pans that follow the fingers.
-- Vertical: pan between workspaces.
-- Horizontal: pan the scrolling layout's tape to see the rest of the windows in
-- the current workspace (the pointer selects the window, so no focus change).
hl.gesture({ fingers = 3, direction = "vertical", action = "workspace" })
hl.gesture({ fingers = 3, direction = "horizontal", action = "scroll_move" })
