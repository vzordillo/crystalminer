-- Shared Slate, Teal & Warm Gold UI design system for crystalminer.
-- Pure-Lua module: zero `core` calls, zero global writes (GSET = 0).

local T = {}

-- Surface & backdrop tokens
T.BG           = "#0F172AF5"   -- canonical solid slate-navy full modal window
T.BG_COMPACT   = "#0F172AF0"   -- bottom-docked prompts (no dim so 3D blocks stay visible)
T.DIM          = "#00000066"   -- consistent full-modal backdrop dim
T.HEADER       = "#1A2438FF"   -- unified top header bar
T.PANEL        = "#141D2EFF"   -- secondary card / sidebar / column panel
T.WELL         = "#0B1120FF"   -- recessed diagram, chat log, text input, map canvas well
T.CARD_DARK    = "#182338FF"   -- inner cards / assistant chat bubbles
T.CARD_USER    = "#1B2C42FF"   -- learner chat bubbles
T.CARD_ERR     = "#361D26FF"   -- notice / warning / error card
T.CARD_OK      = "#16382EFF"   -- success / constructive peak / unlocked card
T.CARD_WARN    = "#382916FF"   -- off-peak / caution card

-- Interactive button tokens
T.BTN               = "#24324AFF"
T.BTN_TEXT          = "#F1F5F9"
T.BTN_PRIMARY       = "#0F766EFF"
T.BTN_PRIMARY_TEXT  = "#FFFFFF"
T.BTN_ACCENT        = "#9A6712FF"
T.BTN_ACCENT_TEXT   = "#FFFBEB"
T.BTN_DANGER        = "#7C2D12FF"
T.BTN_DANGER_TEXT   = "#FEF2F2"
T.BTN_DISABLED      = "#1E2636FF"
T.BTN_DISABLED_TEXT = "#7C8AA3"
T.BTN_CLOSE         = "#334155FF"
T.BTN_CLOSE_TEXT    = "#F1F5F9"

-- Typography & harmonious role accents
T.TITLE     = "#FFD866"        -- canonical warm gold header title
T.SUB       = "#B8C7DC"
T.TEXT      = "#E8EFF8"
T.MUTED     = "#94A3B8"
T.OK_TEXT   = "#7CE8B0"
T.WARN_TEXT = "#FCD34D"
T.ERR_TEXT  = "#FCA5A5"
T.INFO_TEXT = "#9FD8FF"

T.ACCENT = {
	gold    = "#FFD866",
	teal    = "#5EEAD4",
	support = "#5EEAD4",
	prism   = "#C4B5FD",
	library = "#FFD866",
	cafe    = "#FDBA74",
	scout   = "#7DD3FC",
}

-- Canonical geometry constants
T.MARGIN   = 0.35
T.HEADER_H = 1.15
T.CLOSE_W  = 2.00
T.CLOSE_H  = 0.75

local function fmt(n)
	local s = string.format("%.2f", tonumber(n) or 0)
	s = s:gsub("(%.[0-9]-)0+$", "%1"):gsub("%.$", "")
	return s
end

--- Pure-Lua Luanti formspec string escaper (zero `core` dependency).
function T.esc(s)
	return (tostring(s or "")
		:gsub("\\", "\\\\")
		:gsub("%[", "\\[")
		:gsub("%]", "\\]")
		:gsub(";", "\\;")
		:gsub(",", "\\,"))
end

--- Pure-Lua hypertext markup + formspec escaper.
function T.ht_esc(s)
	return T.esc((tostring(s or ""):gsub("\\", "\\\\"):gsub("<", "\\<"):gsub(">", "\\>")))
end

--- Emits canonical formspec_version[4], size, backdrop, and default button styles.
-- `opts.compact = true` anchors the prompt to the bottom without dimming the 3D scene.
function T.preamble(w, h, opts)
	local o = type(opts) == "table" and opts or {}
	local out = {
		"formspec_version[4]size[" .. fmt(w) .. "," .. fmt(h) .. "]",
	}
	if o.compact then
		out[#out + 1] = "position[0.5,0.97]anchor[0.5,1]bgcolor[" .. T.BG_COMPACT .. ";false]"
	else
		out[#out + 1] = "bgcolor[" .. T.BG .. ";both;" .. T.DIM .. "]"
	end
	out[#out + 1] = "style_type[button;bgcolor=" .. T.BTN .. ";textcolor=" .. T.BTN_TEXT .. "]"
	out[#out + 1] = "style_type[button_exit;bgcolor=" .. T.BTN_CLOSE .. ";textcolor=" .. T.BTN_CLOSE_TEXT .. "]"
	return table.concat(out)
end

function T.style_primary(ids)
	return "style[" .. tostring(ids) .. ";bgcolor=" .. T.BTN_PRIMARY .. ";textcolor=" .. T.BTN_PRIMARY_TEXT .. "]"
end

function T.style_accent(ids)
	return "style[" .. tostring(ids) .. ";bgcolor=" .. T.BTN_ACCENT .. ";textcolor=" .. T.BTN_ACCENT_TEXT .. "]"
end

function T.style_danger(ids)
	return "style[" .. tostring(ids) .. ";bgcolor=" .. T.BTN_DANGER .. ";textcolor=" .. T.BTN_DANGER_TEXT .. "]"
end

function T.style_disabled(ids)
	return "style[" .. tostring(ids) .. ";bgcolor=" .. T.BTN_DISABLED .. ";textcolor=" .. T.BTN_DISABLED_TEXT .. "]"
end

function T.style_secondary(ids)
	return "style[" .. tostring(ids) .. ";bgcolor=" .. T.BTN .. ";textcolor=" .. T.BTN_TEXT .. "]"
end

function T.style_close(ids)
	return "style[" .. tostring(ids or "close") .. ";bgcolor=" .. T.BTN_CLOSE .. ";textcolor=" .. T.BTN_CLOSE_TEXT .. "]"
end

--- Dark-themed table styling for /class dashboards.
function T.table_options()
	return "tableoptions[background=" .. T.WELL
		.. ";highlight=" .. T.BTN_PRIMARY
		.. ";highlight_text=" .. T.BTN_PRIMARY_TEXT
		.. ";color=" .. T.TEXT .. ";border=false]"
end

--- Dark-themed inventory slot styling for the Progress Board (`I`).
function T.list_colors()
	return "listcolors[" .. T.CARD_DARK .. ";" .. T.BTN .. ";" .. T.BTN_CLOSE .. ";" .. T.BG .. ";" .. T.TEXT .. "]"
end

--- Builds the canonical top header bar `box[0.35,0.35;W-0.70,h;#1A2438FF]` with title,
-- optional subtitle, and consistent top-right `Close` button at `W - 2.45, 0.55`.
function T.header(w, title, subtitle, opts)
	local o = type(opts) == "table" and opts or {}
	local h = tonumber(o.h) or T.HEADER_H
	local title_col = o.title_color or T.TITLE
	local title_sz = tonumber(o.title_size) or 20
	local sub_sz = tonumber(o.sub_size) or 13
	local sub_col = o.sub_color or T.SUB
	local close_name = o.close_name or "close"
	local close_label = o.close_label or "Close"
	local close_w = tonumber(o.close_w) or T.CLOSE_W
	local close_h = tonumber(o.close_h) or T.CLOSE_H
	local no_close = o.no_close == true
	local reserve_right = tonumber(o.reserve_right) or 0
	local left_pad = tonumber(o.left_pad) or 0
	local hdr_id = o.hdr_id or "hdr"

	local m = T.MARGIN
	local bar_w = w - 2 * m
	local close_x = w - m - 0.10 - close_w
	local close_y = m + (h - close_h) / 2
	local text_x = m + 0.20 + left_pad
	local right_edge = (no_close and (w - m - 0.20) or (close_x - 0.15)) - reserve_right
	local text_w = math.max(2.0, right_edge - text_x)

	local t_str = o.title_raw and tostring(title or "") or T.ht_esc(title or "")
	local ht = "<global size=" .. sub_sz .. " color=" .. sub_col .. ">"
		.. "<style size=" .. title_sz .. " color=" .. title_col .. "><b>" .. t_str .. "</b></style>"
	if subtitle and subtitle ~= "" then
		local s_str = o.sub_raw and tostring(subtitle) or T.ht_esc(subtitle)
		ht = ht .. "\n" .. s_str
	end

	local out = {
		"box[" .. fmt(m) .. "," .. fmt(m) .. ";" .. fmt(bar_w) .. "," .. fmt(h) .. ";" .. T.HEADER .. "]",
		"hypertext[" .. fmt(text_x) .. "," .. fmt(m + 0.09) .. ";" .. fmt(text_w) .. "," .. fmt(h - 0.14)
			.. ";" .. hdr_id .. ";" .. ht .. "]",
	}
	if not no_close then
		out[#out + 1] = T.style_close(close_name)
		out[#out + 1] = "button_exit[" .. fmt(close_x) .. "," .. fmt(close_y) .. ";"
			.. fmt(close_w) .. "," .. fmt(close_h) .. ";" .. close_name .. ";" .. T.esc(close_label) .. "]"
	end
	return table.concat(out)
end

--- Builds a compact header bar for bottom-docked Quiz / Prediction / Clue prompts,
-- including a top-right `Close` button_exit that reserves right width so headers never clip.
function T.compact_header(w, title, subtitle, opts)
	local o = type(opts) == "table" and opts or {}
	local h = tonumber(o.h) or (subtitle and subtitle ~= "" and 0.92 or 0.78)
	local title_col = o.title_color or T.TITLE
	local title_sz = tonumber(o.title_size) or 16
	local sub_sz = tonumber(o.sub_size) or 13
	local sub_col = o.sub_color or T.SUB
	local close_name = o.close_name or "close"
	local close_label = o.close_label or "Close"
	local close_w = tonumber(o.close_w) or 1.45
	local close_h = tonumber(o.close_h) or math.min(0.58, math.max(0.46, h - 0.18))
	local no_close = o.no_close == true
	local reserve_right = tonumber(o.reserve_right) or 0
	local hdr_id = o.hdr_id or "hdr"

	local m = T.MARGIN
	local bar_w = w - 2 * m
	local close_x = w - m - 0.10 - close_w
	local close_y = 0.30 + (h - close_h) / 2
	local text_x = m + 0.20
	local right_edge = (no_close and (w - m - 0.20) or (close_x - 0.15)) - reserve_right
	local text_w = math.max(2.0, right_edge - text_x)

	local t_str = o.title_raw and tostring(title or "") or T.ht_esc(title or "")
	local ht = "<global size=" .. sub_sz .. " color=" .. sub_col .. ">"
		.. "<style size=" .. title_sz .. " color=" .. title_col .. "><b>" .. t_str .. "</b></style>"
	if subtitle and subtitle ~= "" then
		local s_str = o.sub_raw and tostring(subtitle) or T.ht_esc(subtitle)
		ht = ht .. "   " .. s_str
	end
	local out = {
		"box[" .. fmt(m) .. ",0.30;" .. fmt(bar_w) .. "," .. fmt(h) .. ";" .. T.HEADER .. "]",
		"hypertext[" .. fmt(text_x) .. ",0.40;" .. fmt(text_w) .. "," .. fmt(h - 0.14)
			.. ";" .. hdr_id .. ";" .. ht .. "]",
	}
	if not no_close then
		out[#out + 1] = T.style_close(close_name)
		out[#out + 1] = "button_exit[" .. fmt(close_x) .. "," .. fmt(close_y) .. ";"
			.. fmt(close_w) .. "," .. fmt(close_h) .. ";" .. close_name .. ";" .. T.esc(close_label) .. "]"
	end
	return table.concat(out)
end

return T
