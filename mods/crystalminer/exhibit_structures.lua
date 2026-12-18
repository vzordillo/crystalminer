-- Shared exhibit grid constants and helpers (conversion/validation lives in exhibit_live.lua).

local M = {}

-- The baked and live grids use one block per 0.7 Angstrom uniformly across every model.
M.BLOCK_ANGSTROM = 0.7

function M.atom_node(element, colours)
	return colours and colours[element] and element or "grey"
end

--- Blocks covered by the inclusive baked extent { lo, hi }.
function M.footprint(record)
	return { record.hi[1] - record.lo[1] + 1, record.hi[2] - record.lo[2] + 1, record.hi[3] - record.lo[3] + 1 }
end

return M
