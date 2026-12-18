-- Jmol element colours, derived from exhibit_elements.lua (single source of truth).
-- See: http://jmol.sourceforge.net/jscolors/; values from ASE jmol_colors.
local core_ref = rawget(_G, "core")
local cm = rawget(_G, "crystalminer")
local elements
if cm and cm.exhibit_elements then
	elements = cm.exhibit_elements
elseif cm and cm.load then
	elements = cm.load("exhibit_elements.lua")
elseif core_ref and core_ref.get_modpath then
	elements = dofile(core_ref.get_modpath("crystalminer") .. "/exhibit_elements.lua")
else
	elements = require("exhibit_elements")
end

local colours = {}
for element, entry in pairs(elements) do colours[element] = entry.hex end
return colours
