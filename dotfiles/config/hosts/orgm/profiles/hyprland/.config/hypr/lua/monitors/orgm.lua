-- Host-specific monitor layout for orgm/osmar; it must work on a fresh install, where
-- nwg-displays has not written ~/.config/hypr/monitors.lua yet.
-- DP-3: primary (LG UltraGear). HDMI-A-1: portable panel to its right.
-- Both displays use scale 1 for homogeneous pointer and UI sizing.
--
-- Keep DP-3 in SDR. With automatic HDR (Hyprland's default) the NVIDIA driver rejects every
-- atomic modeset on this DisplayPort: Hyprland retries forever, reports 2560x1440, and the
-- panel keeps the previous signal, so the desktop looks zoomed or wrongly sized.
hl.config({ ["render.cm_auto_hdr"] = 0, ["cursor.default_monitor"] = "DP-3" })
hl.monitor({
  output = "DP-3", mode = "2560x1440@164.96", position = "0x0", scale = 1, transform = 0,
  bitdepth = 8, cm = "srgb", vrr = 0, supports_hdr = -1,
})
hl.monitor({ output = "HDMI-A-1", mode = "1920x1080@60.0", position = "2560x360", scale = 1 })

-- Keep DP-3 as Hyprland's default/main workspace target.
-- Without explicit default workspace rules, Hyprland may pick HDMI-A-1 as the active/default monitor on startup.
hl.workspace_rule({ workspace = "1", monitor = "DP-3", default = true, persistent = true })
hl.workspace_rule({ workspace = "3", monitor = "HDMI-A-1", default = true, persistent = true })

-- nwg-dock: raise dock above waybar bottom_bar (42px tall, margin-bottom=0).
-- Without this, the dock hotspot (y=1434) is hidden behind waybar and never triggers.
hl.env("HYPR_NWG_DOCK_MARGIN_BOTTOM", "42")
