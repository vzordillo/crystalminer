#!/usr/bin/env python3
"""Convert checked-in MPContribs samples in data/mpcontribs/ to compact game-grid data."""

import json
import math
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_ORDER = ("MgMn4O8-0", "SrTiO3", "CaTiO3")
BLOCK_ANGSTROM = 0.7
ANIONS = {"O", "S", "Se", "Te", "F", "Cl", "Br", "I", "N"}

# Pauling electronegativities matching mods/crystalminer/exhibit_live.lua for
# consistent display-formula ordering (cations before anions; Hill order when
# both C and H are present).
PAULING = {
	"H": 2.20, "Li": 0.98, "Be": 1.57, "B": 2.04, "C": 2.55, "N": 3.04, "O": 3.44, "F": 3.98,
	"Na": 0.93, "Mg": 1.31, "Al": 1.61, "Si": 1.90, "P": 2.19, "S": 2.58, "Cl": 3.16,
	"K": 0.82, "Ca": 1.00, "Sc": 1.36, "Ti": 1.54, "V": 1.63, "Cr": 1.66, "Mn": 1.55,
	"Fe": 1.83, "Co": 1.88, "Ni": 1.91, "Cu": 1.90, "Zn": 1.65, "Ga": 1.81, "Ge": 2.01,
	"As": 2.18, "Se": 2.55, "Br": 2.96, "Kr": 3.00, "Rb": 0.82, "Sr": 0.95, "Y": 1.22,
	"Zr": 1.33, "Nb": 1.60, "Mo": 2.16, "Tc": 1.90, "Ru": 2.20, "Rh": 2.28, "Pd": 2.20,
	"Ag": 1.93, "Cd": 1.69, "In": 1.78, "Sn": 1.96, "Sb": 2.05, "Te": 2.10, "I": 2.66,
	"Xe": 2.60, "Cs": 0.79, "Ba": 0.89, "La": 1.10, "Ce": 1.12, "Pr": 1.13, "Nd": 1.14,
	"Pm": 1.13, "Sm": 1.17, "Eu": 1.20, "Gd": 1.20, "Tb": 1.20, "Dy": 1.22, "Ho": 1.23,
	"Er": 1.24, "Tm": 1.25, "Yb": 1.10, "Lu": 1.27, "Hf": 1.30, "Ta": 1.50, "W": 2.36,
	"Re": 1.90, "Os": 2.20, "Ir": 2.20, "Pt": 2.28, "Au": 2.54, "Hg": 2.00, "Tl": 1.62,
	"Pb": 2.33, "Bi": 2.02, "Po": 2.00, "At": 2.20, "Rn": 2.20, "Fr": 0.70, "Ra": 0.90,
	"Ac": 1.10, "Th": 1.30, "Pa": 1.50, "U": 1.38, "Np": 1.36, "Pu": 1.28, "Am": 1.30,
	"Cm": 1.30,
}


def load_covalent_radii():
	"""Parse Cordero covalent radii from mods/crystalminer/exhibit_elements.lua."""
	path = os.path.join(ROOT, "mods", "crystalminer", "exhibit_elements.lua")
	with open(path, encoding="utf-8") as source:
		text = source.read()
	radii = {
		match.group(1): float(match.group(2))
		for match in re.finditer(r"\b([A-Z][a-z]?)\s*=\s*\{[^}]*\bradius\s*=\s*([0-9.]+)", text)
	}
	if not radii:
		raise RuntimeError("no covalent radii parsed from " + path)
	return radii


def discover_samples():
	"""Discover data/mpcontribs/*.json dynamically, keeping canonical fallback order first."""
	sample_dir = os.path.join(ROOT, "data", "mpcontribs")
	found = {
		name[:-5]
		for name in os.listdir(sample_dir)
		if name.endswith(".json") and not name.startswith(".")
	}
	ordered = [name for name in DEFAULT_ORDER if name in found]
	ordered.extend(sorted(found - set(DEFAULT_ORDER)))
	return ordered


def max_fractional_gaps(record):
	lengths = (record["lattice"]["a"], record["lattice"]["b"], record["lattice"]["c"])
	gaps = []
	for axis, length in enumerate(lengths):
		values = sorted(site["abc"][axis] % 1.0 for site in record["sites"])
		largest = max(
			(values[index + 1] - values[index]) if index + 1 < len(values)
			else (values[0] - values[index] + 1.0)
			for index in range(len(values))
		)
		gaps.append(largest * length)
	return gaps


def check_bulk(record):
	gaps = max_fractional_gaps(record)
	if max(gaps) > 6.0:
		raise ValueError("record %s has a vacuum gap of %.3f A; only bulk structures are allowed" %
					 (record["id"], max(gaps)))


def rounded_grid(point, minimum):
	return tuple(math.floor((point[axis] - minimum[axis]) / BLOCK_ANGSTROM + 0.5) for axis in range(3))


def line_voxels(start, end):
	steps = max(1, int(math.ceil(max(abs(end[axis] - start[axis]) for axis in range(3)) / 0.5)))
	voxels = set()
	for step in range(steps + 1):
		fraction = step / steps
		voxels.add(tuple(math.floor(start[axis] + (end[axis] - start[axis]) * fraction + 0.5) for axis in range(3)))
	return voxels


def convert(record, radii):
	matrix = record["lattice"]["matrix"]
	points = []
	for site in record["sites"]:
		f1, f2, f3 = (value % 1.0 for value in site["abc"])
		points.append([
			f1 * matrix[0][axis] + f2 * matrix[1][axis] + f3 * matrix[2][axis]
			for axis in range(3)
		])
	minimum = [min(point[axis] for point in points) for axis in range(3)]
	atoms = []
	seen = set()
	for point, site in zip(points, record["sites"]):
		grid = rounded_grid(point, minimum)
		atom = (grid[0], grid[1], grid[2], site["species"][0]["element"])
		if atom[:3] in seen:
			raise ValueError("two atoms share a grid cell in " + record["id"])
		seen.add(atom[:3])
		atoms.append(atom)

	atom_voxels = {atom[:3] for atom in atoms}
	box = [max(atom[axis] for atom in atoms) + 1 for axis in range(3)]
	corners = []
	for f1 in (0, 1):
		for f2 in (0, 1):
			for f3 in (0, 1):
				point = [f1 * matrix[0][axis] + f2 * matrix[1][axis] + f3 * matrix[2][axis]
						for axis in range(3)]
				corners.append(rounded_grid(point, minimum))
	extent_points = list(atom_voxels) + corners
	lo = [min(point[axis] for point in extent_points) for axis in range(3)]
	hi = [max(point[axis] for point in extent_points) for axis in range(3)]

	cell = set()
	edge_pairs = ((0, 1), (0, 2), (0, 4), (1, 3), (1, 5), (2, 3),
				  (2, 6), (3, 7), (4, 5), (4, 6), (5, 7), (6, 7))
	for first, second in edge_pairs:
		cell.update(line_voxels(corners[first], corners[second]))

	def inside(point):
		return all(lo[axis] <= point[axis] <= hi[axis] for axis in range(3))

	bonds = {}
	sites = record["sites"]
	anion_count = sum(1 for site in sites if site["species"][0]["element"] in ANIONS)

	def add_bond(metal_i, neighbour_i, metal):
		metal_point = points[metal_i]
		neighbour_point = points[neighbour_i]
		neighbour = sites[neighbour_i]["species"][0]["element"]
		bond_limit = 1.25 * (radii.get(metal, 1.5) + radii.get(neighbour, 1.5))
		for s1 in (-1, 0, 1):
			for s2 in (-1, 0, 1):
				for s3 in (-1, 0, 1):
					shift = (s1, s2, s3)
					image = [neighbour_point[axis] + sum(shift[row] * matrix[row][axis] for row in range(3))
							 for axis in range(3)]
					distance = math.sqrt(sum((image[axis] - metal_point[axis]) ** 2 for axis in range(3)))
					if distance < bond_limit:
						for voxel in line_voxels(rounded_grid(metal_point, minimum), rounded_grid(image, minimum)):
							if inside(voxel) and voxel not in atom_voxels and (voxel not in bonds or metal < bonds[voxel]):
								bonds[voxel] = metal

	for i, site in enumerate(sites):
		metal = site["species"][0]["element"]
		if metal not in ANIONS:
			for j, other in enumerate(sites):
				if other["species"][0]["element"] in ANIONS:
					add_bond(i, j, metal)

	if anion_count == 0:
		for i, site in enumerate(sites):
			element_i = site["species"][0]["element"]
			for j in range(i + 1, len(sites)):
				if element_i != sites[j]["species"][0]["element"]:
					add_bond(i, j, element_i)

	cell = {point for point in cell if inside(point) and point not in atom_voxels and point not in bonds}
	return atoms, box, lo, hi, sorted(cell), sorted((x, y, z, metal) for (x, y, z), metal in bonds.items())


def lua_string(value):
	return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def formula(record):
	counts = {}
	for site in record["sites"]:
		element = site["species"][0]["element"]
		counts[element] = counts.get(element, 0) + 1
	divisor = 0
	for count in counts.values():
		divisor = math.gcd(divisor, count)
	if "C" in counts and "H" in counts:
		order = ["C", "H"] + sorted(el for el in counts if el not in ("C", "H"))
	else:
		order = sorted(counts, key=lambda el: (PAULING.get(el, 99.0), el))
	parts = []
	for element in order:
		reduced = counts[element] // divisor
		parts.append(element + ("" if reduced == 1 else str(reduced)))
	return "".join(parts)


def main():
	radii = load_covalent_radii()
	records = []
	for sample in discover_samples():
		path = os.path.join(ROOT, "data", "mpcontribs", sample + ".json")
		with open(path, encoding="utf-8") as source:
			record = json.load(source)
		check_bulk(record)
		atoms, box, lo, hi, cell, bonds = convert(record, radii)
		records.append((record, atoms, box, lo, hi, cell, bonds))

	out = [
		"-- Baked records fetched from the Materials Project MPContribs API /structures/.",
		"-- The licence of each contribution's project must be confirmed and credited before release; no licence is claimed here.",
		"return {",
	]
	for record, atoms, box, lo, hi, cell, bonds in records:
		lat = record["lattice"]
		out.append("\t{")
		for key in ("id", "name", "md5"):
			out.append("\t\t%s = %s," % (key, lua_string(record[key])))
		out.append("\t\tformula = %s," % lua_string(formula(record)))
		out.append("\t\tlattice = { a = %.12g, b = %.12g, c = %.12g, alpha = %.12g, beta = %.12g, gamma = %.12g }," %
				   tuple(lat[key] for key in ("a", "b", "c", "alpha", "beta", "gamma")))
		out.append("\t\tsites = %d," % len(record["sites"]))
		out.append("\t\tbox = { %d, %d, %d }," % tuple(box))
		out.append("\t\tlo = { %d, %d, %d }," % tuple(lo))
		out.append("\t\thi = { %d, %d, %d }," % tuple(hi))
		out.append("\t\tbond_count = %d," % len(bonds))
		out.append("\t\tatoms = {")
		for x, y, z, element in atoms:
			out.append("\t\t\t{ %d, %d, %d, %s }," % (x, y, z, lua_string(element)))
		out.append("\t\t},")
		out.append("\t\tcell = {")
		for x, y, z in cell:
			out.append("\t\t\t{ %d, %d, %d }," % (x, y, z))
		out.append("\t\t},")
		out.append("\t\tbonds = {")
		for x, y, z, metal in bonds:
			out.append("\t\t\t{ %d, %d, %d, %s }," % (x, y, z, lua_string(metal)))
		out.append("\t\t},")
		out.append("\t},")
	out.append("}")
	output = os.path.join(ROOT, "mods", "crystalminer", "exhibit_data.lua")
	with open(output, "w", encoding="utf-8") as target:
		target.write("\n".join(out) + "\n")


if __name__ == "__main__":
	main()
