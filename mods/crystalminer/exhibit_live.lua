-- Pure runtime pipeline for live MPContribs crystal exhibits.
-- Loaded with loadfile(...)(element_table).

local elements = ...
local M = {}

M.BLOCK_ANGSTROM = 0.7
M.MAX_SITES = 120
M.MAX_GAP = 6
M.MAX_CELL_HEIGHT = 24
M.MAX_DOTS = 600
M.ANIONS = { O = true, S = true, Se = true, Te = true, F = true, Cl = true, Br = true, I = true, N = true }

-- Standard Allred-Pauling electronegativity values (CRC Handbook / Pauling scale, Z = 1..96)
-- for ordering cations before anions in inorganic display formulas. Noble gases without standard
-- Pauling values (He, Ne, Ar) default to 99 so they sort last with alphabetical tie-breaking.
M.ELECTRONEGATIVITY = {
	H = 2.20, Li = 0.98, Be = 1.57, B = 2.04, C = 2.55, N = 3.04, O = 3.44, F = 3.98,
	Na = 0.93, Mg = 1.31, Al = 1.61, Si = 1.90, P = 2.19, S = 2.58, Cl = 3.16,
	K = 0.82, Ca = 1.00, Sc = 1.36, Ti = 1.54, V = 1.63, Cr = 1.66, Mn = 1.55,
	Fe = 1.83, Co = 1.88, Ni = 1.91, Cu = 1.90, Zn = 1.65, Ga = 1.81, Ge = 2.01,
	As = 2.18, Se = 2.55, Br = 2.96, Kr = 3.00,
	Rb = 0.82, Sr = 0.95, Y = 1.22, Zr = 1.33, Nb = 1.60, Mo = 2.16, Tc = 1.90,
	Ru = 2.20, Rh = 2.28, Pd = 2.20, Ag = 1.93, Cd = 1.69, In = 1.78, Sn = 1.96,
	Sb = 2.05, Te = 2.10, I = 2.66, Xe = 2.60,
	Cs = 0.79, Ba = 0.89, La = 1.10, Ce = 1.12, Pr = 1.13, Nd = 1.14, Pm = 1.13,
	Sm = 1.17, Eu = 1.20, Gd = 1.20, Tb = 1.20, Dy = 1.22, Ho = 1.23, Er = 1.24,
	Tm = 1.25, Yb = 1.10, Lu = 1.27, Hf = 1.30, Ta = 1.50, W = 2.36, Re = 1.90,
	Os = 2.20, Ir = 2.20, Pt = 2.28, Au = 2.54, Hg = 2.00, Tl = 1.62, Pb = 2.33,
	Bi = 2.02, Po = 2.00, At = 2.20, Rn = 2.20,
	Fr = 0.70, Ra = 0.90, Ac = 1.10, Th = 1.30, Pa = 1.50, U = 1.38, Np = 1.36,
	Pu = 1.28, Am = 1.30, Cm = 1.30,
}

local MAX_FORMULA_COUNT = 1e9

local function is_finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function valid_count(n)
	return is_finite(n) and n >= 1 and n <= MAX_FORMULA_COUNT and math.floor(n) == n
end

local function wrapped(f) return f - math.floor(f) end

local function rounded_grid(point, minimum)
	return {
		math.floor((point[1] - minimum[1]) / M.BLOCK_ANGSTROM + 0.5),
		math.floor((point[2] - minimum[2]) / M.BLOCK_ANGSTROM + 0.5),
		math.floor((point[3] - minimum[3]) / M.BLOCK_ANGSTROM + 0.5),
	}
end

local function key(p) return p[1] .. ":" .. p[2] .. ":" .. p[3] end

local function line_voxels(start, finish)
	local distance = math.max(math.abs(finish[1] - start[1]), math.abs(finish[2] - start[2]), math.abs(finish[3] - start[3]))
	local steps = math.max(1, math.ceil(distance / 0.5))
	local out = {}
	for step = 0, steps do
		local fraction = step / steps
		local p = {
			math.floor(start[1] + (finish[1] - start[1]) * fraction + 0.5),
			math.floor(start[2] + (finish[2] - start[2]) * fraction + 0.5),
			math.floor(start[3] + (finish[3] - start[3]) * fraction + 0.5),
		}
		out[key(p)] = p
	end
	return out
end

local function sorted_voxels(set, with_metal)
	local out = {}
	for _, p in pairs(set) do out[#out + 1] = p end
	table.sort(out, function(a, b)
		for axis = 1, 3 do if a[axis] ~= b[axis] then return a[axis] < b[axis] end end
		return (with_metal and (a[4] or "") or "") < (with_metal and (b[4] or "") or "")
	end)
	return out
end

local function max_fractional_gaps(record)
	local lengths = { record.lattice.a, record.lattice.b, record.lattice.c }
	local gaps = {}
	for axis = 1, 3 do
		local values = {}
		for _, site in ipairs(record.sites) do values[#values + 1] = wrapped(site.abc[axis]) end
		table.sort(values)
		local largest = 0
		for i = 1, #values do
			local next_value = values[i % #values + 1]
			local gap = next_value - values[i]
			if i == #values then gap = gap + 1 end
			largest = math.max(largest, gap)
		end
		gaps[axis] = largest * lengths[axis]
	end
	return gaps
end
M.max_fractional_gaps = max_fractional_gaps

function M.is_bulk(record)
	for _, gap in ipairs(max_fractional_gaps(record)) do if gap > M.MAX_GAP then return false end end
	return true
end

local function cartesian(record)
	local matrix, points, minimum = record.lattice.matrix, {}, { math.huge, math.huge, math.huge }
	for _, site in ipairs(record.sites) do
		local f = { wrapped(site.abc[1]), wrapped(site.abc[2]), wrapped(site.abc[3]) }
		local p = {}
		for axis = 1, 3 do
			p[axis] = f[1] * matrix[1][axis] + f[2] * matrix[2][axis] + f[3] * matrix[3][axis]
			minimum[axis] = math.min(minimum[axis], p[axis])
		end
		points[#points + 1] = p
	end
	return points, minimum
end

function M.convert(record)
	local points, minimum = cartesian(record)
	local atoms, used, size = {}, {}, { 0, 0, 0 }
	for i, point in ipairs(points) do
		local grid = rounded_grid(point, minimum)
		if used[key(grid)] then return nil, "two atoms share grid cell " .. key(grid) end
		used[key(grid)] = true
		local element = record.sites[i].species[1].element
		atoms[#atoms + 1] = { grid[1], grid[2], grid[3], element }
		for axis = 1, 3 do size[axis] = math.max(size[axis], grid[axis] + 1) end
	end
	return { atoms = atoms, box = size, points = points, minimum = minimum }
end

local function inside(p, lo, hi)
	return p[1] >= lo[1] and p[1] <= hi[1] and p[2] >= lo[2] and p[2] <= hi[2] and p[3] >= lo[3] and p[3] <= hi[3]
end

local function reduce_pairs(counts)
	local gcd
	for _, count in pairs(counts) do
		if is_finite(count) and count > 0 and math.floor(count) == count then
			local a, b = count, gcd or count
			while b > 0 and is_finite(b) do
				local r = a % b
				if not is_finite(r) then break end
				a, b = b, r
			end
			gcd = a
		end
	end
	local reduced = {}
	if not gcd or not is_finite(gcd) or gcd <= 0 then return reduced end
	for element, count in pairs(counts) do
		if is_finite(count) and count > 0 and math.floor(count) == count then
			reduced[#reduced + 1] = { element, count / gcd }
		end
	end
	return reduced
end

local function reduce_counts(counts)
	local reduced = reduce_pairs(counts)
	table.sort(reduced, function(a, b) return a[1] < b[1] end)
	local formula, anonymous = {}, {}
	for _, pair in ipairs(reduced) do
		formula[#formula + 1] = pair[1] .. tostring(pair[2])
		anonymous[#anonymous + 1] = pair[2]
	end
	table.sort(anonymous)
	for i, count in ipairs(anonymous) do anonymous[i] = tostring(count) end
	return table.concat(formula), table.concat(anonymous, ",") .. "-" .. #reduced
end

local function site_counts(record)
	local counts = {}
	for _, site in ipairs(record.sites) do
		local element = site.species[1].element
		counts[element] = (counts[element] or 0) + 1
	end
	return counts
end

-- Human-readable reduced formula: omits "1" subscripts, uses IUPAC Hill order (C, H, then
-- alphabetical) when both C and H are present, and otherwise orders by Pauling electronegativity
-- ascending (cations before anions) with alphabetical tie-breaking.
local function format_display_counts(counts)
	local reduced = reduce_pairs(counts)
	local organic = (counts.C or 0) > 0 and (counts.H or 0) > 0
	table.sort(reduced, function(a, b)
		local ea, eb = a[1], b[1]
		if organic then
			if ea == "C" then return true end
			if eb == "C" then return false end
			if ea == "H" then return true end
			if eb == "H" then return false end
			return ea < eb
		end
		local xa = M.ELECTRONEGATIVITY[ea] or 99
		local xb = M.ELECTRONEGATIVITY[eb] or 99
		if xa ~= xb then return xa < xb end
		return ea < eb
	end)
	local parts = {}
	for _, pair in ipairs(reduced) do
		parts[#parts + 1] = pair[1] .. (pair[2] == 1 and "" or tostring(pair[2]))
	end
	return table.concat(parts)
end

function M.display_formula(record)
	if type(record) ~= "table" or type(record.sites) ~= "table" then return "" end
	return format_display_counts(site_counts(record))
end

local function formula_keys(record)
	return reduce_counts(site_counts(record))
end
M.formula_keys = formula_keys

function M.fingerprint(record)
	if type(record.sites) ~= "table" then return M.fingerprint_formula(record.formula or "") end
	local formula, anonymous = formula_keys(record)
	return { formula = formula, anonymous = anonymous }
end

local function add_counts(into, from, multiplier)
	if not valid_count(multiplier) then return false end
	local pending = {}
	for element, count in pairs(from) do
		local total = (into[element] or 0) + count * multiplier
		if not valid_count(total) then return false end
		pending[element] = total
	end
	for element, total in pairs(pending) do into[element] = total end
	return true
end

-- Strict parser for formula-like structure names used by the filtered API list. A trailing
-- -<digits> is a structure suffix, not part of the formula; malformed names (including unclosed
-- parentheses, empty groups, or zero/overflowing multipliers) return nil so the detail record stays authority.
local function parse_strict_formula(text)
	local function group(index, closing)
		local counts = {}
		while index <= #text do
			local character = text:sub(index, index)
			if closing and character == closing then
				if next(counts) == nil then return nil, index end
				return counts, index + 1
			end
			if character == "(" then
				local nested
				nested, index = group(index + 1, ")")
				if not nested then return nil, index end
				local digits = text:match("^(%d*)", index)
				local multiplier = digits == "" and 1 or tonumber(digits)
				if not valid_count(multiplier) or not add_counts(counts, nested, multiplier) then return nil, index end
				index = index + #digits
			elseif character:match("%u") then
				local element = text:match("^([A-Z][a-z]?)", index)
				local digits = text:match("^(%d*)", index + #element)
				local multiplier = digits == "" and 1 or tonumber(digits)
				if not valid_count(multiplier) then return nil, index end
				local total = (counts[element] or 0) + multiplier
				if not valid_count(total) then return nil, index end
				counts[element] = total
				index = index + #element + #digits
			else
				return nil, index
			end
		end
		if closing or next(counts) == nil then return nil, index end
		return counts, index
	end
	local counts, index = group(1, nil)
	if not counts or index <= #text then return nil end
	return counts
end

function M.name_fingerprint(name)
	if type(name) ~= "string" then return nil end
	local text = name:gsub("%-%d+$", "")
	local counts = parse_strict_formula(text)
	if not counts then return nil end
	local formula, anonymous = reduce_counts(counts)
	return { formula = formula, anonymous = anonymous }
end

function M.fingerprint_formula(text)
	if type(text) ~= "string" then text = "" end
	local strict = M.name_fingerprint(text)
	if strict then return strict end
	-- Lenient fallback for formulas with prefixes/separators (e.g. "alpha-SrTiO3", "CaO.H2O"):
	-- advance index strictly past every matched token and apply balanced parenthesized multipliers.
	local function parse_balanced(start)
		local sub, i, had_token = {}, start, false
		while i <= #text do
			local ch = text:sub(i, i)
			if ch == ")" then
				if not had_token then return nil end
				return sub, i + 1
			elseif ch == "(" then
				local nested, nxt = parse_balanced(i + 1)
				if not nested then return nil end
				local digits = text:match("^(%d*)", nxt)
				local mult = digits == "" and 1 or tonumber(digits)
				had_token = true
				if valid_count(mult) then add_counts(sub, nested, mult) end
				i = nxt + #digits
			elseif ch:match("%u") then
				local el, digits = text:match("^([A-Z][a-z]?)(%d*)", i)
				local mult = digits == "" and 1 or tonumber(digits)
				had_token = true
				if valid_count(mult) then
					local total = (sub[el] or 0) + mult
					if valid_count(total) then sub[el] = total end
				end
				i = i + #el + #digits
			else
				return nil
			end
		end
		return nil
	end
	local counts, index = {}, 1
	while index <= #text do
		local ch = text:sub(index, index)
		if ch == "(" then
			local nested, nxt = parse_balanced(index + 1)
			if nested then
				local digits = text:match("^(%d*)", nxt)
				local mult = digits == "" and 1 or tonumber(digits)
				if valid_count(mult) then add_counts(counts, nested, mult) end
				index = nxt + #digits
			else
				index = index + 1
			end
		elseif ch:match("%u") then
			local el, digits = text:match("^([A-Z][a-z]?)(%d*)", index)
			local mult = digits == "" and 1 or tonumber(digits)
			if valid_count(mult) then
				local total = (counts[el] or 0) + mult
				if valid_count(total) then counts[el] = total end
			end
			index = index + #el + #digits
		else
			index = index + 1
		end
	end
	local formula, anonymous = reduce_counts(counts)
	return { formula = formula, anonymous = anonymous }
end

function M.similar_fingerprint(fingerprint, fingerprints)
	for _, existing in ipairs(fingerprints or {}) do
		if existing.formula == fingerprint.formula or existing.anonymous == fingerprint.anonymous then return true end
	end
	return false
end

function M.filter_name_candidates(list, fingerprints, tried)
	local candidates, similar = {}, 0
	for _, item in ipairs(list or {}) do
		if type(item) == "table" and item.id and not (tried and tried[item.id]) then
			local fingerprint = M.name_fingerprint(item.name)
			if fingerprint and M.similar_fingerprint(fingerprint, fingerprints) then similar = similar + 1
			else candidates[#candidates + 1] = item end
		end
	end
	return candidates, similar
end

function M.similar(record, fingerprints)
	local fingerprint = M.fingerprint(record)
	for _, existing in ipairs(fingerprints or {}) do
		if existing.formula == fingerprint.formula or existing.anonymous == fingerprint.anonymous then return true, fingerprint end
	end
	return false, fingerprint
end

-- The next candidate must differ from every other room's current record and from this
-- room's previous record. A and B are both compared by similar().
function M.exclusion_fingerprints(entries, previous, current)
	local out = {}
	for _, entry in ipairs(entries or {}) do
		if entry ~= current and entry.record then out[#out + 1] = entry.fingerprint or M.fingerprint(entry.record) end
	end
	if previous then out[#out + 1] = previous end
	return out
end

local function make_geometry(record, converted)
	local matrix, minimum = record.lattice.matrix, converted.minimum
	local corners = {}
	for f1 = 0, 1 do for f2 = 0, 1 do for f3 = 0, 1 do
		local p = {}
		for axis = 1, 3 do p[axis] = f1 * matrix[1][axis] + f2 * matrix[2][axis] + f3 * matrix[3][axis] end
		corners[#corners + 1] = rounded_grid(p, minimum)
	end end end
	local atom_voxels, extent = {}, {}
	for _, atom in ipairs(converted.atoms) do atom_voxels[key(atom)] = true; extent[#extent + 1] = atom end
	for _, corner in ipairs(corners) do extent[#extent + 1] = corner end
	local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	for _, p in ipairs(extent) do for axis = 1, 3 do lo[axis] = math.min(lo[axis], p[axis]); hi[axis] = math.max(hi[axis], p[axis]) end end
	local fp1, fp2, fp3 = hi[1] - lo[1] + 1, hi[2] - lo[2] + 1, hi[3] - lo[3] + 1
	if not (fp1 + 2 <= 19 and fp2 + 2 <= 19) then return nil, "horizontal footprint is too large" end
	if not (fp3 <= M.MAX_CELL_HEIGHT) then return nil, "cell is too tall" end
	local cell_set, edge_pairs = {}, { { 1, 2 }, { 1, 3 }, { 1, 5 }, { 2, 4 }, { 2, 6 }, { 3, 4 },
		{ 3, 7 }, { 4, 8 }, { 5, 6 }, { 5, 7 }, { 6, 8 }, { 7, 8 } }
	for _, edge in ipairs(edge_pairs) do for voxel, p in pairs(line_voxels(corners[edge[1]], corners[edge[2]])) do cell_set[voxel] = p end end
	local bonds, anion_count = {}, 0
	for _, site in ipairs(record.sites) do if M.ANIONS[site.species[1].element] then anion_count = anion_count + 1 end end
	local function add_bond(metal_i, neighbour_i, metal)
		local metal_point, neighbour_point = converted.points[metal_i], converted.points[neighbour_i]
		local el1 = record.sites[metal_i].species[1].element
		local r1 = elements[el1] and elements[el1].radius or 1.5
		local el2 = record.sites[neighbour_i].species[1].element
		local r2 = elements[el2] and elements[el2].radius or 1.5
		for s1 = -1, 1 do for s2 = -1, 1 do for s3 = -1, 1 do
			local shift = { s1, s2, s3 }
			local image = {}
			for axis = 1, 3 do image[axis] = neighbour_point[axis]
				+ shift[1] * matrix[1][axis] + shift[2] * matrix[2][axis] + shift[3] * matrix[3][axis] end
			local distance = 0
			for axis = 1, 3 do distance = distance + (image[axis] - metal_point[axis]) ^ 2 end
			if math.sqrt(distance) < 1.25 * (r1 + r2) then
				local start, finish = rounded_grid(metal_point, minimum), rounded_grid(image, minimum)
				for voxel, p in pairs(line_voxels(start, finish)) do
					if inside(p, lo, hi) and not atom_voxels[key(p)] and (not bonds[voxel] or metal < bonds[voxel][4]) then
						p[4] = metal; bonds[voxel] = p
					end
				end
			end
		end end end
	end
	for i, site in ipairs(record.sites) do
		local metal = site.species[1].element
		if not M.ANIONS[metal] then
			for j, other in ipairs(record.sites) do
				if M.ANIONS[other.species[1].element] then add_bond(i, j, metal) end
			end
		end
	end
	if anion_count == 0 then
		for i, site in ipairs(record.sites) do
			local el_i = site.species[1].element
			for j, other in ipairs(record.sites) do
				local el_j = other.species[1].element
				if i ~= j and el_i ~= el_j then
					add_bond(i, j, el_i < el_j and el_i or el_j)
				end
			end
		end
	end
	local cell = {}
	for voxel, p in pairs(cell_set) do if inside(p, lo, hi) and not atom_voxels[voxel] and not bonds[voxel] then cell[#cell + 1] = p end end
	local sorted_bonds = sorted_voxels(bonds, true)
	for _, p in ipairs(sorted_bonds) do p[4] = p[4] end
	table.sort(cell, function(a, b) for axis = 1, 3 do if a[axis] ~= b[axis] then return a[axis] < b[axis] end end return false end)
	return { atoms = converted.atoms, box = converted.box, lo = lo, hi = hi, cell = cell, bonds = sorted_bonds }
end

local function valid_lattice(lat)
	if type(lat) ~= "table" or type(lat.matrix) ~= "table" then return false, "missing lattice matrix" end
	if not (is_finite(lat.a) and lat.a > 0 and is_finite(lat.b) and lat.b > 0 and is_finite(lat.c) and lat.c > 0) then
		return false, "invalid lattice lengths"
	end
	if not (is_finite(lat.alpha) and lat.alpha > 0 and lat.alpha < 180
		and is_finite(lat.beta) and lat.beta > 0 and lat.beta < 180
		and is_finite(lat.gamma) and lat.gamma > 0 and lat.gamma < 180) then
		return false, "invalid lattice angles"
	end
	local m = lat.matrix
	if #m ~= 3 then return false, "invalid lattice matrix" end
	for i = 1, 3 do
		if type(m[i]) ~= "table" or #m[i] ~= 3 then return false, "invalid lattice matrix" end
		for j = 1, 3 do
			if not is_finite(m[i][j]) then return false, "invalid lattice matrix" end
		end
	end
	local det = m[1][1] * (m[2][2] * m[3][3] - m[2][3] * m[3][2])
		- m[1][2] * (m[2][1] * m[3][3] - m[2][3] * m[3][1])
		+ m[1][3] * (m[2][1] * m[3][2] - m[2][2] * m[3][1])
	if not (is_finite(det) and math.abs(det) > 1e-9) then return false, "degenerate lattice matrix" end
	return true
end

function M.prepare(record)
	if type(record) ~= "table" then return nil, "missing lattice matrix" end
	local lat_ok, lat_err = valid_lattice(record.lattice)
	if not lat_ok then return nil, lat_err end
	if type(record.id) ~= "string" or #record.id == 0 then return nil, "missing record id" end
	if record.name ~= nil and type(record.name) ~= "string" then return nil, "invalid record name" end
	if record.formula ~= nil and type(record.formula) ~= "string" then return nil, "invalid formula" end
	if type(record.sites) ~= "table" or #record.sites == 0 or #record.sites > M.MAX_SITES then return nil, "unsupported atom count" end
	for _, site in ipairs(record.sites) do
		if type(site) ~= "table" or type(site.abc) ~= "table" or #site.abc ~= 3
			or not (is_finite(site.abc[1]) and is_finite(site.abc[2]) and is_finite(site.abc[3]))
			or type(site.species) ~= "table" or #site.species ~= 1
			or type(site.species[1]) ~= "table" or site.species[1].occu ~= 1 then
			return nil, "disordered or incomplete site"
		end
		if type(site.species[1].element) ~= "string" or not elements[site.species[1].element] then return nil, "unknown element" end
	end
	if not M.is_bulk(record) then return nil, "structure is not bulk" end
	local converted, err = M.convert(record)
	if not converted then return nil, err end
	local output, gerr = make_geometry(record, converted)
	if not output then return nil, gerr end
	local fp = M.footprint(output)
	if fp[1] + 2 > 19 or fp[2] + 2 > 19 then return nil, "horizontal footprint is too large" end
	if fp[3] > M.MAX_CELL_HEIGHT then return nil, "cell is too tall" end
	if #output.bonds < 1 then return nil, "structure has no bonds" end
	if #output.bonds + #output.cell > M.MAX_DOTS then return nil, "too many marker dots" end
	output.id, output.name, output.md5 = record.id, record.name, record.md5
	output.formula = (record.formula and #record.formula > 0) and record.formula or M.display_formula(record)
	output.lattice, output.sites = record.lattice, #record.sites
	return output
end

function M.footprint(record)
	return { record.hi[1] - record.lo[1] + 1, record.hi[2] - record.lo[2] + 1, record.hi[3] - record.lo[3] + 1 }
end

function M.dots(record, origin)
	local dots = {}
	local function add(voxel, colour, kind, size)
		dots[#dots + 1] = { pos = { x = origin.x + voxel[1] - record.lo[1],
			y = origin.y + voxel[3] - record.lo[3], z = origin.z + voxel[2] - record.lo[2] },
			colour = colour, kind = kind, size = size }
	end
	for _, voxel in ipairs(record.bonds) do add(voxel, "#FFFFFF", "bonds", 1.7) end
	for _, voxel in ipairs(record.cell) do add(voxel, "#FF8C00", "cells", 1.2) end
	return dots
end

return M
