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

-- Touchpad gestures (3 fingers), natural-scroll orientation like GNOME/macOS.
-- Vertical: continuous workspace pan that follows the fingers (native gesture).
-- Horizontal: move focus between windows of the current workspace, like
-- Super+Left / Super+Right (fires when the swipe ends).
hl.gesture({ fingers = 3, direction = "vertical", action = "workspace" })

local function gesture_dispatch(dispatcher)
  return function()
    hl.dispatch(dispatcher)
  end
end

hl.gesture({ fingers = 3, direction = "left", action = gesture_dispatch(hl.dsp.focus({ direction = "right" })) })
hl.gesture({ fingers = 3, direction = "right", action = gesture_dispatch(hl.dsp.focus({ direction = "left" })) })
