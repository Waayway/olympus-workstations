-- Known monitors, matched by description (stable across ports and docks; see
-- `hyprctl monitors all`). Plain data: monitor_policy.lua applies it.
--
-- `priority` picks the primary monitor (bar, notifications, and where the gaming
-- workspace opens; no other workspace is tied to a monitor): the enabled monitor with
-- the highest one wins. Unknown monitors get `unknown_priority`. `internal = true`
-- marks a laptop panel, which the policy switches off while an external monitor is
-- connected. `hdr = true` marks an HDR monitor: while it is the primary, ScopeBuddy
-- starts gamescope with --hdr-enabled (games/scopebuddy_home.nix), and the bar's
-- system popover gets an HDR card for it (on/off, SDR brightness and saturation;
-- kept in ~/.local/state/hypr/monitor-tweaks.lua, which wins over the values here).
-- `cm = "hdr"` keeps it in HDR all the time; without it Hyprland only switches to
-- HDR while a fullscreen window asks for it (render.cm_auto_hdr, default 1).
--
-- Monique (or any experiment) can go in monitors.local.lua next to this file
-- (git-ignored); it's applied after these and wins.
return {
    unknown_priority = 20,

    -- Anything not listed below.
    fallback = { mode = "preferred", position = "auto", scale = "auto" },

    list = {
        {
            name = "acer", -- hephaestus' main screen, 4K 144 Hz
            desc = "Acer Technologies X32Q FS 1414012CC3E00",
            priority = 100,
            mode = "3840x2160@143.98",
            position = "1600x0",
            scale = 2,
            bitdepth = 10,
            -- ~1060 nits, BT.2020 (EDID). Always HDR; the desktop's SDR content is
            -- mapped in with sdrbrightness/sdrsaturation (tune them from the bar).
            hdr = true,
            cm = "hdr",
            sdrbrightness = 1.0,
            sdrsaturation = 1.0,
            -- SDR apps are decoded with gamma 2.2, as the panel does in SDR mode. Hyprland's
            -- default is the piecewise sRGB curve, which lifts the shadows and makes SDR
            -- look washed out next to SDR mode.
            sdr_eotf = "gamma22",
            -- SDR black at the panel's black (EDID ~0.003 nit), not Hyprland's 0.2 nit
            -- default, which greys the blacks.
            sdr_min_luminance = 0.005,
        },
        {
            name = "lgtv", -- LG TV on hephaestus' HDMI, right of the acer
            desc = "LG Electronics LG TV SSCR2 0x01010101",
            priority = 40,
            -- Needs "HDMI Ultra HD Deep Colour" on for its input, or the TV offers
            -- HDMI 1.4 only (4K30). Input set to PC, HGIG on, dynamic tone mapping off.
            mode = "3840x2160@120",
            position = "3520x0",
            scale = 2,
            bitdepth = 10,
            -- ~1387 nits target peak (EDID), BT.2020.
            hdr = true,
            cm = "hdr",
            sdr_eotf = "gamma22",
            -- SDR white until hdr-tonemapper's profile sets it (Hyprland's default is 80).
            sdr_max_luminance = 203,
        },
        {
            name = "tv", -- Philips TV downstairs
            desc = "Philips Consumer Electronics Company Philips FTV 0x01010101",
            priority = 90,
            mode = "3840x2160@120",
            position = "1440x0",
            scale = 2.5,
            bitdepth = 10,
            cm = "srgb",
            sdr_min_luminance = 0.2,
            sdr_max_luminance = 80,
        },
        {
            name = "nreal", -- Nreal Air 2 Pro glasses
            desc = "Nreal Air 2 Pro 0x88888800",
            priority = 80,
            mode = "1920x1080@120",
            position = "auto",
            scale = 1,
        },
        {
            name = "lg", -- hephaestus' second screen, left of the acer
            desc = "LG Electronics LG ULTRAGEAR 111MAXSP2986",
            priority = 50,
            mode = "2560x1440@144",
            position = "0x90",
            scale = 1.6,
            -- SDR only: its HDR looks bad. supports_hdr = -1 also stops Hyprland switching
            -- it to HDR for fullscreen HDR apps (render.cm_auto_hdr).
            cm = "srgb",
            supports_hdr = -1,
	    cm = "srgb",
	    supports_hdr = -1,
        },
        {
            name = "laptop", -- hermes' panel (Framework 13)
            desc = "BOE NE135A1M-NY1",
            priority = 10,
            internal = true,
            mode = "preferred",
            position = "auto",
            scale = "auto",
        },
    },
}
