// The crystal exhibits' live pipeline, a port of mods/crystalminer/exhibit_live.lua: an MPContribs structure record (lattice matrix and sites in fractional coordinates) becomes atoms on the game's grid of 0.7 angstrom, with bonds and the unit cell as marker voxels, or is rejected (not bulk, disordered, too big, ...). Fingerprints keep two rooms from showing the same kind of structure. tests/test_web.mjs checks this file against the Lua pipeline on the game's sample records. Pure (no three.js).
//
// elements: the game's table, element -> { hex, radius } (exhibit_elements.lua, exported as data.museum.elements).

export const BLOCK_ANGSTROM = 0.7, MAX_SITES = 120, MAX_GAP = 6, MAX_CELL_HEIGHT = 24, MAX_DOTS = 600;
export const ANIONS = new Set(["O", "S", "Se", "Te", "F", "Cl", "Br", "I", "N"]);

// Standard Pauling electronegativity values (Z = 1..96, matching mods/crystalminer/exhibit_live.lua) for ordering cations before anions in inorganic display formulas. Missing noble gases default to 99.
export const ELECTRONEGATIVITY = {
  H: 2.20, Li: 0.98, Be: 1.57, B: 2.04, C: 2.55, N: 3.04, O: 3.44, F: 3.98,
  Na: 0.93, Mg: 1.31, Al: 1.61, Si: 1.90, P: 2.19, S: 2.58, Cl: 3.16,
  K: 0.82, Ca: 1.00, Sc: 1.36, Ti: 1.54, V: 1.63, Cr: 1.66, Mn: 1.55,
  Fe: 1.83, Co: 1.88, Ni: 1.91, Cu: 1.90, Zn: 1.65, Ga: 1.81, Ge: 2.01,
  As: 2.18, Se: 2.55, Br: 2.96, Kr: 3.00,
  Rb: 0.82, Sr: 0.95, Y: 1.22, Zr: 1.33, Nb: 1.60, Mo: 2.16, Tc: 1.90,
  Ru: 2.20, Rh: 2.28, Pd: 2.20, Ag: 1.93, Cd: 1.69, In: 1.78, Sn: 1.96,
  Sb: 2.05, Te: 2.10, I: 2.66, Xe: 2.60,
  Cs: 0.79, Ba: 0.89, La: 1.10, Ce: 1.12, Pr: 1.13, Nd: 1.14, Pm: 1.13,
  Sm: 1.17, Eu: 1.20, Gd: 1.20, Tb: 1.20, Dy: 1.22, Ho: 1.23, Er: 1.24,
  Tm: 1.25, Yb: 1.10, Lu: 1.27, Hf: 1.30, Ta: 1.50, W: 2.36, Re: 1.90,
  Os: 2.20, Ir: 2.20, Pt: 2.28, Au: 2.54, Hg: 2.00, Tl: 1.62, Pb: 2.33,
  Bi: 2.02, Po: 2.00, At: 2.20, Rn: 2.20,
  Fr: 0.70, Ra: 0.90, Ac: 1.10, Th: 1.30, Pa: 1.50, U: 1.38, Np: 1.36,
  Pu: 1.28, Am: 1.30, Cm: 1.30,
};

const MAX_FORMULA_COUNT = 1e9;
const isFiniteNum = (v) => typeof v === "number" && Number.isFinite(v);
const validCount = (n) => isFiniteNum(n) && n >= 1 && n <= MAX_FORMULA_COUNT && Math.floor(n) === n;

const wrapped = (f) => f - Math.floor(f);
const key = (p) => p[0] + ":" + p[1] + ":" + p[2];
const roundedGrid = (point, minimum) => [0, 1, 2].map((a) => Math.floor((point[a] - minimum[a]) / BLOCK_ANGSTROM + 0.5));

function lineVoxels(start, finish) {
  const distance = Math.max(...[0, 1, 2].map((a) => Math.abs(finish[a] - start[a])));
  const steps = Math.max(1, Math.ceil(distance / 0.5));
  const out = new Map();
  for (let step = 0; step <= steps; step++) {
    const f = step / steps;
    const p = [0, 1, 2].map((a) => Math.floor(start[a] + (finish[a] - start[a]) * f + 0.5));
    out.set(key(p), p);
  }
  return out;
}

export function maxFractionalGaps(record) {
  const lengths = [record.lattice.a, record.lattice.b, record.lattice.c];
  return [0, 1, 2].map((axis) => {
    const values = record.sites.map((s) => wrapped(s.abc[axis])).sort((a, b) => a - b);
    let largest = 0;
    for (let i = 0; i < values.length; i++) {
      let gap = values[(i + 1) % values.length] - values[i];
      if (i === values.length - 1) gap += 1;
      largest = Math.max(largest, gap);
    }
    return largest * lengths[axis];
  });
}

export const isBulk = (record) => maxFractionalGaps(record).every((g) => g <= MAX_GAP);

function cartesian(record) {
  const m = record.lattice.matrix;
  const minimum = [Infinity, Infinity, Infinity];
  const points = record.sites.map((s) => {
    const f = s.abc.map(wrapped);
    return [0, 1, 2].map((a) => {
      const v = f[0] * m[0][a] + f[1] * m[1][a] + f[2] * m[2][a];
      minimum[a] = Math.min(minimum[a], v);
      return v;
    });
  });
  return { points, minimum };
}

export function convert(record) {
  const { points, minimum } = cartesian(record);
  const atoms = [], used = new Set(), size = [0, 0, 0];
  for (let i = 0; i < points.length; i++) {
    const g = roundedGrid(points[i], minimum);
    if (used.has(key(g))) return { error: "two atoms share grid cell " + key(g) };
    used.add(key(g));
    atoms.push([g[0], g[1], g[2], record.sites[i].species[0].element]);
    for (let a = 0; a < 3; a++) size[a] = Math.max(size[a], g[a] + 1);
  }
  return { atoms, box: size, points, minimum };
}

const insideBox = (p, lo, hi) => p.every((v, a) => a > 2 || (v >= lo[a] && v <= hi[a]));

function reducePairs(counts) {
  const positive = Object.entries(counts).filter(([, c]) => isFiniteNum(c) && c > 0 && Math.floor(c) === c);
  if (positive.length === 0) return [];
  const gcd = positive.reduce((g, [, c]) => {
    let a = c, b = g ?? c;
    while (b > 0 && isFiniteNum(b)) {
      const r = a % b;
      if (!isFiniteNum(r)) break;
      [a, b] = [b, r];
    }
    return a;
  }, undefined);
  if (!isFiniteNum(gcd) || gcd <= 0) return [];
  return positive.map(([el, c]) => [el, c / gcd]);
}

function reduce(counts) {
  const reduced = reducePairs(counts).sort((a, b) => (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0));
  const formula = reduced.map(([el, c]) => el + String(c)).join("");
  const anonymous = reduced.map(([, c]) => c).sort((a, b) => a - b).map(String).join(",") + "-" + reduced.length;
  return { formula, anonymous };
}

function siteCounts(record) {
  const counts = {};
  for (const s of record.sites) { const el = s.species[0].element; counts[el] = (counts[el] || 0) + 1; }
  return counts;
}

// Human-readable reduced formula (exhibit_live.lua M.display_formula): omits "1" subscripts, uses IUPAC Hill order (C, H, then alphabetical) when both C and H are present, and otherwise orders by Pauling electronegativity ascending with alphabetical tie-breaking.
export function formatDisplayCounts(counts) {
  const reduced = reducePairs(counts);
  const organic = (counts.C || 0) > 0 && (counts.H || 0) > 0;
  reduced.sort((a, b) => {
    const ea = a[0], eb = b[0];
    if (organic) {
      if (ea === "C") return -1;
      if (eb === "C") return 1;
      if (ea === "H") return -1;
      if (eb === "H") return 1;
      return ea < eb ? -1 : ea > eb ? 1 : 0;
    }
    const xa = ELECTRONEGATIVITY[ea] ?? 99;
    const xb = ELECTRONEGATIVITY[eb] ?? 99;
    if (xa !== xb) return xa - xb;
    return ea < eb ? -1 : ea > eb ? 1 : 0;
  });
  return reduced.map(([el, c]) => el + (c === 1 ? "" : String(c))).join("");
}

export function displayFormula(record) {
  if (!record || typeof record !== "object" || !Array.isArray(record.sites)) return "";
  return formatDisplayCounts(siteCounts(record));
}

export function formulaKeys(record) {
  const r = reduce(siteCounts(record));
  return [r.formula, r.anonymous];
}

export function fingerprint(record) {
  if (!Array.isArray(record.sites)) return fingerprintFormula(record.formula || "");
  const [formula, anonymous] = formulaKeys(record);
  return { formula, anonymous };
}

function addCounts(into, from, k) {
  if (!validCount(k)) return false;
  const pending = {};
  for (const [el, c] of Object.entries(from)) {
    const total = (into[el] || 0) + c * k;
    if (!validCount(total)) return false;
    pending[el] = total;
  }
  for (const [el, total] of Object.entries(pending)) into[el] = total;
  return true;
}

function parseStrictFormula(text) {
  function group(index, closing) {
    const counts = {};
    while (index < text.length) {
      const ch = text[index];
      if (closing && ch === closing) {
        if (Object.keys(counts).length === 0) return [null, index];
        return [counts, index + 1];
      }
      if (ch === "(") {
        const [nested, next] = group(index + 1, ")");
        if (!nested) return [null, next];
        index = next;
        const digits = /^\d*/.exec(text.slice(index))[0];
        const mult = digits === "" ? 1 : Number(digits);
        if (!validCount(mult) || !addCounts(counts, nested, mult)) return [null, index];
        index += digits.length;
      } else if (/[A-Z]/.test(ch)) {
        const el = /^[A-Z][a-z]?/.exec(text.slice(index))[0];
        const digits = /^\d*/.exec(text.slice(index + el.length))[0];
        const mult = digits === "" ? 1 : Number(digits);
        if (!validCount(mult)) return [null, index];
        const total = (counts[el] || 0) + mult;
        if (!validCount(total)) return [null, index];
        counts[el] = total;
        index += el.length + digits.length;
      } else {
        return [null, index];
      }
    }
    if (closing || Object.keys(counts).length === 0) return [null, index];
    return [counts, index];
  }
  const [counts, index] = group(0, null);
  if (!counts || index < text.length) return null;
  return counts;
}

// Formula-like names from the API's list ("BaTi(SiO3)3", "BaTiO3-0"); a trailing -digits is a structure suffix. Malformed names (including unclosed parentheses, empty groups, or zero/overflowing multipliers) return null so the full record decides.
export function nameFingerprint(name) {
  if (typeof name !== "string") return null;
  const text = name.replace(/-\d+$/, "");
  const counts = parseStrictFormula(text);
  if (!counts) return null;
  return reduce(counts);
}

// Strict parser first, then lenient token-advancing fallback handling balanced parenthesized multipliers and non-formula prefixes (e.g. "alpha-SrTiO3", "Ca(TiS2)4").
export function fingerprintFormula(text) {
  if (typeof text !== "string") text = "";
  const strict = nameFingerprint(text);
  if (strict) return strict;
  function parseBalanced(start) {
    const sub = {};
    let i = start, hadToken = false;
    while (i < text.length) {
      const ch = text[i];
      if (ch === ")") {
        if (!hadToken) return [null, i];
        return [sub, i + 1];
      }
      if (ch === "(") {
        const [nested, nxt] = parseBalanced(i + 1);
        if (!nested) return [null, nxt];
        const digits = /^\d*/.exec(text.slice(nxt))[0];
        const mult = digits === "" ? 1 : Number(digits);
        hadToken = true;
        if (validCount(mult)) addCounts(sub, nested, mult);
        i = nxt + digits.length;
      } else if (/[A-Z]/.test(ch)) {
        const m = /^([A-Z][a-z]?)(\d*)/.exec(text.slice(i));
        const mult = m[2] === "" ? 1 : Number(m[2]);
        hadToken = true;
        if (validCount(mult)) {
          const total = (sub[m[1]] || 0) + mult;
          if (validCount(total)) sub[m[1]] = total;
        }
        i += m[0].length;
      } else {
        return [null, i];
      }
    }
    return [null, i];
  }
  const counts = {};
  let index = 0;
  while (index < text.length) {
    const ch = text[index];
    if (ch === "(") {
      const [nested, nxt] = parseBalanced(index + 1);
      if (nested) {
        const digits = /^\d*/.exec(text.slice(nxt))[0];
        const mult = digits === "" ? 1 : Number(digits);
        if (validCount(mult)) addCounts(counts, nested, mult);
        index = nxt + digits.length;
      } else {
        index += 1;
      }
    } else if (/[A-Z]/.test(ch)) {
      const m = /^([A-Z][a-z]?)(\d*)/.exec(text.slice(index));
      const mult = m[2] === "" ? 1 : Number(m[2]);
      if (validCount(mult)) {
        const total = (counts[m[1]] || 0) + mult;
        if (validCount(total)) counts[m[1]] = total;
      }
      index += m[0].length;
    } else {
      index += 1;
    }
  }
  return reduce(counts);
}

export const similarFingerprint = (fp, fps) => (fps || []).some((e) => e.formula === fp.formula || e.anonymous === fp.anonymous);

export function filterNameCandidates(list, fps, tried) {
  const candidates = [];
  let similar = 0;
  for (const item of list || []) {
    if (item && typeof item === "object" && item.id && !(tried && tried.has(item.id))) {
      const fp = nameFingerprint(item.name);
      if (fp && similarFingerprint(fp, fps)) similar++;
      else candidates.push(item);
    }
  }
  return [candidates, similar];
}

export const similar = (record, fps) => similarFingerprint(fingerprint(record), fps);

function makeGeometry(record, converted, elements) {
  const m = record.lattice.matrix, minimum = converted.minimum;
  const corners = [];
  for (let f1 = 0; f1 <= 1; f1++) for (let f2 = 0; f2 <= 1; f2++) for (let f3 = 0; f3 <= 1; f3++) {
    corners.push(roundedGrid([0, 1, 2].map((a) => f1 * m[0][a] + f2 * m[1][a] + f3 * m[2][a]), minimum));
  }
  const atomVoxels = new Set(converted.atoms.map(key));
  const extent = [...converted.atoms, ...corners];
  const lo = [Infinity, Infinity, Infinity], hi = [-Infinity, -Infinity, -Infinity];
  for (const p of extent) for (let a = 0; a < 3; a++) { lo[a] = Math.min(lo[a], p[a]); hi[a] = Math.max(hi[a], p[a]); }
  const fp0 = hi[0] - lo[0] + 1, fp1 = hi[1] - lo[1] + 1, fp2 = hi[2] - lo[2] + 1;
  if (!(fp0 + 2 <= 19 && fp1 + 2 <= 19)) return { error: "horizontal footprint is too large" };
  if (!(fp2 <= MAX_CELL_HEIGHT)) return { error: "cell is too tall" };
  const cellSet = new Map();
  const edges = [[1, 2], [1, 3], [1, 5], [2, 4], [2, 6], [3, 4], [3, 7], [4, 8], [5, 6], [5, 7], [6, 8], [7, 8]];
  for (const [i, j] of edges) for (const [k, p] of lineVoxels(corners[i - 1], corners[j - 1])) cellSet.set(k, p);
  const bonds = new Map();
  const el = (i) => record.sites[i].species[0].element;
  const anionCount = record.sites.filter((s, i) => ANIONS.has(el(i))).length;
  const addBond = (mi, ni, metal) => {
    const mp = converted.points[mi], np = converted.points[ni];
    const r1 = elements[el(mi)] ? elements[el(mi)].radius : 1.5;
    const r2 = elements[el(ni)] ? elements[el(ni)].radius : 1.5;
    for (let s1 = -1; s1 <= 1; s1++) for (let s2 = -1; s2 <= 1; s2++) for (let s3 = -1; s3 <= 1; s3++) {
      const image = [0, 1, 2].map((a) => np[a] + s1 * m[0][a] + s2 * m[1][a] + s3 * m[2][a]);
      const d = Math.sqrt([0, 1, 2].reduce((s, a) => s + (image[a] - mp[a]) ** 2, 0));
      if (d < 1.25 * (r1 + r2)) {
        for (const [k, p] of lineVoxels(roundedGrid(mp, minimum), roundedGrid(image, minimum))) {
          // The voxel keeps the alphabetically first metal, whichever bond reached it first.
          if (insideBox(p, lo, hi) && !atomVoxels.has(key(p)) && (!bonds.has(k) || metal < bonds.get(k)[3])) bonds.set(k, [p[0], p[1], p[2], metal]);
        }
      }
    }
  };
  for (let i = 0; i < record.sites.length; i++) {
    if (ANIONS.has(el(i))) continue;
    for (let j = 0; j < record.sites.length; j++) if (ANIONS.has(el(j))) addBond(i, j, el(i));
  }
  if (anionCount === 0) {
    for (let i = 0; i < record.sites.length; i++) {
      for (let j = 0; j < record.sites.length; j++) {
        if (i !== j && el(i) !== el(j)) {
          const elI = el(i), elJ = el(j);
          addBond(i, j, elI < elJ ? elI : elJ);
        }
      }
    }
  }
  const byXYZ = (a, b) => a[0] - b[0] || a[1] - b[1] || a[2] - b[2];
  const cell = [...cellSet].filter(([k, p]) => insideBox(p, lo, hi) && !atomVoxels.has(k) && !bonds.has(k)).map(([, p]) => p).sort(byXYZ);
  const sortedBonds = [...bonds.values()].sort((a, b) => byXYZ(a, b) || (a[3] < b[3] ? -1 : a[3] > b[3] ? 1 : 0));
  return { atoms: converted.atoms, box: converted.box, lo, hi, cell, bonds: sortedBonds };
}

export const footprint = (r) => [0, 1, 2].map((a) => r.hi[a] - r.lo[a] + 1);

function validLattice(lat) {
  if (!lat || typeof lat !== "object" || !Array.isArray(lat.matrix)) return "missing lattice matrix";
  if (!(isFiniteNum(lat.a) && lat.a > 0 && isFiniteNum(lat.b) && lat.b > 0 && isFiniteNum(lat.c) && lat.c > 0)) return "invalid lattice lengths";
  if (!(isFiniteNum(lat.alpha) && lat.alpha > 0 && lat.alpha < 180
    && isFiniteNum(lat.beta) && lat.beta > 0 && lat.beta < 180
    && isFiniteNum(lat.gamma) && lat.gamma > 0 && lat.gamma < 180)) return "invalid lattice angles";
  const m = lat.matrix;
  if (m.length !== 3) return "invalid lattice matrix";
  for (let i = 0; i < 3; i++) {
    if (!Array.isArray(m[i]) || m[i].length !== 3) return "invalid lattice matrix";
    for (let j = 0; j < 3; j++) if (!isFiniteNum(m[i][j])) return "invalid lattice matrix";
  }
  const det = m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1])
    - m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0])
    + m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0]);
  if (!isFiniteNum(det) || Math.abs(det) <= 1e-9) return "degenerate lattice matrix";
  return null;
}

// A record ready for an exhibit room, or { error } as the game words it.
export function prepare(record, elements) {
  if (!record || typeof record !== "object") return { error: "missing lattice matrix" };
  const latErr = validLattice(record.lattice);
  if (latErr) return { error: latErr };
  if (typeof record.id !== "string" || record.id.length === 0) return { error: "missing record id" };
  if (record.name !== undefined && record.name !== null && typeof record.name !== "string") return { error: "invalid record name" };
  if (record.formula !== undefined && record.formula !== null && typeof record.formula !== "string") return { error: "invalid formula" };
  if (!Array.isArray(record.sites) || record.sites.length === 0 || record.sites.length > MAX_SITES) return { error: "unsupported atom count" };
  for (const s of record.sites) {
    if (!s || typeof s !== "object" || !Array.isArray(s.abc) || s.abc.length !== 3 || !s.abc.every(isFiniteNum)
      || !Array.isArray(s.species) || s.species.length !== 1 || !s.species[0] || s.species[0].occu !== 1) {
      return { error: "disordered or incomplete site" };
    }
    if (typeof s.species[0].element !== "string" || !elements[s.species[0].element]) return { error: "unknown element" };
  }
  if (!isBulk(record)) return { error: "structure is not bulk" };
  const converted = convert(record);
  if (converted.error) return converted;
  const out = makeGeometry(record, converted, elements);
  if (out.error) return out;
  const fp = footprint(out);
  if (fp[0] + 2 > 19 || fp[1] + 2 > 19) return { error: "horizontal footprint is too large" };
  if (fp[2] > MAX_CELL_HEIGHT) return { error: "cell is too tall" };
  if (out.bonds.length < 1) return { error: "structure has no bonds" };
  if (out.bonds.length + out.cell.length > MAX_DOTS) return { error: "too many marker dots" };
  return Object.assign(out, {
    id: record.id, name: record.name, md5: record.md5,
    formula: (record.formula && record.formula.length > 0) ? record.formula : displayFormula(record),
    lattice: record.lattice, sites: record.sites.length,
  });
}

// As exhibit_dynamic.lua: a short name, else the formula.
export function displayName(r) {
  if (typeof r.name === "string" && r.name.length <= 24 && !/\s/.test(r.name)) return r.name;
  return r.formula || "Live structure";
}

export function plaqueText(r) {
  const l = r.lattice, f = (v) => Number(v).toFixed(2);
  return "# " + displayName(r) + "\n## " + (r.formula || "") + "\ncell a " + f(l.a) + " b " + f(l.b) + " c " + f(l.c) + " A\nangles " + f(l.alpha) + " " + f(l.beta) + " " + f(l.gamma)
    + " deg\n" + r.sites + " atoms\nMaterials Project record " + String(r.id).slice(0, 8) + "\nSource: MPContribs (CC BY 4.0)\nAtoms: Jmol colours. White lines: bonds. Orange: unit cell.";
}

// The same shape as the exported baked structures (tools/export_web.lua): atoms and dots from the model's origin in the game's axes (y up), and the grid the holograms are made from.
export function forRoom(r) {
  return {
    id: r.id, name: displayName(r), formula: r.formula, md5: r.md5, footprint: footprint(r), live: true, fingerprint: fingerprint(r),
    record_name: r.name, lattice: { a: r.lattice.a, b: r.lattice.b, c: r.lattice.c }, sites: r.sites,
    grid: { lo: r.lo, hi: r.hi, atoms: r.atoms, bonds: r.bonds, cell: r.cell },
    atoms: r.atoms.map(([x, y, z, el]) => [x - r.lo[0], z - r.lo[2], y - r.lo[1], el]),
    dots: [...r.bonds.map((v) => [v, "#FFFFFF", "bonds", 1.7]), ...r.cell.map((v) => [v, "#FF8C00", "cells", 1.2])]
      .map(([v, c, k, s]) => [v[0] - r.lo[0], v[2] - r.lo[2], v[1] - r.lo[1], c, k, s]),
    plaque: { text: plaqueText(r) },
  };
}
