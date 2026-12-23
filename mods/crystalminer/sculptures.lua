-- Sculptures in the museum: mineral shapes and symmetry puzzles, each on a marble plinth with
-- a plaque. Pure data (tested in tests/test_guides.lua and tests/test_books.lua): blocks are
-- { dx, dy, dz, colour } from the top centre of the plinth; symmetry, where given, is checked
-- against the engine.

local SC = {}

local function norm(n) return n == 0 and 0 or n end

local function octahedron(r, colour)
	local out = {}
	for x = -r, r do
		for y = -r, r do
			for z = -r, r do
				if math.abs(x) + math.abs(y) + math.abs(z) <= r then out[#out + 1] = { x, y + r, z, colour } end
			end
		end
	end
	return out
end

local function cube(r, colour)
	local out = {}
	for x = -r, r do
		for y = 0, 2 * r do
			for z = -r, r do out[#out + 1] = { x, y, z, colour } end
		end
	end
	return out
end

-- A pinwheel: a post with four hooked arms, a quarter turn apart. Turning works; mirrors do not.
local function pinwheel()
	local out = {}
	for y = 0, 3 do out[#out + 1] = { 0, y, 0, "brown" } end
	local arm = { { 1, 3, 0 }, { 2, 3, 0 }, { 3, 3, 0 }, { 3, 3, 1 } }
	for k = 0, 3 do
		for _, a in ipairs(arm) do
			local x, z = a[1], a[3]
			for _ = 1, k do x, z = -z, x end
			out[#out + 1] = { x, a[2], z, "red" }
		end
	end
	return out
end

-- A lopsided shape and its partner straight through a centre point: symmetry -1 only.
local function inverted_pair()
	local half = { { 1, 1, 0 }, { 2, 1, 0 }, { 3, 1, 0 }, { 3, 2, 0 }, { 1, 1, 1 }, { 1, 1, 2 } }
	local out = {}
	for _, b in ipairs(half) do
		out[#out + 1] = { b[1], b[2] + 3, b[3], "blue" }
		out[#out + 1] = { -b[1], -b[2] + 3, -b[3], "blue" }
	end
	return out
end

-- Rotoinversion -4 around (0, 2, 0): a 5-block vertical pillar plus two 4-block S_4 orbits.
-- Exact point group -4 (13 blocks): achiral with neither a mirror plane nor an inversion centre.
local function roto_bar4()
	local out = {}
	for y = 0, 4 do out[#out + 1] = { 0, y, 0, "grey" } end
	for _, b in ipairs({ { 2, 3, 1 }, { -1, 1, 2 }, { -2, 3, -1 }, { 1, 1, -2 } }) do
		out[#out + 1] = { b[1], b[2], b[3], "purple" }
	end
	for _, b in ipairs({ { 1, 4, 0 }, { 0, 0, 1 }, { -1, 4, 0 }, { 0, 0, -1 } }) do
		out[#out + 1] = { b[1], b[2], b[3], "magenta" }
	end
	return out
end

-- Regular tetrahedron on the cubic grid: exact point group -43m (24 ops, 45 blocks).
-- Yellow vertices highlight the four tetrahedral corners (diamond carbon site symmetry).
local function tetra_bar43m()
	local out = {}
	for x = -2, 2 do
		for y = -2, 2 do
			for z = -2, 2 do
				if x + y + z <= 2 and x - y - z <= 2 and -x + y - z <= 2 and -x - y + z <= 2 then
					local corner = math.abs(x) == 2 and math.abs(y) == 2 and math.abs(z) == 2
					out[#out + 1] = { x, y + 2, z, corner and "yellow" or "cyan" }
				end
			end
		end
	end
	return out
end

-- Helper: applies a list of world-axis symmetry operations around (0, 2, 0) to seed blocks,
-- deduplicating coordinates (normalizing -0 to 0) on top of a 5-block vertical pillar.
local function pillar_orbit(seed, ops, colour)
	local out, seen = {}, {}
	for y = 0, 4 do
		out[#out + 1] = { 0, y, 0, "grey" }
		seen["0," .. y .. ",0"] = true
	end
	for _, p in ipairs(seed) do
		for _, fn in ipairs(ops) do
			local x, y, z = fn(p[1], p[2], p[3])
			x, y, z = norm(x), norm(y + 2), norm(z)
			local key = x .. "," .. y .. "," .. z
			if not seen[key] then
				seen[key] = true
				out[#out + 1] = { x, y, z, colour }
			end
		end
	end
	return out
end

-- Monoclinic 2/m around world y-axis: { 1, (-x,y,-z), (x,-y,z), (-x,-y,-z) }, exact 2/m (21 blocks).
local function monoclinic_2m()
	local seed = { { 1, 1, 0 }, { 2, 1, 0 }, { 2, 1, 1 }, { 1, 2, 0 } }
	local ops = {
		function(x, y, z) return x, y, z end,
		function(x, y, z) return -x, y, -z end,
		function(x, y, z) return x, -y, z end,
		function(x, y, z) return -x, -y, -z end,
	}
	return pillar_orbit(seed, ops, "lime")
end

-- Chiral orthorhombic 222: three perpendicular 2-fold axes, no mirrors or inversion (21 blocks).
local function chiral_222()
	local seed = { { 1, 0, 0 }, { 2, 0, 0 }, { 2, 1, 0 }, { 2, 1, 1 }, { 1, 2, 0 } }
	local ops = {
		function(x, y, z) return x, y, z end,
		function(x, y, z) return -x, y, -z end,
		function(x, y, z) return x, -y, -z end,
		function(x, y, z) return -x, -y, z end,
	}
	return pillar_orbit(seed, ops, "orange")
end

SC.list = {
	{ id = "fluorite", room = "foyer", at = { -12, -40 }, blocks = octahedron(2, "purple"),
		plaque = "# Fluorite: an octahedron\nFluorite crystals often grow as cubes or octahedra, and they split "
			.. "along octahedron faces." },
	{ id = "pyrite", room = "foyer", at = { 12, -40 }, blocks = cube(1, "yellow"),
		plaque = "# Pyrite: a cube\nPyrite, 'fool's gold', often grows as near-perfect cubes, "
			.. "often with fine grooves across the faces." },
	{ id = "halite", room = "information", at = { 52, -40 }, blocks = cube(1, "white"),
		plaque = "# Halite: rock salt\nSalt crystals are cubes, and they break into smaller cubes. "
			.. "See their atoms in Gallery 3." },
	{ id = "pinwheel", room = "gallery1", at = { 46, -16 }, blocks = pinwheel(), symmetry = "4",
		plaque = "# What symmetry? 4\nA quarter turn about the post leaves this sculpture the same. It has no "
			.. "mirror: its mirror image would turn the other way." },
	{ id = "pair", room = "gallery1", at = { -46, -16 }, blocks = inverted_pair(), symmetry = "-1",
		plaque = "# What symmetry? -1\nEvery block has a partner straight through the centre point, the same "
			.. "distance away on the other side. No turn and no mirror leaves it the same: only this inversion." },
	{ id = "roto_bar4", room = "gallery1", at = { 33, -10 }, blocks = roto_bar4(), symmetry = "-4",
		plaque = "# What symmetry? -4\nTurn a quarter turn, then invert through the centre. This rotoinversion "
			.. "makes the shape achiral even with no mirror plane and no inversion centre." },
	{ id = "tetra_bar43m", room = "gallery1", at = { -33, -10 }, blocks = tetra_bar43m(), symmetry = "-43m",
		plaque = "# Tetrahedron: -43m\n24 symmetry operations, with four 3-fold axes and six mirrors, yet no "
			.. "inversion centre. Every carbon atom in diamond sits at a -43m site." },
	{ id = "monoclinic_2m", room = "portal_hall", at = { -18, 73 }, blocks = monoclinic_2m(), symmetry = "2/m",
		plaque = "# What symmetry? 2/m\nA 2-fold axis perpendicular to a mirror plane automatically creates an "
			.. "inversion centre too: 4 operations in all, the monoclinic class of gypsum." },
	{ id = "chiral_222", room = "portal_hall", at = { 18, 73 }, blocks = chiral_222(), symmetry = "222",
		plaque = "# What symmetry? 222\nThree perpendicular 2-fold axes meet at the centre, with no mirrors and "
			.. "no inversion. Purely chiral: its mirror twin turns the other way." },
}

return SC
