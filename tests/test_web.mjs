// Checks the experimental web companion (experimental/web/) both standalone in Node and against the game's Lua engine when luajit or lua5.1 is installed (pass --require-lua in CI to require Lua, or --no-lua to simulate a Node-only host). Run from the repository root:
//   node tests/test_web.mjs
import { execFileSync, spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, utimesSync, writeFileSync } from "node:fs";
import * as Module from "node:module";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { images, inside, detect, wantsPrediction, whatSymmetryNote, placementCell } from "../experimental/web/js/symmetry.js";

const WEB = "experimental/web";
const REQUIRE_LUA = process.argv.includes("--require-lua");
const NO_LUA = process.argv.includes("--no-lua") || process.env.CRYSTALMINER_NO_LUA === "1";

let passed = 0, failed = 0, skipped = 0;
function run(name, fn) {
  try { fn(); passed++; console.log("  ok    " + name); }
  catch (e) { failed++; console.log("  FAIL  " + name + "\n        " + e.message); }
}
async function runAsync(name, fn) {
  try { await fn(); passed++; console.log("  ok    " + name); }
  catch (e) { failed++; console.log("  FAIL  " + name + "\n        " + e.message); }
}
function skip(name, why) {
  skipped++;
  console.log("  skip  " + name + " (" + why + ")");
}
function eq(a, b, msg) { if (a !== b) throw new Error((msg || "") + ": expected " + b + ", got " + a); }

function findBin(candidates) {
  for (const bin of candidates) {
    const res = spawnSync(bin, ["-v"], { encoding: "utf8" });
    if (!res.error) return bin;
  }
  return null;
}

const LUA_BIN = NO_LUA ? null : findBin(["luajit", "lua5.1"]);
if (REQUIRE_LUA && !LUA_BIN) {
  console.error("Error: luajit or lua5.1 is required (--require-lua)");
  process.exit(1);
}
function lua(args) {
  if (!LUA_BIN) throw new Error("luajit or lua5.1 is not available");
  return execFileSync(LUA_BIN, args, { encoding: "utf8", maxBuffer: 64 << 20, stdio: ["ignore", "pipe", "pipe"] });
}

const PHP_BIN = findBin(["php"]);

console.log("experimental/web");
const data = JSON.parse(readFileSync(WEB + "/data/crystalminer.json", "utf8"));
const ref = LUA_BIN ? JSON.parse(lua(["tests/web_vectors.lua"])) : null;
const byId = new Map(data.regions.map((r) => [r.id, r]));

if (ref) {
  run("every world copies blocks exactly as the Lua engine does", () => {
    for (const c of ref.images) {
      const r = byId.get(c.id).region;
      const got = images(r, ...c.at).map((p) => p.join(",")).sort();
      eq(got.join(" "), c.images.join(" "), c.id + " at " + c.at);
    }
  });

  run("/whatsymmetry finds the same point group as the Lua engine", () => {
    for (const c of ref.detect) {
      const blocks = new Map(c.blocks.map((e) => { const [k, v] = e.split("="); return [k, v]; }));
      const d = detect(blocks, data.detect);
      eq(d.entry ? d.entry.symbol : "?", c.symbol, c.blocks.join(" "));
      eq(d.ops.length, c.order, c.blocks.join(" "));
    }
  });

  run("the exported data is up to date without dirtying tracked files", () => {
    const tmp = mkdtempSync(join(tmpdir(), "crystalminer-web-"));
    try {
      for (const sub of ["data", "api", "textures"]) mkdirSync(join(tmp, sub), { recursive: true });
      lua(["tools/export_web.lua", tmp]);
      const expectedJson = readFileSync(WEB + "/data/crystalminer.json", "utf8");
      const expectedPrompt = readFileSync(WEB + "/api/prompt.txt", "utf8");
      eq(readFileSync(join(tmp, "data/crystalminer.json"), "utf8") === expectedJson, true, WEB + "/data/crystalminer.json is out of date (run luajit tools/export_web.lua)");
      eq(readFileSync(join(tmp, "api/prompt.txt"), "utf8") === expectedPrompt, true, WEB + "/api/prompt.txt is out of date (run luajit tools/export_web.lua)");
      const trackedTex = readdirSync(WEB + "/textures").filter((f) => f.endsWith(".png")).sort();
      const freshTex = readdirSync(join(tmp, "textures")).filter((f) => f.endsWith(".png")).sort();
      eq(freshTex.join(" "), trackedTex.join(" "), "exported texture list matches " + WEB + "/textures");
    } finally {
      rmSync(tmp, { recursive: true, force: true });
    }
  });

  run("the Mystery Lab does not say its symmetry, apart from its quiz", () => {
    const lab = byId.get("mystery_lab");
    eq(lab.symbol, "?");
    const hidden = lua(["-e", 'package.path="mods/crystalminer/?.lua;"..package.path; for _, a in ipairs(require("content").regions) do if a.hidden then io.write(a.hidden) end end']).trim();
    eq(hidden.length > 0, true, "the Mystery Lab has a hidden symbol in content.lua");
    const { quiz, ...rest } = lab;
    eq(JSON.stringify(rest).includes('"' + hidden + '"'), false, "the Mystery Lab names " + hidden);
  });
} else {
  skip("Lua reference vector & export freshness checks", "install luajit or lua5.1, or pass --require-lua in CI");
  run("the Mystery Lab hides its symbol in the committed JSON bundle", () => {
    const lab = byId.get("mystery_lab");
    eq(lab.symbol, "?");
    eq(lab.hidden, true);
    eq(lab.dots.length, 0);
  });
}

run("every Free Lab group copies a block into as many places as its order (or fewer, on an element)", () => {
  const lab = byId.get("free_lab");
  for (const g of lab.free_groups) {
    const n = images(g.region, 3, g.region.ground + 2, 7).length;
    if (n < 1 || n > g.region.ops.length) throw new Error(g.symbol + ": " + n);
  }
});

// The browser's lessons follow the game's rules (lessons.lua). There is no localStorage in Node, so progress lasts the test only.
const { Lessons } = await import("../experimental/web/js/lessons.js");

run("answering every tier-0 question opens tier 1, and tiers stop at the top", () => {
  const L = new Lessons(data);
  eq(L.progress.tier, 0);
  const gate = L.area("symmetry_gate");
  eq(L.unlocked(L.area("mirror_plaza")), false, "Mirror Plaza is locked at tier 0");
  const qs = L.open(gate);
  eq(qs.length > 0, true, "the Gate has questions at tier 0");
  let up = false;
  for (const q of L.questionsForTier(0)) up = L.recordCorrect(q.id) || up;
  eq(up, true, "the last answer raised the tier");
  eq(L.progress.tier, 1);
  eq(L.unlocked(L.area("mirror_plaza")), true, "Mirror Plaza opens at tier 1");
  for (let t = 1; t <= L.maxTier; t++) for (const q of L.questionsForTier(L.progress.tier)) L.recordCorrect(q.id);
  eq(L.progress.tier, L.maxTier);
  eq(L.nextArea(), null, "nothing is left at the top tier");
});

run("review questions never come from above the player's tier, and cycle", () => {
  const L = new Lessons(data);
  L.progress.tier = 1;
  const plaza = L.area("mirror_plaza");
  const qs = L.reviewQuestions(plaza);
  eq(qs.length > 0, true);
  for (const q of qs) eq(Number(q.id.split(".")[1]) <= 1, true, q.id);
  const first = L.nextReview(plaza).id;
  for (let i = 1; i < qs.length; i++) L.nextReview(plaza);
  eq(L.nextReview(plaza).id, first, "the review wraps round");
  eq(L.nextReview(L.area("screw_hall")), null, "a tier-4 world has nothing to review at tier 1");
});

run("every quiz answer points at one of its options", () => {
  for (const a of [data.gate, ...data.regions])
    for (const [t, qs] of Object.entries(a.quiz || {}))
      for (const q of qs) eq(Number.isInteger(q.answer) && q.answer >= 0 && q.answer < q.options.length, true, a.id + " tier " + t + ": " + q.q);
});

// Movement, raycast, and placement across all 23 worlds (including all 13 floating worlds).
const { Player, raycastBlocks, faceDisplayPose } = await import("../experimental/web/js/player.js");
const { inBox, applyLever, verdict } = await import("../experimental/web/js/pad.js");
const { webSteps, webText } = await import("../experimental/web/js/ui.js");

function world(walls = []) {
  const set = new Set(walls.map((p) => p.join(",")));
  return { solid: (x, y, z) => y <= 0 || set.has([x, y, z].join(",")) };
}
function simulate(p, keys, seconds, w) { for (let t = 0; t < seconds; t += 1 / 60) p.update(1 / 60, keys, w); }

run("walking: W goes the way the player faces, on the ground, at walking speed", () => {
  const p = new Player();
  p.place([0, 1, 6], Math.PI);
  simulate(p, { KeyW: true }, 1, world());
  eq(Math.abs(p.pos[1] - 0.5) < 1e-9, true, "stays on the ground (y " + p.pos[1] + ")");
  eq(p.pos[2] < 6 - 4 && p.pos[2] > 6 - 5, true, "moved about 4.4 south (z " + p.pos[2].toFixed(2) + ")");
  eq(Math.abs(p.pos[0]) < 1e-6, true, "did not drift sideways");
  const q = new Player();
  q.place([0, 1, 0], 0);
  simulate(q, { KeyD: true }, 1, world());
  eq(q.pos[0] > 4, true, "D goes east when facing north (x " + q.pos[0].toFixed(2) + ")");
});

run("the mouse turns the player, and looking up is limited", () => {
  const p = new Player();
  p.turn(-628, 0);
  eq(Math.abs(p.yaw - 1.57) < 1e-9, true, "yaw " + p.yaw);
  p.turn(0, -100000);
  eq(p.pitch <= 1.55 && p.pitch > 1.5, true, "pitch " + p.pitch);
});

run("walls stop the player, jumping and flying lift it", () => {
  const wall = [];
  for (let x = -3; x <= 3; x++) for (let y = 1; y <= 3; y++) wall.push([x, y, 3]);
  const p = new Player();
  p.place([0, 1, 0], 0);
  simulate(p, { KeyW: true }, 2, world(wall));
  eq(p.pos[2] < 2.5 && p.pos[2] > 2, true, "stopped at the wall (z " + p.pos[2].toFixed(2) + ")");
  const j = new Player();
  j.place([0, 1, 0], 0);
  let top = 0;
  for (let t = 0; t < 1; t += 1 / 60) { j.update(1 / 60, { Space: true }, world()); top = Math.max(top, j.pos[1]); }
  eq(top > 1.5, true, "jumped (top " + top.toFixed(2) + ")");
  const f = new Player();
  f.place([0, 1, 0], 0);
  f.flying = true;
  simulate(f, { Space: true }, 1, world());
  eq(f.pos[1] > 7, true, "flew up (y " + f.pos[1].toFixed(2) + ")");
});

// Build initial voxels of a world exactly as experimental/web/js/worlds.js buildWorld does (TEST = false, empty build).
function initWorldBlocks(area) {
  const blocks = new Map();
  const r = area.region;
  const [sx, sy, sz] = r.size;
  const gy = r.ground;
  const tier = Math.min(area.tier, 4);
  for (let x = -1; x <= sx; x++) {
    for (let z = -1; z <= sz; z++) {
      const edge = x === -1 || x === sx || z === -1 || z === sz;
      let kind = "floor";
      if (edge) kind = "border_" + tier;
      else if (r.cell && (Math.floor(x / r.cell[0]) + Math.floor(z / r.cell[2])) % 2 === 1) kind = "floor_alt";
      blocks.set(x + ",0," + z, kind);
    }
  }
  if (gy > 1) {
    for (let x = -1; x <= sx; x++) {
      for (let y = gy - 1; y <= gy + sy; y++) {
        for (let z = -1; z <= sz; z++) {
          const edges = (x === -1 || x === sx) + (y === gy - 1 || y === gy + sy) + (z === -1 || z === sz);
          if (edges >= 2) blocks.set(x + "," + y + "," + z, "frame");
        }
      }
    }
  }
  const cx = Math.floor(sx / 2);
  blocks.set(cx + ",1,-9", "teleporter");
  return { blocks, cx };
}

run("[P4-1] all 23 symmetry worlds (including all 13 floating ground >= 2 worlds) allow placing, copying, and removing blocks", () => {
  eq(data.regions.length, 23, "total worlds");
  let floatingCount = 0, groundCount = 0;
  for (const area of data.regions) {
    const r = area.region;
    const { blocks, cx } = initWorldBlocks(area);
    const built = new Map();
    const p = new Player();
    p.place([cx, 1, -6], 0);
    const vox = { solid: (x, y, z) => (y <= 0 && !blocks.has(x + "," + y + "," + z)) || blocks.has(x + "," + y + "," + z) };
    // Walk north from spawn [cx, 1, -6] to z ~ -1.6, facing into the region.
    simulate(p, { KeyW: true }, 1, vox);
    if (r.ground >= 2) {
      floatingCount++;
      p.flying = true;
      while (p.eye()[1] < r.ground + 0.4) p.update(1 / 60, { Space: true }, vox);
      p.pitch = 0;
    } else {
      groundCount++;
      p.pitch = -0.6;
    }
    const eye = p.eye(), dir = p.look();
    const hit = raycastBlocks(blocks, eye, dir, 7, true);
    if (r.ground >= 2) eq(hit, null, area.id + ": horizontal ray through empty floating wireframe misses solid voxels");
    const cell = placementCell({ hit, eye, dir, region: r, padBuild: null, blocks });
    eq(!!(cell && cell.ok), true, area.id + ": placementCell succeeds");
    if (r.ground >= 2) eq(cell.inAir, true, area.id + ": floating world uses place_in_air");
    eq(inside(r, ...cell.pos), true, area.id + ": target " + cell.pos + " is inside region");
    const imgs = images(r, ...cell.pos);
    let placed = 0;
    for (const [ix, iy, iz] of imgs) {
      if (p.occupies(ix, iy, iz)) continue;
      const k = ix + "," + iy + "," + iz;
      blocks.set(k, "red");
      built.set(k, "red");
      placed++;
    }
    eq(placed > 0, true, area.id + ": placed at least 1 block");
    // Occupied cell cannot be overwritten by place_in_air.
    const dup = placementCell({ hit: null, eye, dir, region: r, padBuild: null, blocks });
    eq(dup, null, area.id + ": occupied cell rejected by place_in_air");
    // Looking slightly downward through a floating region toward distant y = 0 floor (distance > 3) also places in air when unoccupied.
    if (r.ground >= 2) {
      for (const k of built.keys()) blocks.delete(k);
      built.clear();
      const high = new Player();
      high.place([cx, r.ground + 2, -1], 0);
      high.flying = true;
      high.pitch = -0.45;
      const hHit = raycastBlocks(blocks, high.eye(), high.look(), 7, true);
      const hCell = placementCell({ hit: hHit, eye: high.eye(), dir: high.look(), region: r, padBuild: null, blocks });
      eq(!!(hCell && hCell.ok && inside(r, ...hCell.pos)), true, area.id + ": downward-angled ray through floating box places inside region");
      for (const [ix, iy, iz] of images(r, ...hCell.pos)) {
        const k = ix + "," + iy + "," + iz;
        blocks.set(k, "cyan");
        built.set(k, "cyan");
      }
      // Raycast the placed block and remove it + all symmetric images.
      const aim = [hCell.pos[0] - high.eye()[0], hCell.pos[1] - high.eye()[1], hCell.pos[2] - high.eye()[2]];
      const len = Math.hypot(...aim);
      const digHit = raycastBlocks(blocks, high.eye(), aim.map((v) => v / len), 7, true);
      eq(!!(digHit && built.has(digHit.x + "," + digHit.y + "," + digHit.z)), true, area.id + ": raycast hits placed floating block");
      for (const [ix, iy, iz] of images(r, digHit.x, digHit.y, digHit.z)) {
        const k = ix + "," + iy + "," + iz;
        blocks.delete(k);
        built.delete(k);
      }
      eq(built.size, 0, area.id + ": all symmetric copies removed");
    } else {
      const aim = [cell.pos[0] - eye[0], cell.pos[1] - eye[1], cell.pos[2] - eye[2]];
      const len = Math.hypot(...aim);
      const digHit = raycastBlocks(blocks, eye, aim.map((v) => v / len), 7, true);
      eq(!!(digHit && built.has(digHit.x + "," + digHit.y + "," + digHit.z)), true, area.id + ": raycast hits placed block");
      for (const [ix, iy, iz] of images(r, digHit.x, digHit.y, digHit.z)) {
        const k = ix + "," + iy + "," + iz;
        blocks.delete(k);
        built.delete(k);
      }
      eq(built.size, 0, area.id + ": all symmetric copies removed");
    }
  }
  eq(floatingCount, 13, "13 floating worlds verified");
  eq(groundCount, 10, "10 ground worlds verified");
});

// The museum as the game builds it (experimental/web/data/museum.json, from tools/export_museum.sh).
const museum = JSON.parse(readFileSync(WEB + "/data/museum.json", "utf8"));
const blockAt = new Map();
for (let i = 0; i < museum.nodes.length; i += 5) blockAt.set(museum.nodes.slice(i, i + 3).join(","), museum.palette[museum.nodes[i + 3]]);

run("the museum: a clean build, players start on the foyer floor, every room is there", () => {
  eq(museum.checks.missing + museum.checks.emerge_late + museum.checks.emerge_gave_up, 0, "map blocks missing or written late");
  const [x, y, z] = museum.spawn.pos;
  eq(blockAt.has([x, y - 1, z].join(",")), true, "a floor under the spawn");
  const at = blockAt.get([x, y, z].join(","));
  eq(!at || at === "crystalminer:carpet", true, "room to stand at the spawn (" + at + ")");
  eq(blockAt.has([x, y + 1, z].join(",")), false, "head room at the spawn");
  eq(museum.rooms.map((r) => r.id).join(" "), "foyer workshop information gallery1 gallery2 gallery3 portal_hall");
  eq(museum.world_version.length > 0, true);
});

run("the museum's portals: one per world, one per exhibit room, each room's way back", () => {
  const targets = museum.meta.filter((m) => m.target).map((m) => m.target);
  for (const r of data.regions) eq(targets.includes(r.id), true, "a portal to " + r.id);
  for (const r of museum.exhibit_rooms) eq(targets.includes(r.id), true, "a portal to " + r.id);
  eq(targets.filter((t) => t === "portal_hall").length, museum.exhibit_rooms.length, "a way back from every exhibit room");
  for (const m of museum.meta.filter((m) => m.target)) eq(blockAt.get(m.pos.join(",")), "crystalminer:teleporter", "a teleporter at " + m.pos);
});

run("every clue crystal asks about an exhibit, every door has two halves, the levers are where the pad says", () => {
  const clues = museum.meta.filter((m) => m.exhibit);
  eq(clues.length, Object.keys(data.museum.clues).length, "one clue crystal per exhibit");
  for (const c of clues) eq(!!data.museum.clues[c.exhibit], true, "a question for " + c.exhibit);
  for (const [k, n] of blockAt) {
    if (!n.startsWith("crystalminer:door_bottom")) continue;
    const [x, y, z] = k.split(",").map(Number);
    eq((blockAt.get([x, y + 1, z].join(",")) || "").startsWith("crystalminer:door_top"), true, "the top half of the door at " + k);
  }
  for (const l of museum.pad.levers) eq(blockAt.get([l.x, 1, l.z].join(",")), "crystalminer:lever_" + l.letter, "lever " + l.letter);
});

run("all 14 museum books export cleanly with lectern book_id parity and zero Mystery Lab leaks", () => {
  const books = data.museum.books || [];
  eq(books.length, 14, "14 exported books");
  const byBookId = new Map(books.map((b) => [b.id, b]));
  for (const b of books) {
    eq(typeof b.title === "string" && b.title.length > 0, true, b.id + " title");
    eq(Array.isArray(b.pages) && b.pages.length >= 2, true, b.id + " pages");
    eq(JSON.stringify(b).toLowerCase().includes("4/m"), false, b.id + " must never leak 4/m");
  }
  const bookNodes = museum.meta.filter((m) => m.book_id);
  const lecterns = bookNodes.filter((m) => blockAt.get(m.pos.join(",")) === "crystalminer:lectern");
  const shelves = bookNodes.filter((m) => blockAt.get(m.pos.join(",")) === "crystalminer:bookshelf");
  eq(lecterns.length, 25, "25 museum + campus + surface town lecterns");
  eq(shelves.length > 0, true, "interactive bookshelves carry book_id metadata");
  eq(lecterns.length + shelves.length, bookNodes.length, "every book_id sits on a lectern or bookshelf");
  for (const n of bookNodes) {
    eq(byBookId.has(n.book_id), true, "book_id exists: " + n.book_id);
  }
});

run("web Support/Persona UX has zero innerHTML, zero 4/m leaks, valid 7 campus + 7 town waypoints, and 31 surface NPCs", () => {
  for (const jsFile of ["ui.js", "main.js", "museum.js", "worlds.js", "chat.js", "lessons.js", "pad.js"]) {
    const src = readFileSync(WEB + "/js/" + jsFile, "utf8");
    eq(src.includes("innerHTML"), false, jsFile + " must never use innerHTML");
    eq(src.toLowerCase().includes("4/m"), false, jsFile + " must never leak 4/m");
  }
  for (const assetFile of ["index.html", "css/style.css"]) {
    const src = readFileSync(WEB + "/" + assetFile, "utf8");
    eq(src.includes("innerHTML"), false, assetFile + " must never use innerHTML");
    eq(src.toLowerCase().includes("4/m"), false, assetFile + " must never leak 4/m");
  }
  const wpIds = ["park", "cafe", "library", "observatory", "amphitheatre", "promenade", "help_desk"];
  const wps = museum.campus_waypoints || {};
  for (const id of wpIds) {
    const wp = wps[id];
    eq(!!(wp && wp.pos && typeof wp.yaw === "number"), true, "campus waypoint " + id);
    const { x, y, z } = wp.pos;
    eq(blockAt.has([x, y, z].join(",")), false, "waypoint " + id + " feet air");
    eq(blockAt.has([x, y + 1, z].join(",")), false, "waypoint " + id + " head air");
  }
  const townWpIds = ["market", "clocktower", "synchrotron", "glasshouse", "mine", "belltower", "artisans"];
  const townWps = museum.town_waypoints || {};
  for (const id of townWpIds) {
    const wp = townWps[id];
    eq(!!(wp && wp.pos && typeof wp.yaw === "number"), true, "town waypoint " + id);
    const { x, y, z } = wp.pos;
    eq(blockAt.has([x, y, z].join(",")), false, "town waypoint " + id + " feet air");
    eq(blockAt.has([x, y + 1, z].join(",")), false, "town waypoint " + id + " head air");
  }
  eq(museum.npcs.length, 31, "31 exported museum + campus + surface town NPCs");
  const byNpcId = new Map(museum.npcs.map((n) => [n.id, n]));
  eq(byNpcId.get("concierge_aura")?.role, "support", "Concierge Aura has support role");
  eq(byNpcId.get("archivist_clara")?.role + ":" + byNpcId.get("archivist_clara")?.persona, "ai_persona:librarian");
  eq(byNpcId.get("barista_matteo")?.role + ":" + byNpcId.get("barista_matteo")?.persona, "ai_persona:barista");
  eq(byNpcId.get("scout_nova")?.role + ":" + byNpcId.get("scout_nova")?.persona, "ai_persona:scout");
  for (const n of museum.npcs) {
    eq(Array.isArray(n.textures) && n.textures.length === 6, true, n.id + " has 6 textures");
    eq(Array.isArray(n.lines) && n.lines.length >= 3, true, n.id + " has >= 3 rotating lines");
    eq(JSON.stringify(n).toLowerCase().includes("4/m"), false, n.id + " must never leak 4/m");
  }
});

run("[P5-7], [P5-9] web textures have 0 missing and 0 unreferenced PNGs, and guide has_pic avoids Mystery Lab 404s", () => {
  const colours = ["white", "light_grey", "grey", "black", "brown", "red", "orange", "yellow", "lime", "green", "cyan", "light_blue", "blue", "purple", "magenta", "pink"];
  const wantTop = new Set([
    "floor.png", "floor_alt.png", "frame.png", "ground.png", "teleporter.png",
    "tutor_avatar.png", "tutor_icon.png", "tutor_user.png",
    "border_0.png", "border_1.png", "border_2.png", "border_3.png", "border_4.png",
    "guide_symmetry_gate.png", "guide_tryit_pad.png",
    ...colours.map((c) => c + ".png"),
    ...data.regions.filter((r) => !r.hidden).map((r) => "guide_" + r.id + ".png"),
  ]);
  const haveTop = new Set(readdirSync(WEB + "/textures").filter((f) => f.endsWith(".png")));
  eq([...wantTop].filter((n) => !haveTop.has(n)).length, 0, "missing top textures");
  eq([...haveTop].filter((n) => !wantTop.has(n)).length, 0, "unreferenced top textures");
  eq(data.gate.guide.has_pic, true, "gate has_pic");
  eq(data.museum.guides.tryit_pad.has_pic, true, "tryit_pad has_pic");
  for (const r of data.regions) eq(r.guide.has_pic, !r.hidden, r.id + " has_pic");

  const haveGame = new Set(readdirSync(WEB + "/textures/game").filter((f) => f.endsWith(".png")));
  const needGame = new Set([
    "crystalminer_sign_back.png", "crystalminer_sign_rule.png",
    "crystalminer_sign_bar_1.png", "crystalminer_sign_bar_2.png",
    "crystalminer_sign_bar_3.png", "crystalminer_sign_bar_4.png",
  ]);
  const take = (s) => { for (const m of String(s || "").matchAll(/[\w-]+\.png/g)) needGame.add(m[0]); };
  for (const name of museum.palette) {
    const d = museum.defs[name];
    eq(!!d && !d.unknown, true, "a definition for " + name);
    (d.tiles || []).forEach(take);
  }
  museum.signs.forEach((s) => take(s.texture));
  museum.pictures.forEach((p) => take(p.texture));
  museum.npcs.forEach((n) => (n.textures || []).forEach(take));
  data.museum.structures.forEach((s) => take(s.plaque.texture));
  const letData = data.museum.lettering;
  for (const [fn, f] of Object.entries(letData.formats)) {
    for (let h = f.minh; h <= f.maxh; h += 32) needGame.add("crystalminer_sign_" + fn + "_" + h + ".png");
    for (const gs of [f.title, f.meta, ...f.body]) {
      for (const c of Object.keys(letData.metrics[gs].xoff)) needGame.add("crystalminer_" + gs + "_" + c + ".png");
    }
  }
  const missingGame = [...needGame].filter((n) => !haveGame.has(n));
  const unrefGame = [...haveGame].filter((n) => !needGame.has(n));
  eq(missingGame.length, 0, "missing game textures: " + missingGame.slice(0, 5).join(" "));
  eq(unrefGame.length, 0, "unreferenced game textures: " + unrefGame.slice(0, 5).join(" "));
});

run("the Try-it Pad: T slides, M mirrors, mid-air placement works inside YOUR SHAPE, and -4 achiral shapes are explained", () => {
  const pad = { build: museum.pad.build, result: museum.pad.result, detect: data.detect };
  const lever = (L) => museum.pad.levers.find((l) => l.letter === L);
  const B = pad.build, R = pad.result;
  // Mid-air placement inside YOUR SHAPE vs outside.
  const padMap = new Map();
  const insideAir = placementCell({ hit: null, eye: [B.x + 2, B.y + 2, B.z + 5], dir: [0, 0, -1], region: null, padBuild: B, blocks: padMap, inPadBox: inBox });
  eq(!!(insideAir && insideAir.ok && inBox(insideAir.pos, B)), true, "place_in_air inside Try-it Pad build box");
  const outsideAir = placementCell({ hit: null, eye: [0, 2, 0], dir: [0, 0, 1], region: null, padBuild: B, blocks: padMap, inPadBox: inBox });
  eq(outsideAir, null, "place_in_air outside Try-it Pad is ignored");

  const chiral = new Map([[0, 0, 0], [1, 0, 0], [2, 0, 0], [2, 0, 1], [0, 1, 0], [0, 2, 0]].map(([dx, dy, dz]) => [[B.x + 1 + dx, B.y + dy, B.z + 1 + dz].join(","), "red"]));
  const t = applyLever(lever("T"), chiral, pad);
  eq(t.matches, true);
  eq(t.copy.map((c) => [c[0] - R.x, c[1] - R.y, c[2] - R.z].join(",")).sort().join(" "),
    [...chiral.keys()].map((k) => { const [x, y, z] = k.split(",").map(Number); return [x - B.x, y - B.y, z - B.z].join(","); }).sort().join(" "), "T copies the shape as it is");
  eq(applyLever(lever("M"), chiral, pad).matches, false, "the mirror twin of a chiral shape never matches");
  eq(applyLever(lever("I"), chiral, pad).matches, false, "nor does its inverse");
  const one = new Map([[[B.x + 2, B.y + 2, B.z + 2].join(","), "blue"]]);
  eq(applyLever(lever("M"), one, pad).matches, true, "one block is its own mirror image");
  const m = applyLever(lever("M"), chiral, pad);
  eq(m.copy.map((c) => [c[0] - R.x, c[1] - R.y, c[2] - R.z].join(",")).sort().join(" "),
    [...chiral.keys()].map((k) => { const [x, y, z] = k.split(",").map(Number); return [4 - (x - B.x), y - B.y, z - B.z].join(","); }).sort().join(" "), "M mirrors east and west");

  // [P3-5] An 8-block -4 (S_4) orbit about (B.x+2, B.y+2, B.z+2) generated by (x,y,z) -> (-z, -y, x) on {(2,1,1), (1,2,0)}: point group -4 (no mirror, no inversion), yet achiral!
  const s4Offsets = [[2, 1, 1], [-1, -1, 2], [-2, 1, -1], [1, -1, -2], [1, 2, 0], [0, -2, 1], [-1, 2, 0], [0, -2, -1]];
  const s4 = new Map(s4Offsets.map(([dx, dy, dz]) => [[B.x + 2 + dx, B.y + 2 + dy, B.z + 2 + dz].join(","), "purple"]));
  eq(detect(s4, data.detect).entry.symbol, "-4", "8-block motif has pure -4 point symmetry");
  const s4Res = applyLever(lever("M"), s4, pad);
  eq(s4Res.matches, true, "-4 shape is achiral and matches its mirror twin");
  const msg = verdict(lever("M"), true, s4Res.matches);
  eq(msg.includes("rotoinversion") && msg.includes("-4"), true, "verdict explains improper symmetry including -4: " + msg);
});

run("[P4-18], [P3-7], [P4-21] prediction rules, periodic whatSymmetry notes, Gate display camera poses, and webSteps translations", () => {
  eq(wantsPrediction(byId.get("free_lab"), byId.get("free_lab").region, {}), false, "Free Lab skips prediction");
  eq(wantsPrediction(byId.get("mystery_lab"), byId.get("mystery_lab").region, {}), false, "Mystery Lab skips prediction");
  eq(wantsPrediction(byId.get("impossible_room"), byId.get("impossible_room").region, {}), false, "1-op non-periodic world skips prediction");
  eq(wantsPrediction(byId.get("translation_hall"), byId.get("translation_hall").region, {}), true, "1-op periodic lattice world asks prediction");
  eq(wantsPrediction(byId.get("mirror_plaza"), byId.get("mirror_plaza").region, {}), true, "Mirror Plaza asks prediction on first block");
  eq(wantsPrediction(byId.get("mirror_plaza"), byId.get("mirror_plaza").region, { mirror_plaza: true }), false, "already-predicted world skips prediction");

  eq(whatSymmetryNote(byId.get("mirror_plaza").region), "", "point-group world needs no periodic caveat");
  eq(whatSymmetryNote(byId.get("pinwheel_tiles").region).includes("1-block-flat"), true, "2D tile world warns about horizontal mirror");
  eq(whatSymmetryNote(byId.get("screw_hall").region).includes("translations, screws and glides"), true, "3D space-group world warns about finite cluster");

  const expectedX = { A: 21, B: 7, C: -7, D: -21 };
  for (const letter of ["A", "B", "C", "D"]) {
    const pose = faceDisplayPose(data.gate, letter);
    eq(!!pose, true, "pose for Display " + letter);
    eq(pose.pos.join(","), expectedX[letter] + ",1,-11", "stand position in front of Display " + letter);
    eq(Math.abs(pose.yaw - Math.PI) < 1e-9, true, "facing south toward Display " + letter);
    eq(pose.pitch < -0.2 && pose.pitch > -0.4, true, "looking slightly down so Display " + letter + " sits above quiz card");
  }

  // Every exported guide step and tier explanation translates Luanti slash commands cleanly while keeping 4/mmm, 2/m, 1/2 intact.
  const lines = [];
  for (const a of [data.gate, { guide: data.museum.guides.tryit_pad }, ...data.regions]) {
    if (a.guide && a.guide.steps) lines.push(...a.guide.steps);
    for (const arr of Object.values(a.explain || {})) lines.push(...arr);
  }
  for (const line of lines) {
    const out = webSteps(line);
    const leftover = out.match(/(?<![A-Za-z0-9])\/(?:quiz|explain|whatsymmetry|symmetry|challenge|clearlab|step|byhand|tour|ask|goto|elements|stereogram|hunt|showcase)\b/);
    eq(leftover, null, "untranslated command in: " + out);
  }
  eq(webSteps("Point group 4/mmm has 2/m and a 1/4 turn").includes("4/mmm") && webSteps("2/m").includes("2/m"), true, "crystallographic notation preserved");
});

// The crystal exhibits' live pipeline, both standalone and against exhibit_live.lua.
const Live = await import("../experimental/web/js/exhibit_live.js");
const ELEMENTS = data.museum.elements;

run("[P3-3], [P3-4], [P2-3] exhibit_live.js formats Pauling/Hill display formulas, rejects malformed parens, and validates JSON schemas", () => {
  const mkSites = (pairs) => ({ sites: pairs.flatMap(([el, n]) => Array.from({ length: n }, () => ({ species: [{ element: el, occu: 1 }] }))) });
  eq(Live.displayFormula(mkSites([["O", 3], ["Sr", 1], ["Ti", 1]])), "SrTiO3", "SrTiO3 Pauling order");
  eq(Live.displayFormula(mkSites([["Ti", 1], ["Ca", 1], ["O", 3]])), "CaTiO3", "CaTiO3 Pauling order");
  eq(Live.displayFormula(mkSites([["O", 32], ["Mg", 4], ["Mn", 16]])), "MgMn4O8", "MgMn4O8 GCD + Pauling order");
  eq(Live.displayFormula(mkSites([["O", 4], ["Sr", 4]])), "SrO", "SrO omits 1 subscripts");
  eq(Live.displayFormula(mkSites([["O", 3], ["C", 1], ["Ca", 1]])), "CaCO3", "inorganic carbonate keeps Ca before C before O");
  eq(Live.displayFormula(mkSites([["H", 4], ["C", 1]])), "CH4", "CH4 Hill order");
  eq(Live.displayFormula(mkSites([["O", 11], ["H", 22], ["C", 12]])), "C12H22O11", "sucrose Hill order");

  eq(Live.nameFingerprint("(Fe2O3"), null, "unclosed leading paren rejected");
  eq(Live.nameFingerprint("BaTi(SiO3"), null, "unclosed inner paren rejected");
  eq(Live.nameFingerprint("Fe2O3)"), null, "stray closing paren rejected");
  eq(Live.nameFingerprint("Fe()O3"), null, "empty paren group rejected");
  eq(Live.nameFingerprint("Fe0O3"), null, "zero multiplier rejected");
  eq(Live.nameFingerprint(""), null, "empty string rejected");
  eq(Live.nameFingerprint("Ca(TiS2)4").formula, "Ca1S8Ti4", "parenthesized multiplier in nameFingerprint");
  eq(Live.fingerprintFormula("Ca(TiS2)4").formula, "Ca1S8Ti4", "parenthesized multiplier in fingerprintFormula");
  eq(Live.fingerprintFormula("alpha-SrTiO3").formula, "O3Sr1Ti1", "prefix skipped without repeating matches");
  eq(Live.fingerprintFormula("").anonymous, "-0", "empty formula fingerprint");
  const hugeFormula = "Fe" + "9".repeat(350) + "O2";
  eq(Live.nameFingerprint(hugeFormula), null, "overflowing strict formula multiplier rejected");
  eq(Live.fingerprintFormula(hugeFormula).formula, "O1", "overflowing lenient formula multiplier terminates cleanly");
  eq(Live.nameFingerprint("(O999999)999999"), null, "nested overflowing multiplier rejected");

  const badLat = { id: "abc", lattice: { a: NaN, b: 5, c: 5, alpha: 90, beta: 90, gamma: 90, matrix: [[5, 0, 0], [0, 5, 0], [0, 0, 5]] }, sites: [] };
  eq(!!Live.prepare(badLat, ELEMENTS).error, true, "NaN lattice length rejected cleanly");
  const degen = { id: "abc", lattice: { a: 5, b: 5, c: 5, alpha: 90, beta: 90, gamma: 90, matrix: [[5, 0, 0], [5, 0, 0], [0, 0, 5]] }, sites: [] };
  eq(Live.prepare(degen, ELEMENTS).error, "degenerate lattice matrix", "singular lattice matrix rejected");

  // Oversized lattice.matrix with small a/b/c must reject before lineVoxels rasterization (< 50 ms).
  const mkOversized = (matrix) => ({
    id: "oversized", name: "Oversized", md5: "oversized",
    lattice: { a: 4, b: 4, c: 4, alpha: 90, beta: 90, gamma: 90, matrix },
    sites: [
      { abc: [0.25, 0.25, 0.25], species: [{ element: "Sr", occu: 1 }] },
      { abc: [0.75, 0.75, 0.75], species: [{ element: "O", occu: 1 }] },
    ],
  });
  for (const scale of [5000, 1e7, 1e150]) {
    const t0 = performance.now();
    const res = Live.prepare(mkOversized([[scale, 0, 0], [0, scale, 0], [0, 0, scale]]), ELEMENTS);
    const dt = performance.now() - t0;
    eq(res.error === "horizontal footprint is too large" || res.error === "degenerate lattice matrix", true, "oversized matrix " + scale + " rejected: " + res.error);
    eq(dt < 50, true, "oversized matrix " + scale + " rejected fast before lineVoxels (" + dt.toFixed(2) + " ms)");
  }
  const tTall = performance.now();
  const tallRes = Live.prepare(mkOversized([[4, 0, 0], [0, 4, 0], [0, 0, 1e7]]), ELEMENTS);
  eq(tallRes.error, "cell is too tall", "tall oversized matrix rejected");
  eq(performance.now() - tTall < 50, true, "tall oversized matrix rejected fast before lineVoxels");
});

if (ref) {
  run("live exhibits: the same atoms, bonds and unit cell as the Lua pipeline, on the game's sample records", () => {
    ref.live.records.forEach((rec, i) => {
      const want = ref.live.prepared[i], got = Live.prepare(rec, ELEMENTS);
      const name = rec.name || rec.id;
      if (want.error) { eq(got.error, want.error, name); return; }
      eq(got.error, undefined, name + " was rejected: " + got.error);
      for (const k of ["atoms", "lo", "hi", "cell", "bonds"]) eq(JSON.stringify(got[k]), JSON.stringify(want[k]), name + " " + k);
      if (ref.live.has_display_formula) eq(got.formula, want.formula, name + " formula");
    });
  });

  run("live exhibits: rejects what the game rejects, with the same reasons", () => {
    for (const r of ref.live.rejected) eq(Live.prepare(r.record, ELEMENTS).error || "accepted", r.error, r.record.name);
  });

  run("live exhibits: the same fingerprints for records, names and formulas", () => {
    ref.live.records.forEach((rec, i) => {
      const fp = Live.fingerprint(rec);
      eq(fp.formula + " " + fp.anonymous, ref.live.fingerprints[i].join(" "), rec.name);
    });
    if (ref.live.has_display_formula) {
      for (const [name, formula, anonymous] of ref.live.names) {
        const fp = name.startsWith("formula:") ? Live.fingerprintFormula(name.slice(8)) : Live.nameFingerprint(name);
        eq(fp ? fp.formula + " " + fp.anonymous : "none", formula === false ? "none" : formula + " " + anonymous, name);
      }
    }
  });

  run("live exhibits: a prepared record has the shape of a baked one, and the baked ones round-trip", () => {
    const rec = ref.live.records[1];
    const room = Live.forRoom(Live.prepare(rec, ELEMENTS));
    const baked = data.museum.structures.find((s) => s.id === rec.id);
    eq(!!baked, true, "the baked SrTiO3");
    eq(JSON.stringify(room.atoms), JSON.stringify(baked.atoms), "atoms from the model's origin");
    eq(JSON.stringify(room.dots.map((d) => d.slice(0, 3))), JSON.stringify(baked.dots.map((d) => d.slice(0, 3))), "marker positions");
    eq(room.plaque.text.split("\n")[0], baked.plaque.text.split("\n")[0], "the panel's title");
    eq(room.plaque.text.split("\n")[1], "## SrTiO3", "the panel's display formula");
    eq(room.plaque.text.split("\n").slice(2).join("\n"), baked.plaque.text.split("\n").slice(2).join("\n"), "the panel's cell, atoms and source");
  });
}

const { texture: signTexture } = await import("../experimental/web/js/sign_layout.js");
run("live exhibits: a panel's lettering is the game's, letter for letter", () => {
  for (const s of data.museum.structures) eq(signTexture(data.museum.lettering, "panel", s.plaque.text).texture, s.plaque.texture, s.name);
  if (ref) {
    for (const s of ref.live.signs) {
      const got = signTexture(data.museum.lettering, "panel", s.text);
      eq(got.texture, s.texture, s.text.slice(0, 30));
      eq(got.fits + " " + got.w + "x" + got.h, s.fits + " " + s.w + "x" + s.h, "fit and size of " + s.text.slice(0, 30));
    }
    const live = Live.forRoom(Live.prepare(ref.live.records[0], ELEMENTS));
    eq(signTexture(data.museum.lettering, "panel", live.plaque.text).fits, true, "a live panel fits");
  }
});

const HL = await import("../experimental/web/js/hologram_logic.js");
const HOLO = data.museum.hologram;
run("holograms: level of detail, visibility rules, plaques, and Lua point parity", () => {
  const plaques = museum.signs.filter((s) => s.holo).map((s) => s.holo).sort().join(",");
  eq(plaques, "1,2,3,4,5,6", "a plaque for each pedestal in the museum");
  for (const s of data.museum.structures) {
    const pts = HL.points(HOLO, ELEMENTS, s.grid, [-47, 4, 30], 1);
    eq(pts.length > 0 && pts.length <= HOLO.max_points, true, s.name + " hologram points");
    const pl = HL.plaqueText(HOLO, 1, s);
    eq(signTexture(data.museum.lettering, "plaque", pl).fits, true, s.name + " hologram plaque fits");
  }
  if (ref) {
    let thinned = false;
    for (const h of ref.live.holograms) {
      const got = HL.points(HOLO, ELEMENTS, h.grid, [-47, 4, 30], h.tier);
      eq(got.length, h.points.length, "points at tier " + h.tier);
      got.forEach((p, i) => {
        const w = h.points[i];
        for (let a = 0; a < 3; a++) if (Math.abs(p.pos[a] - w[a]) > 1e-9) throw new Error("point " + i + " axis " + a + ": " + p.pos[a] + " vs " + w[a]);
        eq([p.colour, p.kind, p.size.toFixed(6), p.spread.toFixed(6), p.amount, p.exptime].join(" "), [w[3], w[4], w[5].toFixed(6), w[6].toFixed(6), w[7], w[8]].join(" "), "point " + i);
      });
      const raw = h.grid.atoms.length + h.grid.bonds.length + h.grid.cell.length;
      if (h.tier === 1 && raw > HOLO.max_points) thinned = true;
      eq(HL.plaqueText(HOLO, 3, Object.assign({ grid: h.grid }, h.record)), h.plaque, "plaque");
      eq(signTexture(data.museum.lettering, "plaque", h.plaque).fits, true, "the plaque fits: " + h.plaque.split("\n")[0]);
    }
    eq(thinned, true, "a sample big enough to be thinned");
    for (const [d, ...tiers] of ref.live.lod) eq([HL.lod(d), HL.lod(d, 1), HL.lod(d, 2), HL.lod(d, 3)].join(","), tiers.join(","), "level of detail at " + d);
    for (const [p, off, on] of ref.live.visible) eq(HL.visible(HOLO, p, false) + " " + HL.visible(HOLO, p, true), off + " " + on, "visible at " + p);
  }
});

const Fetch = await import("../experimental/web/js/exhibit_fetch.js");
run("the loading notice says what the game's says", () => {
  eq(Fetch.noticeLines("searching", 0).join(" | "), "Loading a random crystal structure | Searching the Materials Project. 0 s", "searching notice");
  eq(Fetch.noticeSuccess("SrTiO3", 4).join(" | "), "Structure ready: SrTiO3 | Entering exhibit room 4", "success notice");
  if (ref) {
    for (const c of ref.live.notice) {
      if (c[0] === "lines") eq(Fetch.noticeLines(c[1], c[2], c[3] || undefined).join(" | "), c[4] + " | " + c[5], c[1] + " at " + c[2]);
      else if (c[0] === "success") eq(Fetch.noticeSuccess(c[1], 4).join(" | "), c[2] + " | " + c[3], "ready");
      else eq(Fetch.noticeFailure(c[1] || undefined).join(" | "), c[2] + " | " + c[3], "failure");
    }
    eq(Fetch.NOTICE.SUCCESS_SECONDS + " " + Fetch.NOTICE.FAILURE_SECONDS, ref.live.notice_seconds.join(" "), "how long it stays");
  }
});

// The loader (exhibit_fetch.js) against a fake api/mp.php serving sample records (usable both with and without Lua!).
const { loadStructure } = await import("../experimental/web/js/exhibit_fetch.js");
function fakeApi(answer) {
  const asked = [];
  const fetchFn = async (url) => {
    const q = new URLSearchParams(url.split("?")[1]);
    asked.push(q.toString());
    const [status, body] = answer(q);
    if (status === 0) throw new Error("offline");
    return { ok: status < 400, status, json: async () => body };
  };
  return { fetchFn, asked };
}
const SAMPLE_RECORDS = ref ? ref.live.records : ["MgMn4O8-0", "SrTiO3", "CaTiO3"].map((n) => JSON.parse(readFileSync("data/mpcontribs/" + n + ".json", "utf8")));
const serve = (q) => q.has("element") ? [200, { data: SAMPLE_RECORDS.map((r) => ({ id: r.id, name: r.name })) }]
  : [200, SAMPLE_RECORDS.find((r) => r.id === q.get("id"))];
const accepted = new Set(SAMPLE_RECORDS.filter((r) => !Live.prepare(r, ELEMENTS).error).map((r) => r.id));

await runAsync("live loader: finds a structure the pipeline accepts, in the shape of a baked one", async () => {
  const api = fakeApi(serve);
  const stages = [];
  const got = await loadStructure({ elements: ELEMENTS, fetchFn: api.fetchFn, onStage: (st, d) => stages.push(st + ": " + d) });
  eq(!!got.structure, true, "a structure (" + got.error + ")");
  eq(accepted.has(got.structure.id), true, "an accepted record");
  eq(got.structure.live && !!got.structure.plaque.text && !!got.structure.fingerprint && !!got.structure.grid, true, "live, with a panel text, a fingerprint and a grid");
  eq(api.asked[0].startsWith("element="), true, "a list first");
  eq(stages[0] + " / " + stages[stages.length - 1], "searching: Searching list 1 of up to 30 / building: Building the exhibit room...", "the notice's stages");
  eq(stages.some((x) => x.startsWith("checking: Checking record 1 of up to 60")), true, "checking a record");
});

await runAsync("live loader: never shows what is already on show, or what is like it", async () => {
  const api = fakeApi(serve);
  const got = await loadStructure({ elements: ELEMENTS, fetchFn: api.fetchFn, shown: new Set(SAMPLE_RECORDS.map((r) => r.md5)) });
  eq(!got.structure && got.error.startsWith("No suitable structure found"), true, "every record already on show: " + got.error);
  eq(api.asked.filter((q) => q.startsWith("id=")).length <= 3, true, "each record checked once");
  const fps = SAMPLE_RECORDS.map((r) => Live.fingerprint(r));
  const none = await loadStructure({ elements: ELEMENTS, fetchFn: fakeApi(serve).fetchFn, excluded: fps });
  eq(!!none.error, true, "every record is like one on show");
});

await runAsync("live loader: gives up after three network errors, and at once when the site refuses", async () => {
  const offline = fakeApi(() => [0]);
  const got = await loadStructure({ elements: ELEMENTS, fetchFn: offline.fetchFn });
  eq(offline.asked.length, 3, "requests sent offline");
  eq(got.error, "No suitable structure found (rejected: 3 http error)", "the message");
  const down = fakeApi(() => [502, { error: "timeout" }]);
  await loadStructure({ elements: ELEMENTS, fetchFn: down.fetchFn });
  eq(down.asked.length, 3, "requests sent while the Materials Project times out");
  const limited = fakeApi(() => [429, { error: "That is a lot of crystal structures for one hour." }]);
  const stop = await loadStructure({ elements: ELEMENTS, fetchFn: limited.fetchFn });
  eq(limited.asked.length + " " + stop.stop + " " + stop.error, "1 true That is a lot of crystal structures for one hour.", "a refusal");
});

// PHP endpoint syntax & security checks ([P4-6], [P4-7], [P4-16], [P4-17]) when php CLI is installed.
if (PHP_BIN) {
  function runPhp(code, { env = {}, input = "" } = {}) {
    const res = spawnSync(PHP_BIN, ["-d", "error_log=/dev/null", "-r", code], {
      encoding: "utf8",
      input,
      env: { ...process.env, ...env },
    });
    if (res.stderr && res.stderr.trim() !== "") throw new Error("PHP error: " + res.stderr.trim());
    return res;
  }

  run("PHP API syntax check (php -l experimental/web/api/*.php)", () => {
    for (const f of ["common.php", "chat.php", "mp.php", "config.example.php"]) {
      const res = spawnSync(PHP_BIN, ["-l", WEB + "/api/" + f], { encoding: "utf8" });
      eq(res.status, 0, f + ": " + res.stderr + res.stdout);
    }
  });

  run("[P4-7] PHP same_site_only rejects Sec-Fetch-Site: cross-site, missing POST Origin, and accepts IPv6 [::1]:8080", () => {
    const apiCommon = resolve(WEB + "/api/common.php");
    const callSameSite = (srv) => {
      const srvJson = JSON.stringify(JSON.stringify(srv));
      const code = `register_shutdown_function(function(){ echo "\\nCODE=" . http_response_code(); }); $_SERVER = json_decode(${srvJson}, true); require ${JSON.stringify(apiCommon)}; same_site_only(); echo "ALLOWED";`;
      return runPhp(code).stdout;
    };
    eq(callSameSite({ REQUEST_METHOD: "GET", HTTP_HOST: "127.0.0.1:8080", HTTP_SEC_FETCH_SITE: "cross-site" }).includes("CODE=403"), true, "Sec-Fetch-Site: cross-site rejected");
    eq(callSameSite({ REQUEST_METHOD: "POST", HTTP_HOST: "127.0.0.1:8080" }).includes("CODE=403"), true, "POST without Origin/Referer rejected");
    eq(callSameSite({ REQUEST_METHOD: "POST", HTTP_HOST: "127.0.0.1:8080", HTTP_ORIGIN: "https://evil.example" }).includes("CODE=403"), true, "mismatched Origin rejected");
    eq(callSameSite({ REQUEST_METHOD: "POST", HTTP_HOST: "[::1]:8080", HTTP_ORIGIN: "http://[::1]:8080", HTTP_SEC_FETCH_SITE: "same-origin" }).includes("ALLOWED"), true, "bracketed IPv6 [::1]:8080 accepted");
    eq(callSameSite({ REQUEST_METHOD: "GET", HTTP_HOST: "[::1]:8080", HTTP_SEC_FETCH_SITE: "same-origin" }).includes("ALLOWED"), true, "same-origin GET accepted");
  });

  run("[P4-6] PHP rate limiter fails closed (503) on unwritable cache, masks IPv6 to /64, and evicts stale counters", () => {
    const apiCommon = resolve(WEB + "/api/common.php");
    const failClosed = runPhp(
      `register_shutdown_function(function(){ echo "\\nCODE=" . http_response_code(); }); require ${JSON.stringify(apiCommon)}; per_visitor_hour('v', 10, 'limit');`,
      { env: { CRYSTALMINER_CACHE_DIR: "/dev/null/unwritable-cache" } },
    ).stdout;
    eq(failClosed.includes("CODE=503"), true, "unwritable cache fails closed with 503: " + failClosed);

    const hashes = JSON.parse(runPhp(`
      require ${JSON.stringify(apiCommon)};
      $ips = ['2001:db8:abcd:12:1111:2222:3333:4444', '2001:db8:abcd:0012:aaaa:bbbb:cccc:dddd', '2001:db8:abcd:13::1', '203.0.113.9', '::ffff:203.0.113.9'];
      $out = [];
      foreach ($ips as $ip) { $_SERVER['REMOTE_ADDR'] = $ip; $out[] = visitor(); }
      echo json_encode($out);
    `).stdout);
    eq(hashes[0], hashes[1], "same /64 IPv6 subnet shares visitor bucket");
    eq(hashes[0] !== hashes[2], true, "distinct /64 IPv6 subnets get distinct buckets");
    eq(hashes[3], hashes[4], "IPv4-mapped IPv6 matches native IPv4 bucket");
    eq(hashes[3] !== hashes[0], true, "IPv4 and IPv6 buckets do not collide");

    const tmp = mkdtempSync(join(tmpdir(), "crystalminer-php-cache-"));
    try {
      const staleVisitor = join(tmp, "v_" + "a".repeat(64) + ".php");
      const freshVisitor = join(tmp, "mpv_" + "b".repeat(64) + ".php");
      const staleDay = join(tmp, "day_2025-01-01.php");
      const mpStructure = join(tmp, "mp_" + "c".repeat(64) + ".php");
      for (const f of [staleVisitor, freshVisitor, staleDay, mpStructure]) writeFileSync(f, "<?php exit; ?>\n{}");
      const old = new Date(Date.now() - 3 * 86400 * 1000);
      utimesSync(staleVisitor, old, old);
      utimesSync(staleDay, old, old);
      utimesSync(mpStructure, old, old);
      runPhp(`require ${JSON.stringify(apiCommon)}; maybe_cleanup_counters(${JSON.stringify(tmp)}, true);`);
      eq(existsSync(staleVisitor), false, "expired v_* counter evicted");
      eq(existsSync(staleDay), false, "expired day_* counter evicted");
      eq(existsSync(freshVisitor), true, "fresh mpv_* counter retained");
      eq(existsSync(mpStructure), true, "30-day mp_* structure cache retained");
    } finally {
      rmSync(tmp, { recursive: true, force: true });
    }
  });

  run("[P4-16], [P4-17] PHP mp.php strict \\A...\\z validation, webroot .env guard, and chat.php refusal/<think>/503 hardening", () => {
    const apiCommon = resolve(WEB + "/api/common.php");
    const apiMp = resolve(WEB + "/api/mp.php");
    const apiChat = resolve(WEB + "/api/chat.php");
    const tmp = mkdtempSync(join(tmpdir(), "crystalminer-php-api-"));
    try {
      // mp.php rejects trailing newline %0A before touching counters or cURL.
      const runMp = (query) => {
        const qJson = JSON.stringify(JSON.stringify(query));
        return runPhp(
          `register_shutdown_function(function(){ echo "\\nCODE=" . http_response_code(); }); $_SERVER = ['REQUEST_METHOD' => 'GET', 'HTTP_HOST' => '127.0.0.1:8080', 'HTTP_SEC_FETCH_SITE' => 'same-origin']; $_GET = json_decode(${qJson}, true); require ${JSON.stringify(apiMp)};`,
          { env: { CRYSTALMINER_CACHE_DIR: tmp, MP_API: "test-mp-key-not-called", CRYSTALMINER_LIVE_EXHIBITS: "1" } },
        ).stdout;
      };
      eq(runMp({ element: "Ti\n" }).includes("CODE=400"), true, "mp.php rejects ?element=Ti\\n");
      eq(runMp({ id: "602ec159388c44668e267444\n" }).includes("CODE=400"), true, "mp.php rejects ?id=<24hex>\\n");

      // Webroot .env guard: when DOCUMENT_ROOT contains a directory, settings() ignores .env inside DOCUMENT_ROOT.
      const fakeDocroot = join(tmp, "docroot");
      mkdirSync(fakeDocroot, { recursive: true });
      writeFileSync(join(fakeDocroot, ".env"), "TEST_WEBROOT_SECRET=leaked\n");
      const insideCheck = runPhp(
        `$_SERVER['DOCUMENT_ROOT'] = ${JSON.stringify(fakeDocroot)}; require ${JSON.stringify(apiCommon)}; echo is_webroot_dir(${JSON.stringify(fakeDocroot)}) ? 'BLOCKED' : 'OPEN';`,
      ).stdout;
      eq(insideCheck.trim(), "BLOCKED", "DOCUMENT_ROOT directory flagged as webroot");

      // chat.php returns generic 503 without leaking env variable names or internal config details when unconfigured.
      const unconfigured = runPhp(
        `register_shutdown_function(function(){ echo "\\nCODE=" . http_response_code(); });
         $_SERVER = ['REQUEST_METHOD' => 'POST', 'HTTP_HOST' => '127.0.0.1:8080', 'HTTP_ORIGIN' => 'http://127.0.0.1:8080', 'CONTENT_TYPE' => 'application/json', 'DOCUMENT_ROOT' => ${JSON.stringify(resolve("."))}];
         require ${JSON.stringify(apiChat)};`,
        {
          env: { CRYSTALMINER_CACHE_DIR: tmp, CRYSTALMINER_TUTOR_MODEL: "openai/gpt-4o-mini", OPENAI_API_KEY: "", CRYSTALMINER_TUTOR_API_KEY: "" },
          input: JSON.stringify({ question: "What is a mirror plane?", tier: 1, place: "Mirror Plaza" }),
        },
      ).stdout;
      eq(unconfigured.includes("CODE=503"), true, "unconfigured chat.php returns 503");
      eq(unconfigured.includes("OPENAI_API_KEY"), false, "503 response does not leak internal env var details");

      // Non-string JSON fields must return HTTP 400 (or sanitize safely) with zero PHP warnings under display_errors=1.
      const runChatWarn = (payload) => spawnSync(PHP_BIN, ["-d", "error_log=/dev/null", "-d", "display_errors=1", "-d", "error_reporting=32767", "-r",
        `register_shutdown_function(function(){ echo "\\nCODE=" . http_response_code(); });
         $_SERVER = ['REQUEST_METHOD' => 'POST', 'HTTP_HOST' => '127.0.0.1:8080', 'HTTP_ORIGIN' => 'http://127.0.0.1:8080', 'CONTENT_TYPE' => 'application/json', 'DOCUMENT_ROOT' => ${JSON.stringify(resolve("."))}];
         require ${JSON.stringify(apiChat)};`], {
        encoding: "utf8",
        input: JSON.stringify(payload),
        env: { ...process.env, CRYSTALMINER_CACHE_DIR: tmp, CRYSTALMINER_TUTOR_MODEL: "openai/gpt-4o-mini", OPENAI_API_KEY: "", CRYSTALMINER_TUTOR_API_KEY: "" },
      });
      const badTypes = runChatWarn({
        question: ["not-a-string"],
        place: ["bad"],
        tier: ["bad"],
        history: [{ role: "user", text: ["arr"] }, { role: "assistant", text: ["arr"] }],
      });
      eq(badTypes.stderr.trim(), "", "non-string question produces zero stderr warnings");
      eq(badTypes.stdout.includes("Warning") || badTypes.stdout.includes("Notice"), false, "non-string question produces zero stdout PHP warnings: " + badTypes.stdout);
      eq(badTypes.stdout.includes("CODE=400"), true, "non-string question rejected with HTTP 400: " + badTypes.stdout);
      const badPlace = runChatWarn({
        question: "What is a mirror?",
        place: ["bad"],
        tier: ["bad"],
        history: [{ role: "user", text: ["arr"] }, { role: "assistant", text: ["arr"] }],
      });
      eq(badPlace.stderr.trim(), "", "non-string place/history produces zero stderr warnings");
      eq(badPlace.stdout.includes("Warning") || badPlace.stdout.includes("Notice"), false, "non-string place/history produces zero stdout PHP warnings: " + badPlace.stdout);
      eq(badPlace.stdout.includes("CODE=503"), true, "valid question with non-string place reaches config cleanly without warnings: " + badPlace.stdout);

      // Extract extract_chat_answer from chat.php and verify refusal, content_filter, and unclosed <think> handling.
      const chatSrc = readFileSync(apiChat, "utf8");
      const fnMatch = chatSrc.match(/function extract_chat_answer[\s\S]*?\n\}/);
      eq(!!fnMatch, true, "extract_chat_answer helper present");
      const answerCases = JSON.parse(runPhp(`
        ${fnMatch[0]}
        echo json_encode([
          'anth_refusal' => extract_chat_answer(true, ['stop_reason' => 'refusal', 'content' => []]),
          'anth_ok' => extract_chat_answer(true, ['stop_reason' => 'end_turn', 'content' => [['type' => 'text', 'text' => 'Prism: Mirror symmetry!']]]),
          'oai_filter' => extract_chat_answer(false, ['choices' => [['finish_reason' => 'content_filter', 'message' => ['content' => '']]]]),
          'oai_refusal' => extract_chat_answer(false, ['choices' => [['finish_reason' => 'stop', 'message' => ['content' => '', 'refusal' => 'policy']]]]),
          'oai_unclosed_think' => extract_chat_answer(false, ['choices' => [['finish_reason' => 'stop', 'message' => ['content' => '<think>secret internal reasoning without closing tag']]]]),
          'oai_closed_think' => extract_chat_answer(false, ['choices' => [['finish_reason' => 'stop', 'message' => ['content' => '<think>internal</think>Tutor: Four copies.']]]]),
        ]);
      `).stdout);
      eq(answerCases.anth_refusal.error.includes("can't answer"), true, "Anthropic refusal handled");
      eq(answerCases.anth_ok.answer, "Mirror symmetry!", "Anthropic text extracted and Prism: prefix stripped");
      eq(answerCases.oai_filter.error.includes("can't answer"), true, "OpenAI content_filter handled");
      eq(answerCases.oai_refusal.error.includes("can't answer"), true, "OpenAI message.refusal handled");
      eq(!!answerCases.oai_unclosed_think.error && !JSON.stringify(answerCases.oai_unclosed_think).includes("secret"), true, "unclosed <think> stripped without leaking reasoning");
      eq(answerCases.oai_closed_think.answer, "Four copies.", "closed <think> stripped and Tutor: prefix stripped");
      eq(chatSrc.includes("'effort' => 'low'") && chatSrc.includes("'cache_control' => ['type' => 'ephemeral']"), true, "Anthropic effort: low and ephemeral cache_control set");
      eq(chatSrc.includes("$clean($q['text'] ?? '', 300)") && chatSrc.includes("$clean($a['text'] ?? '', 900)"), true, "client history capped at 300 user / 900 assistant chars");
    } finally {
      rmSync(tmp, { recursive: true, force: true });
    }
  });

  run("[BUG-28] PHP common.php disables display_errors and chat.php handles out-of-range float tier without overflow warnings", () => {
    const apiCommon = resolve(WEB + "/api/common.php");
    const apiChat = resolve(WEB + "/api/chat.php");
    const tmp = mkdtempSync(join(tmpdir(), "crystalminer-php-bug28-"));
    try {
      for (const rawJson of [
        '{"question":"What is a mirror?","tier":1e30}',
        '{"question":"What is a mirror?","tier":1e100}',
        '{"question":"What is a mirror?","tier":-1e100}',
        '{"question":"What is a mirror?","tier":"1e100"}',
        '{"question":"What is a mirror?","tier":1e309}',
      ]) {
        const res = spawnSync(PHP_BIN, ["-d", "error_log=/dev/null", "-d", "display_errors=1", "-d", "error_reporting=32767", "-r", `
          $GLOBALS['__cm_warns'] = [];
          set_error_handler(function($no, $str) { $GLOBALS['__cm_warns'][] = $str; return false; });
          register_shutdown_function(function() {
            if (!empty($GLOBALS['__cm_warns'])) fwrite(STDERR, "WARNS:" . implode(" | ", $GLOBALS['__cm_warns']));
          });
          $_SERVER = [
            'REQUEST_METHOD' => 'POST',
            'HTTP_HOST' => '127.0.0.1:8080',
            'HTTP_ORIGIN' => 'http://127.0.0.1:8080',
            'CONTENT_TYPE' => 'application/json',
            'REMOTE_ADDR' => '127.0.0.1',
          ];
          require ${JSON.stringify(apiChat)};
        `], {
          encoding: "utf8",
          input: rawJson,
          env: { ...process.env, CRYSTALMINER_CACHE_DIR: tmp, CRYSTALMINER_TUTOR_MODEL: "bad_spec" },
        });
        eq(res.stderr.trim(), "", "zero PHP warnings for " + rawJson + " (stderr: " + res.stderr + ")");
        eq(res.stdout.includes("Warning") || res.stdout.includes("chat.php"), false, "no warning/path leaked to stdout for " + rawJson + ": " + res.stdout);
        const parsed = JSON.parse(res.stdout);
        eq(parsed.error, "Prism is not set up on this site yet.", "valid JSON response for " + rawJson);
      }

      const dispCheck = spawnSync(PHP_BIN, ["-d", "display_errors=1", "-r", `require ${JSON.stringify(apiCommon)}; echo ini_get('display_errors');`], { encoding: "utf8" });
      eq(dispCheck.stdout.trim() === "0" || dispCheck.stdout.trim() === "", true, "common.php suppresses display_errors even under -d display_errors=1 (got " + JSON.stringify(dispCheck.stdout) + ")");
    } finally {
      rmSync(tmp, { recursive: true, force: true });
    }
  });

  run("[BUG-29] PHP same_site_only compares normalized scheme+host+port and chat.php requires Content-Type: application/json", () => {
    const apiCommon = resolve(WEB + "/api/common.php");
    const apiChat = resolve(WEB + "/api/chat.php");
    const callSameSite = (srv) => {
      const srvJson = JSON.stringify(JSON.stringify(srv));
      const code = `register_shutdown_function(function(){ echo "\\nCODE=" . http_response_code(); }); $_SERVER = json_decode(${srvJson}, true); require ${JSON.stringify(apiCommon)}; same_site_only(); echo "ALLOWED";`;
      return runPhp(code).stdout;
    };

    // Cross-port and cross-scheme Origins/Referers and Sec-Fetch-Site: same-site must be rejected with 403.
    eq(callSameSite({ REQUEST_METHOD: "POST", HTTP_HOST: "127.0.0.1:8080", HTTP_ORIGIN: "http://127.0.0.1:3000" }).includes("CODE=403"), true, "cross-port Origin rejected");
    eq(callSameSite({ REQUEST_METHOD: "POST", HTTP_HOST: "127.0.0.1:8080", HTTP_REFERER: "http://127.0.0.1:3000/index.html" }).includes("CODE=403"), true, "cross-port Referer rejected");
    eq(callSameSite({ REQUEST_METHOD: "POST", HTTPS: "on", HTTP_HOST: "example.com", HTTP_ORIGIN: "http://example.com" }).includes("CODE=403"), true, "cross-scheme http -> https Origin rejected");
    eq(callSameSite({ REQUEST_METHOD: "POST", HTTP_HOST: "example.com", HTTP_ORIGIN: "https://example.com" }).includes("CODE=403"), true, "cross-scheme https -> http Origin rejected");
    eq(callSameSite({ REQUEST_METHOD: "GET", HTTP_HOST: "127.0.0.1:8080", HTTP_SEC_FETCH_SITE: "same-site" }).includes("CODE=403"), true, "Sec-Fetch-Site: same-site rejected");
    eq(callSameSite({ REQUEST_METHOD: "POST", HTTP_HOST: "127.0.0.1:8080", HTTP_ORIGIN: "null" }).includes("CODE=403"), true, "Origin: null rejected");

    // Default ports 80/443 and matching non-default ports must be accepted.
    eq(callSameSite({ REQUEST_METHOD: "POST", HTTP_HOST: "example.com", HTTP_ORIGIN: "http://example.com:80", HTTP_SEC_FETCH_SITE: "same-origin" }).includes("ALLOWED"), true, "explicit :80 matches default HTTP port");
    eq(callSameSite({ REQUEST_METHOD: "POST", HTTP_HOST: "example.com:80", HTTP_ORIGIN: "http://example.com", HTTP_SEC_FETCH_SITE: "same-origin" }).includes("ALLOWED"), true, "HTTP_HOST :80 matches default HTTP Origin");
    eq(callSameSite({ REQUEST_METHOD: "POST", HTTPS: "on", HTTP_HOST: "example.com", HTTP_ORIGIN: "https://EXAMPLE.COM:443", HTTP_SEC_FETCH_SITE: "same-origin" }).includes("ALLOWED"), true, "explicit :443 matches default HTTPS port");
    eq(callSameSite({ REQUEST_METHOD: "POST", HTTP_HOST: "127.0.0.1:8080", HTTP_REFERER: "http://127.0.0.1:8080/experimental/web/?world=foyer", HTTP_SEC_FETCH_SITE: "same-origin" }).includes("ALLOWED"), true, "matching non-default port Referer accepted");

    // chat.php must reject preflight-free text/plain, form-urlencoded, and missing Content-Type, while allowing application/json.
    const tmp = mkdtempSync(join(tmpdir(), "crystalminer-php-bug29-"));
    try {
      const callChatCt = (ct) => {
        const srv = {
          REQUEST_METHOD: "POST",
          HTTP_HOST: "127.0.0.1:8080",
          HTTP_ORIGIN: "http://127.0.0.1:8080",
          HTTP_SEC_FETCH_SITE: "same-origin",
          REMOTE_ADDR: "127.0.0.1",
        };
        if (ct !== null) srv.CONTENT_TYPE = ct;
        const srvJson = JSON.stringify(JSON.stringify(srv));
        return runPhp(
          `register_shutdown_function(function(){ echo "\\nCODE=" . http_response_code(); }); $_SERVER = json_decode(${srvJson}, true); require ${JSON.stringify(apiChat)};`,
          {
            env: { CRYSTALMINER_CACHE_DIR: tmp, CRYSTALMINER_TUTOR_MODEL: "bad_spec" },
            input: JSON.stringify({ question: "What is a mirror?" }),
          },
        ).stdout;
      };
      eq(callChatCt("text/plain").includes("CODE=415"), true, "chat.php rejects text/plain POST with 415");
      eq(callChatCt("application/x-www-form-urlencoded").includes("CODE=415"), true, "chat.php rejects form-urlencoded POST with 415");
      eq(callChatCt(null).includes("CODE=415"), true, "chat.php rejects missing Content-Type POST with 415");
      eq(callChatCt("application/json; charset=utf-8").includes("CODE=503"), true, "chat.php accepts application/json; charset=utf-8 POST");
    } finally {
      rmSync(tmp, { recursive: true, force: true });
    }
  });

  run("[R2-PHP-1] chat.php rejects empty trimmed model (falling back to provider default), blocks control chars, and retains web addendum on small-context retry", () => {
    const apiChat = resolve(WEB + "/api/chat.php");
    const chatSrc = readFileSync(apiChat, "utf8");
    const providersBlock = chatSrc.match(/const PROVIDERS = \[[\s\S]*?\n\];/);
    const addendumBlock = chatSrc.match(/const WEB_PROMPT_ADDENDUM = "[^\n]*";/);
    const buildFnBlock = chatSrc.match(/function build_web_prompt[\s\S]*?\n\}/);
    const resolveFnBlock = chatSrc.match(/function resolve\(array \$config\): array \{[\s\S]*?\n\}/);
    eq(!!(providersBlock && addendumBlock && buildFnBlock && resolveFnBlock), true, "chat.php defines PROVIDERS, WEB_PROMPT_ADDENDUM, build_web_prompt, and resolve");

    const phpOut = JSON.parse(runPhp(`
      function setting(array $c, string $k): string { return (string) ($c[$k] ?? ''); }
      ${providersBlock[0]}
      ${addendumBlock[0]}
      ${buildFnBlock[0]}
      ${resolveFnBlock[0]}
      $longBase = str_repeat('A', 22000);
      echo json_encode([
        'deepseek_spaces' => resolve(['model' => 'deepseek/   ', 'api_key' => 'sk-ds', 'base_url' => '']),
        'deepseek_empty' => resolve(['model' => 'deepseek/', 'api_key' => 'sk-ds', 'base_url' => '']),
        'anthropic_spaces' => resolve(['model' => 'anthropic/   ', 'api_key' => 'sk-ant', 'base_url' => '']),
        'llamacpp_spaces' => resolve(['model' => 'llamacpp/   ', 'api_key' => '', 'base_url' => '']),
        'openai_spaces' => resolve(['model' => 'openai/   ', 'api_key' => 'sk-oai', 'base_url' => '']),
        'ctrl_model' => resolve(['model' => "openai/gpt-4o\\x01mini", 'api_key' => 'sk-oai', 'base_url' => '']),
        'ctrl_key' => resolve(['model' => 'openai/gpt-4o', 'api_key' => "sk-oai\\r\\nX-Injected: 1", 'base_url' => '']),
        'ctrl_anth_key' => resolve(['model' => 'anthropic/claude-opus-5-5', 'api_key' => "sk-ant\\r\\nX-Injected: 1", 'base_url' => '']),
        'full_prompt' => build_web_prompt('BASE_PROMPT'),
        'retry_prompt' => build_web_prompt($longBase, 8000),
      ]);
    `).stdout);

    eq(phpOut.deepseek_spaces.model, "deepseek-flash", "deepseek/   falls back to provider default deepseek-flash");
    eq(phpOut.deepseek_empty.model, "deepseek-flash", "deepseek/ falls back to provider default deepseek-flash");
    eq(phpOut.anthropic_spaces.model, "claude-opus-5-5", "anthropic/   falls back to provider default claude-opus-5-5");
    eq(phpOut.llamacpp_spaces.model, "local", "llamacpp/   falls back to provider default local");
    eq(!!phpOut.openai_spaces.error, true, "openai/   without provider default model is rejected cleanly");
    eq(!!phpOut.ctrl_model.error, true, "control char in model rejected");
    eq(!!phpOut.ctrl_key.error, true, "CRLF control chars in OpenAI API key rejected");
    eq(!!phpOut.ctrl_anth_key.error, true, "control char in Anthropic API key rejected");

    eq(phpOut.full_prompt.startsWith("BASE_PROMPT") && phpOut.full_prompt.includes("THIS IS THE WEB VERSION"), true, "full prompt appends web rules");
    eq(phpOut.retry_prompt.startsWith("A".repeat(8000)) && phpOut.retry_prompt[8000] !== "A", true, "small-context retry truncates ONLY base prompt to 8000 chars");
    eq(phpOut.retry_prompt.includes("THIS IS THE WEB VERSION") && phpOut.retry_prompt.includes("/step") && phpOut.retry_prompt.includes("never suggest them"),
      true, "small-context retry ALWAYS retains THIS IS THE WEB VERSION addendum so /step and /quiz are never suggested");
  });
} else {
  skip("PHP API syntax and security suite", "php CLI not found on PATH");
}

// ------------------------------------------------------------------ Headless DOM + Three.js harness for browser entry modules

const THREE_STUB_SRC = `
export const SRGBColorSpace = "srgb", NearestFilter = 0, NearestMipmapLinearFilter = 1, LinearFilter = 2, RepeatWrapping = 3, FrontSide = 0, DoubleSide = 2;
export class Vector2 { constructor(x = 0, y = 0) { this.x = x; this.y = y; } set(x, y) { this.x = x; this.y = y; return this; } }
export class Vector3 {
  constructor(x = 0, y = 0, z = 0) { this.x = x; this.y = y; this.z = z; }
  set(x, y, z) { this.x = x; this.y = y; this.z = z; return this; }
  fromBufferAttribute(a, i) { this.x = a.array[i * 3]; this.y = a.array[i * 3 + 1]; this.z = a.array[i * 3 + 2]; return this; }
  clone() { return new Vector3(this.x, this.y, this.z); }
  normalize() { const l = Math.hypot(this.x, this.y, this.z) || 1; this.x /= l; this.y /= l; this.z /= l; return this; }
  multiplyScalar(s) { this.x *= s; this.y *= s; this.z *= s; return this; }
  lerp(v, t) { this.x += (v.x - this.x) * t; this.y += (v.y - this.y) * t; this.z += (v.z - this.z) * t; return this; }
}
export class Color { constructor() { this.r = 1; this.g = 1; this.b = 1; } set() { return this; } setScalar() { return this; } convertSRGBToLinear() { return this; } }
export class Fog {}
export class Matrix4 { makeTranslation() { return this; } makeRotationY() { return this; } setPosition() { return this; } }
export class BufferAttribute {
  constructor(arr, itemSize) { this.array = arr instanceof Float32Array ? arr : new Float32Array(arr); this.itemSize = itemSize; this.count = this.array.length / itemSize; }
  setXYZ(i, x, y, z) { this.array[i * 3] = x; this.array[i * 3 + 1] = y; this.array[i * 3 + 2] = z; }
}
export class Float32BufferAttribute extends BufferAttribute {}
export const stubStats = { raycasters: 0, geoDisposed: 0, matDisposed: 0, canvasTexDisposed: 0, loadedTexDisposed: 0, lastIntersectedMeshes: null };
export class BufferGeometry {
  constructor() { this.attributes = {}; this.groups = []; this.disposed = false; }
  setAttribute(k, a) { this.attributes[k] = a; }
  setIndex(i) { this.index = i; }
  addGroup(s, c, m) { this.groups.push({ start: s, count: c, materialIndex: m }); }
  setDrawRange() {}
  computeVertexNormals() {}
  dispose() { this.disposed = true; stubStats.geoDisposed++; }
}
export class BoxGeometry extends BufferGeometry { constructor() { super(); this.attributes.position = new Float32BufferAttribute(new Float32Array(72), 3); } }
export class PlaneGeometry extends BufferGeometry {}
export class EdgesGeometry extends BufferGeometry {}
export class Group {
  constructor() { this.children = []; this.position = new Vector3(); this.rotation = { x: 0, y: 0, z: 0 }; this.userData = {}; }
  add(...o) { this.children.push(...o); }
  remove(o) { const i = this.children.indexOf(o); if (i >= 0) this.children.splice(i, 1); }
  traverse(fn) { fn(this); for (const c of this.children) if (c && c.traverse) c.traverse(fn); }
}
export class Scene extends Group {}
export class Mesh extends Group { constructor(g, m) { super(); this.geometry = g; this.material = m || {}; } }
export class LineSegments extends Mesh {}
export class Points extends Mesh {}
export class InstancedMesh extends Mesh {
  constructor(g, m, cap = 16) { super(g, m); this.count = cap; this.instanceMatrix = { count: cap, needsUpdate: false }; }
  getMatrixAt() {} setMatrixAt() {} setColorAt() {} dispose() {}
}
class Mat { constructor(o = {}) { Object.assign(this, o); this.disposed = false; } clone() { return Object.assign(new this.constructor(), this); } dispose() { this.disposed = true; stubStats.matDisposed++; } }
export class MeshBasicMaterial extends Mat {}
export class MeshLambertMaterial extends Mat {}
export class LineBasicMaterial extends Mat {}
export class PointsMaterial extends Mat {}
export class ShaderMaterial extends Mat {}
export class CanvasTexture { constructor(c) { this.image = c; this.disposed = false; } clone() { return new CanvasTexture(this.image); } dispose() { this.disposed = true; stubStats.canvasTexDisposed++; } }
function mkTex(src) { return { image: { src }, repeat: new Vector2(1, 1), disposed: false, clone() { return mkTex(src); }, dispose() { this.disposed = true; stubStats.loadedTexDisposed++; } }; }
export class TextureLoader { load(src) { return mkTex(src); } }
export class PerspectiveCamera { constructor() { this.position = new Vector3(); this.projectionMatrix = { elements: new Float32Array(16) }; } updateProjectionMatrix() {} lookAt() {} }
export class HemisphereLight extends Group {}
export class DirectionalLight extends Group {}
export class WebGLRenderer { setPixelRatio() {} setSize() {} render() {} getDrawingBufferSize(v) { return v; } }
export class Raycaster {
  constructor(origin = new Vector3(), direction = new Vector3(), near = 0, far = Infinity) {
    stubStats.raycasters++;
    this.ray = { origin, direction };
    this.near = near;
    this.far = far;
    this.camera = null;
  }
  set(origin, direction) {
    this.ray.origin = origin;
    this.ray.direction = direction;
    return this;
  }
  intersectObjects(meshes) {
    stubStats.lastIntersectedMeshes = meshes;
    return [];
  }
}
`;

const THREE_STUB_URL = "data:text/javascript," + encodeURIComponent(THREE_STUB_SRC);
if (typeof Module.registerHooks === "function") {
  Module.registerHooks({
    resolve(s, c, next) { return s === "three" ? { url: THREE_STUB_URL, shortCircuit: true } : next(s, c); },
  });
} else {
  Module.register("data:text/javascript," + encodeURIComponent(
    `export async function resolve(s, c, next) { return s === "three" ? { url: ${JSON.stringify(THREE_STUB_URL)}, shortCircuit: true } : next(s, c); }`,
  ));
}

function makeMemoryStorage() {
  const map = new Map();
  return {
    map,
    getItem: (k) => (map.has(k) ? map.get(k) : null),
    setItem: (k, v) => map.set(k, String(v)),
    removeItem: (k) => map.delete(k),
    clear: () => map.clear(),
  };
}

const memLocalStorage = makeMemoryStorage();
const memSessionStorage = makeMemoryStorage();
Object.defineProperty(globalThis, "localStorage", { value: memLocalStorage, configurable: true, writable: true });
Object.defineProperty(globalThis, "sessionStorage", { value: memSessionStorage, configurable: true, writable: true });

class FakeDomNode {
  constructor(tag) {
    this.tag = tag;
    this.children = [];
    this.listeners = {};
    this.attrs = {};
    this.dataset = {};
    this.hidden = tag === "div";
    this.value = "";
    this.disabled = false;
    this.className = "";
    this._text = "";
    this.classList = {
      add: (c) => { if (!this.className.split(/\s+/).includes(c)) this.className = (this.className + " " + c).trim(); },
      remove: (c) => { this.className = this.className.split(/\s+/).filter((x) => x && x !== c).join(" "); },
    };
    this.width = 0;
    this.height = 0;
    this.scrollTop = 0;
    this.scrollHeight = 0;
    this._canvasDraws = [];
  }
  get textContent() {
    if (this._text) return this._text;
    return this.children.map((c) => (typeof c.text === "string" ? c.text : (c && c.textContent) || "")).join("");
  }
  set textContent(v) { this._text = String(v); this.children = []; }
  setAttribute(k, v) { this.attrs[k] = String(v); }
  addEventListener(ev, fn) { (this.listeners[ev] ||= []).push(fn); }
  dispatchEvent(ev) {
    let stopped = false;
    const wrapped = {
      preventDefault() {},
      ...ev,
      stopPropagation() { stopped = true; if (ev.stopPropagation) ev.stopPropagation(); },
    };
    for (const fn of this.listeners[ev.type] || []) fn(wrapped);
    if (!stopped && this.parent && this.parent.dispatchEvent) return this.parent.dispatchEvent(wrapped);
    if (!stopped && !this.parent && ev.bubbles !== false) {
      for (const fn of winListeners[ev.type] || []) fn(wrapped);
    }
    return !stopped;
  }
  click() { this.dispatchEvent({ type: "click", bubbles: false }); }
  focus() { globalThis.document.activeElement = this; }
  requestPointerLock() { globalThis.document.pointerLockElement = this; return Promise.resolve(); }
  append(...ns) {
    this._text = "";
    for (const n of ns) {
      if (n && typeof n === "object") n.parent = this;
      this.children.push(n);
    }
  }
  replaceChildren(...ns) { this.children = []; this._text = ""; this.append(...ns); }
  remove() {
    if (this.parent) {
      const i = this.parent.children.indexOf(this);
      if (i >= 0) this.parent.children.splice(i, 1);
      this.parent = null;
    }
  }
  getContext() {
    const self = this;
    return {
      globalAlpha: 1,
      lineWidth: 1,
      fillStyle: "",
      strokeStyle: "",
      clearRect() {},
      fillRect() {},
      strokeRect() {},
      beginPath() {},
      closePath() {},
      moveTo() {},
      lineTo() {},
      quadraticCurveTo() {},
      arc() {},
      fill() {},
      stroke() {},
      drawImage() {},
      measureText: (s) => ({ width: String(s).length * 18 }),
      fillText(str, x, y) { self._canvasDraws.push({ str: String(str), x, y }); },
    };
  }
  findAll(pred, out = []) {
    if (pred(this)) out.push(this);
    for (const c of this.children) if (c && c.findAll) c.findAll(pred, out);
    return out;
  }
}

const domById = new Map();
const getDomEl = (id) => {
  if (!domById.has(id)) {
    const n = new FakeDomNode(id === "view" ? "canvas" : "div");
    n.id = id;
    if (id === "start") n.hidden = true;
    domById.set(id, n);
  }
  return domById.get(id);
};
const actionButtons = ["guide", "quiz", "progress", "books", "prism", "hall", "symmetry", "lab"].map((act) => {
  const b = new FakeDomNode("button");
  b.dataset.action = act;
  return b;
});
const winListeners = {};
const docListeners = {};

globalThis.Node = FakeDomNode;
globalThis.Image = class { set src(_) { if (this.onload) this.onload(); } };
globalThis.location = { search: "" };
globalThis.devicePixelRatio = 1;
globalThis.innerWidth = 1280;
globalThis.innerHeight = 720;
globalThis.addEventListener = (ev, fn) => { (winListeners[ev] ||= []).push(fn); };
globalThis.dispatchWindowEvent = (ev) => { for (const fn of winListeners[ev.type] || []) fn({ preventDefault() {}, stopPropagation() {}, ...ev }); };
globalThis.requestAnimationFrame = () => 0;
const origSetInterval = globalThis.setInterval;
globalThis.setInterval = (fn, ms) => { const t = origSetInterval(fn, ms); if (t && t.unref) t.unref(); return t; };
const origSetTimeout = globalThis.setTimeout;
globalThis.setTimeout = (fn, ms) => { const t = origSetTimeout(fn, ms); if (t && t.unref) t.unref(); return t; };
globalThis.window = globalThis;
globalThis.document = {
  pointerLockElement: null,
  activeElement: null,
  body: new FakeDomNode("body"),
  createElement: (t) => new FakeDomNode(t),
  createTextNode: (s) => ({ text: String(s) }),
  getElementById: getDomEl,
  querySelectorAll: (sel) => (sel === "[data-action]" ? actionButtons : []),
  addEventListener: (ev, fn) => { (docListeners[ev] ||= []).push(fn); },
  exitPointerLock() { this.pointerLockElement = null; },
};
globalThis.fetch = async (url) => {
  if (url === "data/crystalminer.json") return { ok: true, status: 200, json: async () => data };
  if (url === "data/museum.json") return { ok: true, status: 200, json: async () => museum };
  return { ok: false, status: 503, json: async () => ({ live: false }) };
};

await import("../experimental/web/js/main.js");
const cmWeb = globalThis.window.crystalminer;

await runAsync("[BUG-15] placeBlocks places full symmetry orbit when a copy overlaps the player, lifts player clear, and keeps toast/predict/detect consistent", async () => {
  memLocalStorage.clear();
  cmWeb.lessons.progress.tier = 4;
  cmWeb.lessons.progress.guided.mirror_plaza = true;
  delete cmWeb.lessons.progress.predicted.mirror_plaza;
  cmWeb.lessons.save();

  cmWeb.go("mirror_plaza");
  const canvas = getDomEl("view");
  const panel = getDomEl("panel");
  const toast = getDomEl("toast");

  // Stand at [13, 1, 2] (1 block east of mirror_plaza's x = 12 mirror plane) and aim west at [11, 1, 2] (dist = 2 <= REACH = 7).
  cmWeb.player.place([13, 1, 2], Math.PI / 2);
  cmWeb.player.pitch = Math.atan2(0.5 - cmWeb.player.eye()[1], 2);
  globalThis.document.pointerLockElement = canvas;
  canvas.dispatchEvent({ type: "mousedown", button: 2, bubbles: false });

  // First block in mirror_plaza opens ui.predict modal; enter 2 (the true orbit size) and submit.
  eq(panel.hidden, false, "predict modal opened on first placement");
  const input = panel.findAll((n) => n.tag === "input")[0];
  eq(!!input, true, "predict input rendered");
  input.value = "2";
  input.dispatchEvent({ type: "keydown", key: "Enter" });

  // Both [11, 1, 2] and its mirror twin [13, 1, 2] must be placed, and the player lifted clear of [13, 1, 2].
  eq(cmWeb.voxels.get(11, 1, 2), "red", "placed block at [11, 1, 2]");
  eq(cmWeb.voxels.get(13, 1, 2), "red", "mirror twin placed at [13, 1, 2] despite player standing there");
  eq(toast.textContent, "You predicted 2: exactly right!", "ui.predict agrees with placed count");
  eq(cmWeb.player.occupies(13, 1, 2), false, "player lifted clear of newly placed mirror twin");
  eq(cmWeb.player.blocked(cmWeb.player.pos, cmWeb.voxels), false, "lifted player position is collision-free");

  // Place a second block from the lifted position onto [11, 2, 2] (twin [13, 2, 2] again overlaps lifted player): toast must say 2 blocks, never false "1 block: it lies on every symmetry element."
  cmWeb.player.yaw = Math.PI / 2;
  cmWeb.player.pitch = Math.atan2(1.5 - cmWeb.player.eye()[1], 2);
  globalThis.document.pointerLockElement = canvas;
  canvas.dispatchEvent({ type: "mousedown", button: 2, bubbles: false });

  eq(cmWeb.voxels.get(11, 2, 2), "red", "second block placed at [11, 2, 2]");
  eq(cmWeb.voxels.get(13, 2, 2), "red", "second mirror twin placed at [13, 2, 2]");
  eq(toast.textContent, "2 blocks: yours and 1 copy.", "toast accurately reports 2 blocks, never false 1-block invariant claim");
  eq(cmWeb.player.occupies(13, 2, 2), false, "player lifted clear of second mirror twin");

  // Add [10, 1, 3] so the 3-block motif has no y-, z-, or diagonal mirror while keeping exact x = 12 mirror symmetry m.
  cmWeb.player.place([10, 1, 5], Math.PI);
  cmWeb.player.pitch = Math.atan2(0.5 - cmWeb.player.eye()[1], 2);
  globalThis.document.pointerLockElement = canvas;
  canvas.dispatchEvent({ type: "mousedown", button: 2, bubbles: false });
  eq(cmWeb.voxels.get(10, 1, 3), "red", "third block placed at [10, 1, 3]");
  eq(cmWeb.voxels.get(14, 1, 3), "red", "third mirror twin placed at [14, 1, 3]");

  // Press X (whatSymmetry): detected symmetry must be exact m (monoclinic, 2 operations), never broken symmetry 1.
  globalThis.dispatchWindowEvent({ type: "keydown", key: "x", code: "KeyX" });
  eq(toast.textContent.includes("point symmetry m (monoclinic, 2 operations)"), true, "whatSymmetry detects unbroken symmetry m: " + toast.textContent);
});

await runAsync("[BUG-16] pending storeTimer flushes on world switch/reload and pagehide, and showQuiz 1800 ms timer never hijacks unrelated UI panels", async () => {
  cmWeb.go("foyer");
  memLocalStorage.clear();
  cmWeb.lessons.progress.tier = 4;
  cmWeb.lessons.progress.guided.mirror_plaza = true;
  cmWeb.lessons.progress.predicted.mirror_plaza = true;
  cmWeb.lessons.save();

  const canvas = getDomEl("view");
  const panel = getDomEl("panel");
  const chatEl = getDomEl("chat");

  // Part 1a: Place blocks in mirror_plaza (scheduling 400 ms storeTimer), then immediately reload mirror_plaza (< 400 ms).
  cmWeb.go("mirror_plaza");
  cmWeb.player.place([10, 1, 5], Math.PI);
  cmWeb.player.pitch = Math.atan2(0.5 - cmWeb.player.eye()[1], 2);
  globalThis.document.pointerLockElement = canvas;
  canvas.dispatchEvent({ type: "mousedown", button: 2, bubbles: false });
  eq(cmWeb.voxels.get(10, 1, 3), "red", "block placed in live world before reload");

  // Immediate world reload within < 400 ms must flush storeTimer before loadBuild reads localStorage.
  cmWeb.go("mirror_plaza");
  eq(cmWeb.voxels.get(10, 1, 3), "red", "immediate world reload keeps newly placed block synchronized with localStorage");
  eq(cmWeb.voxels.get(14, 1, 3), "red", "immediate world reload keeps symmetric twin synchronized with localStorage");

  // Part 1b: Place a second block and trigger pagehide before 400 ms expires; localStorage must be flushed immediately.
  cmWeb.player.place([9, 1, 5], Math.PI);
  cmWeb.player.pitch = Math.atan2(0.5 - cmWeb.player.eye()[1], 2);
  globalThis.document.pointerLockElement = canvas;
  canvas.dispatchEvent({ type: "mousedown", button: 2, bubbles: false });
  eq(cmWeb.voxels.get(9, 1, 3), "red", "second block placed before pagehide");
  globalThis.dispatchWindowEvent({ type: "pagehide" });
  const savedOnUnload = JSON.parse(memLocalStorage.getItem("crystalminer:build:mirror_plaza") || "[]");
  eq(savedOnUnload.length, 4, "pagehide flushes pending 400 ms storeTimer synchronously to localStorage");

  // Part 2: Answer a Symmetry Gate quiz item rightly (starting the 1800 ms advance timer), then immediately switch to Progress (I) and Chat (P).
  cmWeb.lessons.progress.tier = 0;
  cmWeb.lessons.progress.answered = {};
  cmWeb.lessons.progress.guided.symmetry_gate = true;
  cmWeb.lessons.save();
  cmWeb.go("symmetry_gate");

  globalThis.dispatchWindowEvent({ type: "keydown", key: "q", code: "KeyQ" });
  const h2Text = () => (panel.findAll((n) => n.tag === "h2")[0]?.textContent || "");
  eq(h2Text(), "Symmetry Gate: quiz", "quiz modal opened");

  const firstQ = cmWeb.lessons.open(cmWeb.data.gate)[0];
  const optButtons = panel.findAll((n) => n.className === "options")[0].children;
  optButtons[firstQ.answer].click();

  // Immediately dismiss quiz with Esc and open Progress board (KeyI) within 50 ms.
  globalThis.dispatchWindowEvent({ type: "keydown", key: "Escape", code: "Escape" });
  globalThis.dispatchWindowEvent({ type: "keydown", key: "i", code: "KeyI" });
  eq(h2Text(), "Your progress", "Progress board opened after dismissing quiz");

  // Wait past 1800 ms: the cancelled quiz timer must NOT overwrite the Progress board.
  await new Promise((r) => origSetTimeout(r, 1900));
  eq(panel.hidden, false, "Progress board remains open after 1900 ms");
  eq(h2Text(), "Your progress", "uncancelled quiz timer did not hijack Progress board");
  eq(chatEl.hidden, true, "chat remained closed");
});

await runAsync("[BUG-30] pressing Escape inside ui.predict auto-focused input dismisses the modal cleanly", async () => {
  cmWeb.go("foyer");
  memLocalStorage.clear();
  cmWeb.lessons.progress.tier = 4;
  cmWeb.lessons.progress.guided.mirror_plaza = true;
  delete cmWeb.lessons.progress.predicted.mirror_plaza;
  cmWeb.lessons.save();

  cmWeb.go("mirror_plaza");
  const canvas = getDomEl("view");
  const panel = getDomEl("panel");

  cmWeb.player.place([10, 1, 5], Math.PI);
  cmWeb.player.pitch = Math.atan2(0.5 - cmWeb.player.eye()[1], 2);
  globalThis.document.pointerLockElement = canvas;
  canvas.dispatchEvent({ type: "mousedown", button: 2, bubbles: false });

  eq(panel.hidden, false, "predict modal opened");
  await new Promise((r) => origSetTimeout(r, 60));
  const input = panel.findAll((n) => n.tag === "input")[0];
  eq(globalThis.document.activeElement, input, "predict input auto-focused after 50 ms");

  // Dispatch Escape directly on the focused <input>: must dismiss the modal and run onDismiss placement.
  input.dispatchEvent({ type: "keydown", key: "Escape", code: "Escape" });
  eq(panel.hidden, true, "Escape on focused predict input closes modal");
  eq(cmWeb.voxels.get(10, 1, 3), "red", "dismissing predict modal places pending block");
  eq(cmWeb.voxels.get(14, 1, 3), "red", "dismissing predict modal places symmetric copy");
});

const { Billboard } = await import("../experimental/web/js/text.js");
run("[BUG-31] Billboard.draw enforces maxLines and bottom-margin room() across newline splits and draws W.more on overflow", () => {
  const bb = new Billboard(data.tutor.board, 12, 7);
  bb.canvas._canvasDraws.length = 0;
  const longAnswer = Array.from({ length: 14 }, (_, i) => `Para_${i + 1}`).join("\n\n");
  bb.set({ mode: "answer", q: "Single line question", a: longAnswer });

  const draws = bb.canvas._canvasDraws;
  const moreStr = data.tutor.board.more;
  const bodyOverflows = draws.filter((d) => d.str !== moreStr && d.y >= bb.canvas.height - 60);
  eq(bodyOverflows.length, 0, "no body lines drawn into or below bottom margin (y >= 836)");
  eq(draws.some((d) => d.str === moreStr), true, "W.more truncation footer drawn when multi-paragraph answer overflows");

  // Multi-newline question s.q must also stop at maxLines = 3 without drawing line 4 or 5.
  bb.canvas._canvasDraws.length = 0;
  bb.set({ mode: "answer", q: "Q_line1\nQ_line2\nQ_line3\nQ_line4\nQ_line5", a: "Short answer.\n" });
  const qDraws = bb.canvas._canvasDraws.map((d) => d.str);
  eq(qDraws.includes("Q_line3"), true, "3rd question line drawn");
  eq(qDraws.includes("Q_line4"), false, "4th question line suppressed by maxLines = 3");
  eq(qDraws.includes(moreStr), false, "short answer with trailing newline does not falsely trigger W.more");
});

run("[BUG-32] Museum.updateNpcs prevents wandering visitors from clipping into benches, posts, and walls while allowing carpets", () => {
  cmWeb.go("foyer");
  const npcsById = new Map(cmWeb.museum.npcs.map((n) => [n.id, n]));
  const boxCollides = (nx, footY, nz) => {
    const box = [nx - 0.3, footY, nz - 0.3, nx + 0.3, footY + 1.8, nz + 0.3];
    for (let x = Math.floor(box[0] + 0.5); x <= Math.ceil(box[3] - 0.5); x++) {
      if (box[0] >= x + 0.5 || box[3] <= x - 0.5) continue;
      for (let y = Math.floor(box[1] + 0.5); y <= Math.ceil(box[4] - 0.5); y++) {
        if (box[1] >= y + 0.5 || box[4] <= y - 0.5) continue;
        for (let z = Math.floor(box[2] + 0.5); z <= Math.ceil(box[5] - 0.5); z++) {
          if (box[2] >= z + 0.5 || box[5] <= z - 0.5) continue;
          if (cmWeb.voxels.collides(x, y, z, box)) return `${cmWeb.voxels.get(x, y, z)}@(${x},${y},${z})`;
        }
      }
    }
    return null;
  };

  const cases = [
    ["visitor_1", [-9, -45]],   // crystalminer:bench at (-8, 1, -45) and (-9, 1, -45)
    ["visitor_5", [-30, -13]],  // crystalminer:post at (-30, 1, -13)
    ["visitor_6", [30, -13]],   // crystalminer:post at (30, 1, -13)
    ["visitor_8", [38, 10]],    // crystalminer:stone_brick wall at (38, 1, 10)
  ];

  for (const [id, obstacleTarget] of cases) {
    const v = npcsById.get(id);
    eq(!!v, true, "found " + id);
    for (const voxArg of [cmWeb.voxels, undefined]) {
      v.mesh.position.set(v.home[0], v.home[1] - 0.5 + 1, -v.home[2]);
      v.target = obstacleTarget.slice();
      v.until = 1e9;
      for (let tick = 1; tick <= 160; tick++) {
        cmWeb.museum.updateNpcs(0.05, tick * 50, voxArg);
        const hit = boxCollides(v.mesh.position.x, v.home[1] - 0.5, -v.mesh.position.z);
        eq(hit, null, id + " must never clip into solid obstacle (hit " + hit + ")");
      }
    }
  }

  // visitor_7 in Gallery 3 must still walk freely across floor carpets.
  const v7 = npcsById.get("visitor_7");
  v7.mesh.position.set(v7.home[0], v7.home[1] - 0.5 + 1, -v7.home[2]);
  v7.target = [v7.home[0] + 2, v7.home[2]];
  v7.until = 1e9;
  for (let tick = 1; tick <= 40; tick++) cmWeb.museum.updateNpcs(0.05, tick * 50, cmWeb.voxels);
  eq(v7.mesh.position.x > v7.home[0] + 0.8, true, "visitor_7 walks freely across carpet tiles");
});

await runAsync("[R2-12] showQuiz 1800 ms timer in Workshop auto-closes and shows Tier-1 unlock toast on Tier-0 Q5 while cancelling on area exit", async () => {
  memLocalStorage.clear();
  const panel = getDomEl("panel");
  const toast = getDomEl("toast");
  const tier0Qs = cmWeb.lessons.questionsForTier(0);
  const q5 = tier0Qs.find((q) => !q.display);
  eq(!!q5, true, "located display-less Tier-0 Symmetry Gate question");

  // Part A: Answer Q5 inside the Workshop (tryit_pad) after Q1..Q4 are done -> must auto-close and toast Tier 1 unlock after 1800 ms.
  cmWeb.lessons.progress.tier = 0;
  cmWeb.lessons.progress.answered = {};
  for (const q of tier0Qs) if (q.id !== q5.id) cmWeb.lessons.progress.answered[q.id] = true;
  cmWeb.lessons.progress.guided.tryit_pad = true;
  cmWeb.lessons.progress.guided.symmetry_gate = true;
  cmWeb.lessons.save();

  cmWeb.go("tryit_pad");
  toast.textContent = "";
  globalThis.dispatchWindowEvent({ type: "keydown", key: "q", code: "KeyQ" });
  const h2Text = () => (panel.findAll((n) => n.tag === "h2")[0]?.textContent || "");
  eq(panel.hidden, false, "Symmetry Gate quiz opened inside Workshop");
  eq(h2Text(), "Symmetry Gate: quiz", "quiz modal title in Workshop");

  const optButtons = panel.findAll((n) => n.className === "options")[0].children;
  optButtons[q5.answer].click();
  eq(cmWeb.lessons.progress.tier, 1, "Tier 1 unlocked immediately on answering Q5");

  await new Promise((r) => origSetTimeout(r, 1900));
  eq(panel.hidden, true, "Workshop Tier-0 Q5 quiz modal auto-closed after 1800 ms");
  eq(toast.textContent.includes("Tier 1 unlocked:"), true, "Tier 1 unlock toast displayed in Workshop: " + toast.textContent);

  // Part B: Leaving the Workshop via go("foyer") and opening another modal cancels the timer cleanly.
  cmWeb.lessons.progress.tier = 0;
  cmWeb.lessons.progress.answered = {};
  for (const q of tier0Qs) if (q.id !== q5.id) cmWeb.lessons.progress.answered[q.id] = true;
  cmWeb.lessons.save();

  cmWeb.go("tryit_pad");
  globalThis.dispatchWindowEvent({ type: "keydown", key: "q", code: "KeyQ" });
  const optButtons2 = panel.findAll((n) => n.className === "options")[0].children;
  optButtons2[q5.answer].click();

  cmWeb.go("foyer");
  toast.textContent = "STAYED_IN_FOYER";
  globalThis.dispatchWindowEvent({ type: "keydown", key: "Escape", code: "Escape" });
  globalThis.dispatchWindowEvent({ type: "keydown", key: "i", code: "KeyI" });
  eq(h2Text(), "Your progress", "Progress board opened in Foyer");

  await new Promise((r) => origSetTimeout(r, 1900));
  eq(panel.hidden, false, "Progress board stays open after 1900 ms when player left Workshop");
  eq(h2Text(), "Your progress", "cancelled Workshop quiz timer did not hijack Progress board");
  eq(toast.textContent, "STAYED_IN_FOYER", "cancelled Workshop quiz timer did not overwrite toast after leaving Workshop");

  // Part C: Moving physically out of Workshop into Foyer while the modal remains open also cancels auto-close/toast.
  cmWeb.lessons.progress.tier = 0;
  cmWeb.lessons.progress.answered = {};
  for (const q of tier0Qs) if (q.id !== q5.id) cmWeb.lessons.progress.answered[q.id] = true;
  cmWeb.lessons.save();

  globalThis.dispatchWindowEvent({ type: "keydown", key: "Escape", code: "Escape" });
  cmWeb.go("tryit_pad");
  globalThis.dispatchWindowEvent({ type: "keydown", key: "q", code: "KeyQ" });
  const optButtons3 = panel.findAll((n) => n.className === "options")[0].children;
  optButtons3[q5.answer].click();
  toast.textContent = "MOVED_TO_FOYER";
  cmWeb.player.place([0, 1, -44], 0);

  await new Promise((r) => origSetTimeout(r, 1900));
  eq(toast.textContent, "MOVED_TO_FOYER", "moving out of Workshop cancels stale Tier-1 unlock toast");
  globalThis.dispatchWindowEvent({ type: "keydown", key: "Escape", code: "Escape" });
});

run("[R2-13] Try-it Pad lever() lifts a flying player out of newly placed undiggable COPY blocks", () => {
  memLocalStorage.clear();
  cmWeb.lessons.progress.guided.tryit_pad = true;
  cmWeb.lessons.save();
  cmWeb.go("tryit_pad");

  const canvas = getDomEl("view");
  const panel = getDomEl("panel");
  const B = cmWeb.dump.pad.build;
  const R = cmWeb.dump.pad.result;
  const levM = cmWeb.dump.pad.levers.find((l) => l.letter === "M");
  eq(!!levM, true, "located Try-it Pad Lever M");

  // 1. Place a block inside YOUR SHAPE at [B.x + 2, B.y, B.z + 2] via mid-air right-click (3 steps ahead).
  cmWeb.player.flying = true;
  cmWeb.player.pos = [B.x + 2, B.y - 1.6, B.z + 5];
  cmWeb.player.yaw = Math.PI;
  cmWeb.player.pitch = 0;
  globalThis.document.pointerLockElement = canvas;
  canvas.dispatchEvent({ type: "mousedown", button: 2, bubbles: false });
  eq(cmWeb.voxels.get(B.x + 2, B.y, B.z + 2), "red", "seed block placed in YOUR SHAPE");

  // 2. Fly inside PAD_RESULT directly at the destination cell [R.x + 2, R.y, R.z + 2], aim at Lever M, and punch it.
  const copyPos = [R.x + 2, R.y, R.z + 2];
  cmWeb.player.place(copyPos, 0);
  cmWeb.player.flying = true;
  eq(cmWeb.player.occupies(...copyPos), true, "flying player initially occupies PAD_RESULT destination cell");

  const [ex, ey, ez] = cmWeb.player.eye();
  const dx = levM.x - ex, dy = 1 - ey, dz = levM.z - ez;
  cmWeb.player.yaw = Math.atan2(-dx, dz);
  cmWeb.player.pitch = Math.atan2(dy, Math.hypot(dx, dz));
  globalThis.document.pointerLockElement = canvas;
  canvas.dispatchEvent({ type: "mousedown", button: 0, bubbles: false });

  eq(panel.hidden, false, "Lever M prediction dialog opened from inside PAD_RESULT");
  const yesBtn = panel.findAll((n) => n.tag === "button" && n.textContent.includes("Yes"))[0];
  eq(!!yesBtn, true, "found Lever M prediction button");
  yesBtn.click();

  // 3. COPY block is placed AND the flying player is lifted completely clear of solid collision.
  eq(cmWeb.voxels.get(...copyPos), "red", "COPY block placed at destination cell");
  eq(cmWeb.player.occupies(...copyPos), false, "flying player lifted out of undiggable COPY block");
  eq(cmWeb.player.blocked(cmWeb.player.pos, cmWeb.voxels), false, "lifted flying player is not blocked inside PAD_RESULT");
});

run("[R3] Player rests stably on partial-height nodeboxes without bouncing and climbs 0.5-block slabs", () => {
  const benchVoxels = {
    blocks: new Map([["0,1,0", "bench"]]),
    param2Of: () => 0,
    shape: (k) => (k === "bench" ? [[-0.5, -0.5, -0.5, 0.5, 0.06, 0.5]] : "full"),
    collides(x, y, z, box) {
      const k = this.blocks.get(x + "," + y + "," + z);
      if (!k) return y <= 0;
      for (const b of this.shape(k)) {
        if (box[0] < x + b[3] && box[3] > x + b[0] && box[1] < y + b[4] && box[4] > y + b[1] && box[2] < z + b[5] && box[5] > z + b[2]) return true;
      }
      return false;
    },
  };
  const p = new Player();
  p.pos = [0, 1.3, 0];
  p.vel = [0, 0, 0];
  for (let i = 0; i < 40; i++) p.update(1 / 60, {}, benchVoxels);
  eq(Math.abs(p.pos[1] - 1.06) < 1e-6, true, "player rests exactly on bench top 1.06 (got " + p.pos[1] + ")");
  eq(p.onGround, true, "player is grounded on bench");
  const settledY = p.pos[1];
  for (let i = 0; i < 20; i++) p.update(1 / 60, {}, benchVoxels);
  eq(p.pos[1], settledY, "no bounce loop on partial-height bench");

  // Half-block slab deck (z = 2..4, top = 1.0) climbed from standard floor pos[1] = 0.5.
  const slabVoxels = {
    blocks: new Map([["0,1,2", "slab"], ["0,1,3", "slab"], ["0,1,4", "slab"]]),
    param2Of: () => 0,
    shape: (k) => (k === "slab" ? [[-0.5, -0.5, -0.5, 0.5, 0.0, 0.5]] : "full"),
    collides(x, y, z, box) {
      const k = this.blocks.get(x + "," + y + "," + z);
      if (!k) return y <= 0;
      for (const b of this.shape(k)) {
        if (box[0] < x + b[3] && box[3] > x + b[0] && box[1] < y + b[4] && box[4] > y + b[1] && box[2] < z + b[5] && box[5] > z + b[2]) return true;
      }
      return false;
    },
  };
  const p2 = new Player();
  p2.place([0, 1, 0], 0);
  p2.onGroundBefore = true;
  for (let i = 0; i < 45; i++) p2.update(1 / 60, { KeyW: true }, slabVoxels);
  eq(Math.abs(p2.pos[1] - 1.0) < 1e-6 && p2.pos[2] > 2.0, true, "player climbs 0.5-block slab cleanly (pos=" + p2.pos.join(",") + ")");
});

run("[R3] hologram_logic.thin terminates when atoms > cap and Lessons.reset persists cleared discoveries", () => {
  const pts = Array.from({ length: 8 }, (_, i) => ({ x: i, y: 0, z: 0, kind: "atoms", element: "C" }));
  eq(HL.thin(pts, 2).length, 8, "HL.thin terminates cleanly when atoms > cap");

  const mem = new Map();
  const prevWin = globalThis.window;
  globalThis.window = {
    localStorage: {
      getItem: (k) => (mem.has(k) ? mem.get(k) : null),
      setItem: (k, v) => mem.set(k, String(v)),
    },
  };
  try {
    const l = new Lessons(data);
    l.progress.discoveries = { copper: true };
    l.save();
    l.reset();
    const l2 = new Lessons(data);
    eq(Object.keys(l2.progress.discoveries || {}).length, 0, "Lessons.reset persists empty discoveries");
  } finally {
    globalThis.window = prevWin;
  }
});

run("[R3] PHP mp.php array-param safety, cache eviction of mp_*.php, and chat.php control-char trim order", () => {
  const tmpDir = mkdtempSync(join(tmpdir(), "cm_php_r3_"));
  try {
    // 1. mp.php?element[]=Ti returns HTTP 400 JSON with zero PHP warnings on stderr.
    const cfg = join(tmpDir, "crystalminer-config.php");
    writeFileSync(cfg, "<?php return ['live_exhibits' => true, 'mp_api_key' => 'test-key'];\n");
    const envMp = Object.assign({}, process.env, { CRYSTALMINER_CACHE_DIR: tmpDir });
    const phpCheck = `
      $_SERVER['REQUEST_METHOD'] = 'GET';
      $_SERVER['HTTP_HOST'] = '127.0.0.1';
      $_SERVER['HTTP_SEC_FETCH_SITE'] = 'same-origin';
      $_GET['element'] = ['Ti'];
      require '${resolve(WEB, "api/mp.php")}';
    `;
    const r1 = spawnSync("php", ["-d", "error_reporting=E_ALL", "-d", "display_errors=1", "-r", phpCheck], {
      env: Object.assign({}, envMp, { MP_API: "test-key" }),
      encoding: "utf8",
    });
    eq(r1.stderr.includes("Array to string conversion"), false, "mp.php emits zero array-to-string warnings");
    const j1 = JSON.parse(r1.stdout);
    eq(typeof j1.error === "string" && j1.error.includes("element"), true, "mp.php rejects array element param with JSON error");

    // 2. maybe_cleanup_counters() evicts expired mp_<sha256>.php cache files (>31 days old).
    const oldCache = join(tmpDir, "mp_" + "a".repeat(64) + ".php");
    const freshCache = join(tmpDir, "mp_" + "b".repeat(64) + ".php");
    writeFileSync(oldCache, "<?php exit; ?>\n{}");
    writeFileSync(freshCache, "<?php exit; ?>\n{}");
    const oldTime = Math.floor(Date.now() / 1000) - 35 * 86400;
    utimesSync(oldCache, oldTime, oldTime);
    const cleanScript = `
      require '${resolve(WEB, "api/common.php")}';
      maybe_cleanup_counters('${tmpDir}', true);
    `;
    execFileSync("php", ["-r", cleanScript], { encoding: "utf8" });
    eq(existsSync(oldCache), false, "expired mp_*.php cache file evicted");
    eq(existsSync(freshCache), true, "fresh mp_*.php cache file retained");

    // 3. chat.php rejects whitespace wrapped in control characters (trims after stripping control chars).
    const chatScript = `
      $_SERVER['REQUEST_METHOD'] = 'POST';
      $_SERVER['HTTP_HOST'] = '127.0.0.1';
      $_SERVER['HTTP_ORIGIN'] = 'http://127.0.0.1';
      $_SERVER['HTTP_SEC_FETCH_SITE'] = 'same-origin';
      $_SERVER['CONTENT_TYPE'] = 'application/json';
      require '${resolve(WEB, "api/chat.php")}';
    `;
    const r3 = spawnSync("php", ["-r", chatScript], {
      input: JSON.stringify({ question: "\x01   \x01" }),
      encoding: "utf8",
    });
    const j3 = JSON.parse(r3.stdout);
    eq(j3.error, "Ask a question first.", "chat.php trims after stripping control chars");
  } finally {
    rmSync(tmpDir, { recursive: true, force: true });
  }
});

const { Museum } = await import("../experimental/web/js/museum.js");
const { stubStats } = await import("three");

run("[STAGE2-1] offline fallbackFor distributes 2x each of MgMn4O8-0, SrTiO3, and CaTiO3 across Rooms 1-6 and cycles all 3 on single-room refresh", () => {
  // 1. Single-room refresh on Room 1 when Rooms 2-6 are empty visits all 3 baked structures (including CaTiO3).
  memLocalStorage.clear();
  const mSingle = new Museum(museum, data);
  const r1 = museum.exhibit_rooms[0];
  const singleSeq = [];
  for (let k = 0; k < 4; k++) {
    mSingle.startLoad(r1);
    const s = mSingle.fallbackFor(r1);
    mSingle.showExhibit(r1, s);
    singleSeq.push(s.name);
  }
  eq(singleSeq.join(" -> "), "MgMn4O8-0 -> SrTiO3 -> CaTiO3 -> MgMn4O8-0", "single-room offline refresh cycles through all 3 baked structures");

  // 2. Filling all 6 rooms offline produces 2x MgMn4O8-0, 2x SrTiO3, and 2x CaTiO3.
  memLocalStorage.clear();
  const mAll = new Museum(museum, data);
  const counts = {};
  for (const r of museum.exhibit_rooms) {
    mAll.startLoad(r);
    const s = mAll.fallbackFor(r);
    mAll.showExhibit(r, s);
    counts[s.name] = (counts[s.name] || 0) + 1;
  }
  eq(counts["MgMn4O8-0"], 2, "2 rooms show MgMn4O8-0");
  eq(counts.SrTiO3, 2, "2 rooms show SrTiO3");
  eq(counts.CaTiO3, 2, "2 rooms show CaTiO3");

  // 3. Refreshing Room 1 repeatedly after all 6 rooms are filled also visits all 3 baked structures.
  const fullSeq = [];
  for (let k = 0; k < 3; k++) {
    mAll.startLoad(r1);
    const s = mAll.fallbackFor(r1);
    mAll.showExhibit(r1, s);
    fullSeq.push(s.name);
  }
  eq(new Set(fullSeq).size, 3, "single-room refresh in a full 6-room museum visits all 3 baked crystals: " + fullSeq.join(", "));
  eq(fullSeq.includes("CaTiO3"), true, "CaTiO3 reached on single-room refresh in a full museum");
});

run("[STAGE2-2] Free Lab gates KeyL on Tier 4, disposes markers on symmetry switch, disposes world ground/sign textures on exit, and reuses Raycaster", () => {
  memLocalStorage.clear();
  const panel = getDomEl("panel");
  const toast = getDomEl("toast");
  const canvas = getDomEl("view");

  // 1. Free Lab KeyL is locked below Tier 4.
  cmWeb.lessons.progress.guided.free_lab = true;
  for (const lockedTier of [0, 1, 2, 3]) {
    cmWeb.lessons.progress.tier = lockedTier;
    cmWeb.lessons.save();
    cmWeb.go("free_lab");
    toast.textContent = "";
    globalThis.dispatchWindowEvent({ type: "keydown", key: "l", code: "KeyL" });
    eq(panel.hidden, true, "Free Lab modal blocked at tier " + lockedTier);
    eq(toast.textContent, "The Free Lab opens at tier 4.", "Tier-4 lock toast shown at tier " + lockedTier);
  }

  // 2. At Tier 4, KeyL opens Free Lab and switching symmetry disposes old marker geometries, materials, and badge CanvasTextures.
  cmWeb.lessons.progress.tier = 4;
  cmWeb.lessons.progress.freeSymbol = "1";
  cmWeb.lessons.save();
  cmWeb.go("free_lab");
  globalThis.dispatchWindowEvent({ type: "keydown", key: "l", code: "KeyL" });
  eq(panel.hidden, false, "Free Lab modal opens at Tier 4");
  const pickBtn = panel.findAll((n) => n.tag === "button" && n.textContent === "4mm")[0];
  eq(!!pickBtn, true, "located 4mm symmetry button in Free Lab");
  pickBtn.click();
  eq(panel.hidden, true, "selecting symmetry closes Free Lab modal");
  const activeMarkerCount = cmWeb.place.markers.children.length;
  const activeBadgeCount = cmWeb.place.markers.children.filter((c) => c.userData && c.userData.ownedMap).length;
  eq(activeMarkerCount > 0 && activeBadgeCount > 0, true, "4mm builds populated marker points + owned badge CanvasTexture");

  const geoBefore = stubStats.geoDisposed, matBefore = stubStats.matDisposed, badgeTexBefore = stubStats.canvasTexDisposed;
  globalThis.dispatchWindowEvent({ type: "keydown", key: "l", code: "KeyL" });
  const pick2m = panel.findAll((n) => n.tag === "button" && n.textContent === "2/m")[0];
  eq(!!pick2m, true, "located 2/m symmetry button in Free Lab");
  pick2m.click();
  eq(stubStats.geoDisposed - geoBefore, activeMarkerCount, "previous Free Lab marker geometries disposed");
  eq(stubStats.matDisposed - matBefore, activeMarkerCount, "previous Free Lab marker materials disposed");
  eq(stubStats.canvasTexDisposed - badgeTexBefore, activeBadgeCount, "previous Free Lab marker badge CanvasTextures disposed");

  // 3. Exiting a symmetry world disposes both sign CanvasTextures (text.js), active marker badge CanvasTextures, and the world ground.png texture (worlds.js).
  const exitBadges = cmWeb.place.markers.children.filter((c) => c.userData && c.userData.ownedMap).length;
  const canvasTexBefore = stubStats.canvasTexDisposed;
  const loadedTexBefore = stubStats.loadedTexDisposed;
  cmWeb.go("foyer");
  eq(stubStats.canvasTexDisposed - canvasTexBefore, 2 + exitBadges, "both world sign CanvasTextures and active marker badge CanvasTextures disposed on world exit");
  eq(stubStats.loadedTexDisposed - loadedTexBefore, 1, "world ground texture disposed on world exit");

  // 4. Repeated target() calls in the museum reuse one Raycaster and one cached clickableMeshes array.
  const raysBefore = stubStats.raycasters;
  stubStats.lastIntersectedMeshes = null;
  globalThis.document.pointerLockElement = canvas;
  canvas.dispatchEvent({ type: "mousedown", button: 0, bubbles: false });
  const firstMeshesRef = stubStats.lastIntersectedMeshes;
  eq(Array.isArray(firstMeshesRef) && firstMeshesRef.length > 0, true, "museum clickableMeshes populated");
  for (let i = 0; i < 10; i++) canvas.dispatchEvent({ type: "mousedown", button: 0, bubbles: false });
  eq(stubStats.raycasters, raysBefore, "zero new THREE.Raycaster allocations across repeated target() calls");
  eq(stubStats.lastIntersectedMeshes === firstMeshesRef, true, "cached clickableMeshes array reused across target() calls");
});

run("[STAGE2-4] Mystery Lab whatSymmetry() withholds detected symbol before solving mystery_lab.4.0, unlocks after, and clue hints target ion colour", () => {
  memLocalStorage.clear();
  const toast = getDomEl("toast");
  const canvas = getDomEl("view");
  const panel = getDomEl("panel");

  cmWeb.lessons.progress.tier = 4;
  cmWeb.lessons.progress.answered = {};
  cmWeb.lessons.progress.guided.mystery_lab = true;
  cmWeb.lessons.save();
  cmWeb.go("mystery_lab");

  // Place a general-position block in Mystery Lab at [13, 12, 11] (offset (3, 2, 1) from centre (10, 10, 10) inside floating region y = 2..22).
  cmWeb.player.flying = true;
  cmWeb.player.pos = [13, 12 - 1.6, 8];
  cmWeb.player.yaw = 0;
  cmWeb.player.pitch = 0;
  globalThis.document.pointerLockElement = canvas;
  canvas.dispatchEvent({ type: "mousedown", button: 2, bubbles: false });
  eq(cmWeb.voxels.get(13, 12, 11), "red", "asymmetric block placed in Mystery Lab");

  const builtEntries = [...cmWeb.voxels.blocks.entries()].filter(([, v]) => v === "red");
  eq(builtEntries.length, 8, "8-block general orbit generated in Mystery Lab");
  const trueSym = detect(new Map(builtEntries), data.detect).entry.symbol;

  // Before mystery_lab.4.0 is answered, KeyX must withhold the symbol and operation count with zero spoiler leak.
  toast.textContent = "";
  globalThis.dispatchWindowEvent({ type: "keydown", key: "x", code: "KeyX" });
  eq(toast.textContent.includes("point symmetry"), false, "pre-solve KeyX withholds point symmetry readout");
  eq(toast.textContent.includes(trueSym), false, "pre-solve KeyX never leaks hidden symmetry symbol");
  eq(toast.textContent.includes("8 operations"), false, "pre-solve KeyX never leaks group order");
  eq(toast.textContent.includes("press Q"), true, "pre-solve KeyX nudges learner toward Q quiz deduction: " + toast.textContent);

  // After mystery_lab.4.0 is solved, KeyX unlocks full symmetry verification on the build.
  cmWeb.lessons.progress.answered["mystery_lab.4.0"] = true;
  cmWeb.lessons.save();
  toast.textContent = "";
  globalThis.dispatchWindowEvent({ type: "keydown", key: "x", code: "KeyX" });
  eq(toast.textContent.includes("Your build has point symmetry " + trueSym + " (tetragonal, 8 operations)."), true,
    "post-solve KeyX unlocks full symmetry readout: " + toast.textContent);

  // Gallery 3 clue wrong-answer feedback nudges matching the named ion's colour on the exhibit plaque before counting opposite-ion neighbours.
  cmWeb.go("foyer");
  const perovMeta = museum.meta.find((m) => m.exhibit === "perovskite");
  eq(!!perovMeta, true, "located Gallery 3 perovskite clue crystal");
  const [cx, cy, cz] = perovMeta.pos;
  cmWeb.player.pos = [cx, cy - 1.6, cz - 2];
  cmWeb.player.yaw = 0;
  cmWeb.player.pitch = 0;
  globalThis.document.pointerLockElement = canvas;
  canvas.dispatchEvent({ type: "mousedown", button: 0, bubbles: false });
  eq(panel.hidden, false, "Clue crystal modal opened");
  const wrongIdx = (data.museum.clues.perovskite.answer + 1) % data.museum.clues.perovskite.options.length;
  const optBtns = panel.findAll((n) => n.className === "options")[0].children;
  optBtns[wrongIdx].click();
  const statusNode = panel.findAll((n) => n.className === "status wrong")[0];
  eq(!!statusNode, true, "wrong clue answer displays .status.wrong hint");
  eq(statusNode.textContent.includes("exhibit plaque") && statusNode.textContent.includes("colour") && statusNode.textContent.includes("opposite ions"),
    true, "clue wrong-answer hint nudges plaque colour + opposite-ion neighbours: " + statusNode.textContent);
  globalThis.dispatchWindowEvent({ type: "keydown", key: "Escape", code: "Escape" });
});

run("[STAGE2-5] ui.predict shows warm inline validation feedback on empty or <= 0 input without closing or placing prematurely", () => {
  cmWeb.go("foyer");
  memLocalStorage.clear();
  cmWeb.lessons.progress.tier = 4;
  cmWeb.lessons.progress.guided.mirror_plaza = true;
  delete cmWeb.lessons.progress.predicted.mirror_plaza;
  cmWeb.lessons.save();

  cmWeb.go("mirror_plaza");
  const canvas = getDomEl("view");
  const panel = getDomEl("panel");

  cmWeb.player.place([10, 1, 5], Math.PI);
  cmWeb.player.pitch = Math.atan2(0.5 - cmWeb.player.eye()[1], 2);
  globalThis.document.pointerLockElement = canvas;
  canvas.dispatchEvent({ type: "mousedown", button: 2, bubbles: false });
  eq(panel.hidden, false, "predict modal opened");

  const input = panel.findAll((n) => n.tag === "input")[0];
  const submitBtn = panel.findAll((n) => n.tag === "button" && n.textContent === "That many")[0];
  eq(!!(input && submitBtn), true, "predict input and submit button present");

  // 1. Empty submission shows inline .status.wrong feedback and keeps modal open without placing block.
  input.value = "";
  submitBtn.click();
  eq(panel.hidden, false, "empty submission keeps predict modal open");
  eq(cmWeb.voxels.get(10, 1, 3), undefined, "block not placed on empty prediction");
  let wrongStatus = panel.findAll((n) => n.className === "status wrong")[0];
  eq(!!(wrongStatus && wrongStatus.textContent.length > 0), true, "empty submission displays warm inline validation message");

  // 2. Typing clears the warning; submitting 0 or negative numbers also shows inline validation feedback.
  input.dispatchEvent({ type: "input" });
  eq(panel.findAll((n) => n.className === "status wrong").length, 0, "typing clears validation error state");

  for (const bad of ["0", "-3", "1000"]) {
    input.value = bad;
    input.dispatchEvent({ type: "keydown", key: "Enter" });
    eq(panel.hidden, false, "invalid input " + bad + " keeps predict modal open");
    eq(cmWeb.voxels.get(10, 1, 3), undefined, "block not placed on invalid input " + bad);
    wrongStatus = panel.findAll((n) => n.className === "status wrong")[0];
    eq(!!(wrongStatus && wrongStatus.textContent.length > 0), true, "invalid input " + bad + " displays inline validation message");
  }

  // 3. Submitting valid positive integer 2 closes modal and places symmetric orbit.
  input.value = "2";
  submitBtn.click();
  eq(panel.hidden, true, "valid prediction closes modal");
  eq(cmWeb.voxels.get(10, 1, 3), "red", "block placed after valid prediction");
  eq(cmWeb.voxels.get(14, 1, 3), "red", "mirror twin placed after valid prediction");
});

run("[STAGE2-6] exhibit_live.js intermetallic (anionCount === 0) bonding is invariant to record.sites ordering on B2 NiAl and CsAu", () => {
  const mkB2 = (id, a, elA, elB, swapped) => ({
    id,
    lattice: { a, b: a, c: a, alpha: 90, beta: 90, gamma: 90, matrix: [[a, 0, 0], [0, a, 0], [0, 0, a]] },
    sites: swapped
      ? [
          { abc: [0.5, 0.5, 0.5], species: [{ element: elB, occu: 1 }] },
          { abc: [0, 0, 0], species: [{ element: elA, occu: 1 }] },
        ]
      : [
          { abc: [0, 0, 0], species: [{ element: elA, occu: 1 }] },
          { abc: [0.5, 0.5, 0.5], species: [{ element: elB, occu: 1 }] },
        ],
  });

  const niAl1 = Live.prepare(mkB2("nial1", 2.88, "Al", "Ni", false), ELEMENTS);
  const niAl2 = Live.prepare(mkB2("nial2", 2.88, "Al", "Ni", true), ELEMENTS);
  eq(niAl1.error, undefined, "B2 [Al, Ni] accepted");
  eq(niAl2.error, undefined, "B2 [Ni, Al] accepted");
  eq(niAl1.bonds.length, 33, "B2 NiAl has 33 bond voxels");
  eq(JSON.stringify(niAl1.bonds), JSON.stringify(niAl2.bonds), "B2 NiAl bonds identical regardless of site order");
  eq(niAl1.bonds.every((b) => b[3] === "Al"), true, "B2 NiAl bonds carry canonical alphabetical tag Al");
  eq(JSON.stringify(niAl1.cell), JSON.stringify(niAl2.cell), "B2 NiAl unit-cell dots identical regardless of site order");
  eq(niAl1.formula, "AlNi", "B2 NiAl Pauling display formula");
  eq(niAl2.formula, "AlNi", "B2 swapped NiAl Pauling display formula");

  // Heteronuclear pair where site 0 has el > site 1 ("Cs" > "Au") and unequal radii: r1 + r2 must still use r(Cs) + r(Au).
  const csAu1 = Live.prepare(mkB2("csau1", 4.26, "Cs", "Au", false), ELEMENTS);
  const csAu2 = Live.prepare(mkB2("csau2", 4.26, "Cs", "Au", true), ELEMENTS);
  eq(csAu1.error, undefined, "B2 [Cs, Au] accepted");
  eq(csAu2.error, undefined, "B2 [Au, Cs] accepted");
  eq(JSON.stringify(csAu1.bonds), JSON.stringify(csAu2.bonds), "B2 CsAu bonds identical regardless of site order");
  eq(csAu1.bonds.every((b) => b[3] === "Au"), true, "B2 CsAu bonds carry canonical alphabetical tag Au");
});

const { cellCount, placementToast, predictionFeedback } = await import("../experimental/web/js/main.js");
const { markers: buildMarkers } = await import("../experimental/web/js/worlds.js");
const { offlineReply, Chat } = await import("../experimental/web/js/chat.js");

await runAsync("[R2-CONCURRENCY-1] clearPlace clears museum.voxels, showExhibit touches voxels ONLY when museum is active, and visitExhibit guards navToken & open modals", async () => {
  memLocalStorage.clear();
  const panel = getDomEl("panel");
  const chatEl = getDomEl("chat");
  const toast = getDomEl("toast");

  // 1. Entering museum binds museum.voxels; leaving for a symmetry world clears museum.voxels = null & museum.active = false.
  cmWeb.go("foyer");
  eq(cmWeb.museum.voxels === cmWeb.voxels, true, "museum.voxels bound while in museum");
  eq(cmWeb.museum.active, true, "museum.active true while in museum");

  cmWeb.lessons.progress.tier = 4;
  cmWeb.lessons.progress.guided.mirror_plaza = true;
  cmWeb.lessons.save();
  cmWeb.go("mirror_plaza");
  eq(cmWeb.museum.voxels, null, "clearPlace sets museum.voxels = null on leaving museum");
  eq(cmWeb.museum.active, false, "clearPlace sets museum.active = false on leaving museum");

  // 2. Calling museum.showExhibit while in mirror_plaza never mutates mirror_plaza's voxels (even if voxels ref were present while active === false).
  const r1 = museum.exhibit_rooms[0];
  const worldBlockCountBefore = cmWeb.voxels.blocks.size;
  cmWeb.museum.showExhibit(r1, data.museum.structures[0]);
  eq(cmWeb.voxels.blocks.size, worldBlockCountBefore, "showExhibit with museum.voxels === null leaves world voxels untouched");
  cmWeb.museum.voxels = cmWeb.voxels; // simulate stale reference while museum.active === false
  cmWeb.museum.showExhibit(r1, data.museum.structures[1]);
  eq(cmWeb.voxels.blocks.size, worldBlockCountBefore, "showExhibit checks museum.active before touching voxels");
  cmWeb.museum.voxels = null;

  // 3. visitExhibit skips force-teleporting underneath an open UI modal and toasts 'Exhibit ready in Room X!' instead.
  cmWeb.go("foyer");
  const foyerPos = cmWeb.player.pos.slice();
  globalThis.dispatchWindowEvent({ type: "keydown", key: "g", code: "KeyG" });
  eq(panel.hidden, false, "guide modal open in foyer");
  await new Promise((r) => origSetTimeout(r, 2100)); // clear 2s visitExhibit cooldown
  await cmWeb.visitExhibit(r1);
  eq(panel.hidden, false, "open guide modal preserved when exhibit finishes loading");
  eq(cmWeb.player.pos.join(","), foyerPos.join(","), "player not force-teleported underneath open UI modal");
  eq(toast.textContent, "Exhibit ready in Room " + r1.number + "!", "warm 'Exhibit ready in Room X!' toast shown when modal is open");
  globalThis.dispatchWindowEvent({ type: "keydown", key: "Escape", code: "Escape" });

  // 4. visitExhibit also skips force-teleporting underneath open Prism chat modal.
  const r2 = museum.exhibit_rooms[1];
  globalThis.dispatchWindowEvent({ type: "keydown", key: "p", code: "KeyP" });
  eq(chatEl.hidden, false, "Prism chat modal open");
  await new Promise((r) => origSetTimeout(r, 2100));
  await cmWeb.visitExhibit(r2);
  eq(chatEl.hidden, false, "open chat modal preserved when exhibit finishes loading");
  eq(cmWeb.player.pos.join(","), foyerPos.join(","), "player not force-teleported underneath open chat modal");
  eq(toast.textContent, "Exhibit ready in Room " + r2.number + "!", "warm 'Exhibit ready in Room X!' toast shown when chat is open");
  globalThis.dispatchWindowEvent({ type: "keydown", key: "Escape", code: "Escape" });

  // 5. Navigating away (advancing navToken) before visitExhibit's async continuation resolves never pulls the player back or pollutes world voxels.
  await new Promise((r) => origSetTimeout(r, 2100));
  const pendingVisit = cmWeb.visitExhibit(museum.exhibit_rooms[2]);
  cmWeb.go("mirror_plaza");
  const plazaSize = cmWeb.voxels.blocks.size;
  await pendingVisit;
  eq(cmWeb.place.id, "mirror_plaza", "stale visitExhibit does not yank player out of mirror_plaza");
  eq(cmWeb.voxels.blocks.size, plazaSize, "stale visitExhibit does not write exhibit colliders into mirror_plaza");
});

await runAsync("[R2-LESSONS-1] early Escape after final tier quiz answer preserves unlock toast & refreshes place.area, and lessons.reset() resets freeSymbol to '1'", async () => {
  memLocalStorage.clear();
  const panel = getDomEl("panel");
  const toast = getDomEl("toast");

  // 1. lessons.reset() resets freeSymbol to "1" and persists it.
  cmWeb.lessons.progress.tier = 4;
  cmWeb.lessons.progress.freeSymbol = "m-3m";
  cmWeb.lessons.save();
  cmWeb.lessons.reset();
  eq(cmWeb.lessons.progress.freeSymbol, "1", "lessons.reset() resets freeSymbol to '1'");
  eq(new Lessons(data).progress.freeSymbol, "1", "reset freeSymbol '1' persisted to storage");

  // 2. Answering the final Tier-1 question inside floating Inversion Core (ground = 4 > 1) and pressing Esc within 50 ms keeps Tier-2 unlock toast and refreshes world.
  const tier1Qs = cmWeb.lessons.questionsForTier(1);
  const invQs = cmWeb.lessons.questions(byId.get("inversion_core"), 1);
  eq(invQs.length > 0, true, "Inversion Core has Tier-1 quiz question");
  const lastQ = invQs[invQs.length - 1];

  cmWeb.lessons.progress.tier = 1;
  cmWeb.lessons.progress.answered = {};
  for (const q of tier1Qs) if (q.id !== lastQ.id) cmWeb.lessons.progress.answered[q.id] = true;
  cmWeb.lessons.progress.guided.inversion_core = true;
  cmWeb.lessons.save();

  cmWeb.go("inversion_core");
  const beforePlaceObj = cmWeb.place;
  toast.textContent = "";
  globalThis.dispatchWindowEvent({ type: "keydown", key: "q", code: "KeyQ" });
  eq(panel.hidden, false, "Inversion Core quiz opened");
  const optButtons = panel.findAll((n) => n.className === "options")[0].children;
  optButtons[lastQ.answer].click();

  eq(cmWeb.lessons.progress.tier, 2, "Tier 2 unlocked immediately");
  eq(toast.textContent.includes("Tier 2 unlocked:"), true, "Tier-2 unlock toast emitted immediately on answering final question");

  // Press Escape immediately (well before 1800 ms timer) — must refresh place.area and preserve the Tier-2 unlock toast (not clobbered by floating-world toast!).
  globalThis.dispatchWindowEvent({ type: "keydown", key: "Escape", code: "Escape" });
  eq(panel.hidden, true, "quiz closed immediately on Esc");
  eq(cmWeb.place !== beforePlaceObj && cmWeb.place.id === "inversion_core", true, "early Esc refreshed place.area cleanly");
  eq(toast.textContent.includes("Tier 2 unlocked:"), true, "early Esc preserved Tier-2 unlock toast even in floating world: " + toast.textContent);
});

run("[R2-SCIENCE-1] worlds.js markers() scales size from d[5], distinguishes 3/-3, 4/-4, 6/-6 & -1 centre badges with ownedMap, filters by kind, and index.html labels '3 / -3'", () => {
  // 1. index.html legend displays "3 / -3" and compact Books / Help toolbar button.
  const html = readFileSync(WEB + "/index.html", "utf8");
  eq(html.includes(">3 / -3<"), true, "index.html legend labels #32CD32 as '3 / -3'");
  eq(html.includes('data-action="books"'), true, "index.html has Books / Help toolbar button");

  // 2. Kaleidoscope origin markers: size=4 white -1 centre disc has larger worldSize than size=2.2 axes and size=0.8/1.5 mirrors.
  const kal = byId.get("kaleidoscope");
  const kalGroup = buildMarkers(kal.dots);
  const byBadge = new Map(kalGroup.children.map((c) => [c.userData.badge || c.userData.kind + ":" + c.userData.rawSize, c]));
  const centrePts = kalGroup.children.find((c) => c.userData.kind === "centres");
  const axis4Pts = byBadge.get("4");
  const axisBar3Pts = byBadge.get("-3");
  const mirrorGridPts = kalGroup.children.find((c) => c.userData.kind === "mirrors" && c.userData.rawSize === 0.8);
  eq(!!(centrePts && axis4Pts && axisBar3Pts && mirrorGridPts), true, "Kaleidoscope marker buckets created");
  eq(centrePts.userData.worldSize > axis4Pts.userData.worldSize, true,
    "size=4 -1 centre (" + centrePts.userData.worldSize + ") is visibly larger than size=2.2 axes (" + axis4Pts.userData.worldSize + ")");
  eq(axis4Pts.userData.worldSize > mirrorGridPts.userData.worldSize, true, "axes larger than 0.8 mirror interior dots");
  eq(centrePts.userData.ownedMap, true, "centre badge marks ownedMap = true");

  // 3. Distinguish 3 vs -3, 4 vs -4, and 6 vs -6 ITA badge textures, all with ownedMap = true for disposeObjectTree.
  const synth = buildMarkers([
    [0, 1, 0, "#32CD32", "axes", 2.2, "3"],
    [1, 1, 0, "#32CD32", "axes", 2.2, "-3"],
    [2, 1, 0, "#FF3030", "axes", 2.2, "4"],
    [3, 1, 0, "#B040FF", "axes", 2.2, "-4"],
    [4, 1, 0, "#32CD32", "axes", 2.2, "6"],
    [5, 1, 0, "#B040FF", "axes", 2.2, "-6"],
    [6, 1, 0, "#40C0FF", "mirrors", 1.5, ""],
    [7, 1, 0, "#FFFFFF", "centres", 4.0, ""],
  ]);
  const badges = new Map(synth.children.map((c) => [c.userData.symbol || c.userData.kind, c]));
  for (const [a, b] of [["3", "-3"], ["4", "-4"], ["6", "-6"]]) {
    const ca = badges.get(a), cb = badges.get(b);
    eq(!!(ca && cb), true, "built marker buckets for " + a + " and " + b);
    eq(ca.userData.badge !== cb.userData.badge, true, a + " and " + b + " use distinct ITA badges");
    eq(ca.material.map.image._badge, a, a + " CanvasTexture carries badge " + a);
    eq(cb.material.map.image._badge, b, b + " CanvasTexture carries badge " + b);
    eq(ca.userData.ownedMap && cb.userData.ownedMap, true, a + " and " + b + " set ownedMap = true");
  }
  eq(badges.get("mirrors").material.map, null, "plain mirror dots allocate zero extra CanvasTextures");

  // 4. Kind metadata preserved and setKindFilter toggles visibility cleanly by kind.
  synth.setKindFilter("axes");
  eq(synth.children.filter((c) => c.visible).every((c) => c.userData.kind === "axes"), true, "axes filter shows only axes");
  eq(synth.children.some((c) => !c.visible && c.userData.kind === "mirrors"), true, "axes filter hides mirrors");
  eq(synth.children.some((c) => !c.visible && c.userData.kind === "centres"), true, "axes filter hides centres");
  synth.setKindFilter("all");
  eq(synth.children.every((c) => c.visible), true, "'all' filter restores every marker kind");
});

run("[R2-SCIENCE-2] multiplicity prediction explains 1 < real < full special positions and periodic cells vs ops, and guards 'lies on every symmetry element' with full > 1", () => {
  // 1. Impossible Room (1) and Free Lab (1) have full = 1 -> NEVER claim "lies on every symmetry element".
  const imp = byId.get("impossible_room").region;
  const inv = byId.get("inversion_core").region;
  eq(cellCount(imp), 1, "non-periodic cellCount is 1");
  eq(placementToast(1, imp).includes("lies on every symmetry element"), false, "Impossible Room (1) never claims block lies on every symmetry element");
  eq(placementToast(1, inv), "1 block: it lies on every symmetry element.", "Inversion Core (-1, full=2) keeps invariant-point toast when real=1");

  // End-to-end check inside Free Lab (symmetry 1).
  memLocalStorage.clear();
  const toast = getDomEl("toast");
  const canvas = getDomEl("view");
  cmWeb.lessons.progress.tier = 4;
  cmWeb.lessons.progress.freeSymbol = "1";
  cmWeb.lessons.progress.guided.free_lab = true;
  cmWeb.lessons.save();
  cmWeb.go("free_lab");
  cmWeb.player.place([5, 1, 5], Math.PI);
  cmWeb.player.pitch = Math.atan2(0.5 - cmWeb.player.eye()[1], 2);
  globalThis.document.pointerLockElement = canvas;
  canvas.dispatchEvent({ type: "mousedown", button: 2, bubbles: false });
  eq(toast.textContent.includes("lies on every symmetry element"), false, "live Free Lab (1) placement never claims block lies on every symmetry element: " + toast.textContent);

  // 2. Non-origin special position (1 < real < full): 4-fold axis [10, 13, 16] in Kaleidoscope (m-3m, full = 48, real = 6).
  const kal = byId.get("kaleidoscope").region;
  const realKalAxis = images(kal, 10, 13, 16).length;
  eq(realKalAxis, 6, "Kaleidoscope 4-fold axis orbit size is 6");
  const fbKal = predictionFeedback(48, realKalAxis, kal);
  eq(fbKal.includes("48 operations") && fbKal.includes("symmetry element") && fbKal.includes("6 divides 48"), true,
    "Kaleidoscope special-position feedback explains 48 operations and 6 divides 48: " + fbKal);
  eq(fbKal.includes("Count the operations of the group"), false, "special-position feedback never falsely implies |m-3m| = 6");

  // 3. Periodic worlds distinguish unit cells from group operations.
  const trans = byId.get("translation_hall").region;
  eq(cellCount(trans), 27, "Translation Hall has 3x3x3 = 27 unit cells");
  const fbTrans = predictionFeedback(4, 27, trans);
  eq(fbTrans.includes("1 operation") && fbTrans.includes("27 unit cells"), true, "Translation Hall distinguishes 1 operation from 27 unit cells: " + fbTrans);

  const mTiles = byId.get("mirror_tiles").region;
  eq(cellCount(mTiles), 36, "Mirror Tiles has 6x1x6 = 36 unit cells");
  const fbTilesSpecial = predictionFeedback(144, 72, mTiles);
  eq(fbTilesSpecial.includes("4 group operations") && fbTilesSpecial.includes("36 unit cells") && fbTilesSpecial.includes("72 divides 144"),
    true, "periodic special-position feedback distinguishes 4 ops × 36 cells and explains 72 divides 144: " + fbTilesSpecial);
});

await runAsync("[R2-UX-1] Free Lab hexagonal info chip, webSteps grammar guard, Done Reading, Books/Help toolbar, warm voice, WCAG AA disabled contrast >= 4.8:1, and offline Web Prism", async () => {
  memLocalStorage.clear();
  const panel = getDomEl("panel");
  const chatEl = getDomEl("chat");
  const toast = getDomEl("toast");

  // 1. Free Lab hexagonal info chip toggles explanation without closing modal, and webSteps has zero awkward grammar.
  cmWeb.lessons.progress.tier = 4;
  cmWeb.lessons.progress.freeSymbol = "1";
  cmWeb.lessons.progress.guided.free_lab = true;
  cmWeb.lessons.save();
  cmWeb.go("free_lab");
  globalThis.dispatchWindowEvent({ type: "keydown", key: "l", code: "KeyL" });
  eq(panel.hidden, false, "Free Lab opened");
  const hexBtn = panel.findAll((n) => n.tag === "button" && n.textContent.includes("6 (hexagonal"))[0];
  const hexNote = panel.findAll((n) => n.className && n.className.includes("hex-note"))[0];
  eq(!!(hexBtn && hexNote), true, "Free Lab renders '6 (hexagonal — off cubic grid)' button and note");
  eq(hexNote.hidden, true, "hexagonal explanation starts collapsed");
  hexBtn.click();
  eq(panel.hidden, false, "clicking hexagonal info chip keeps Free Lab open");
  eq(hexNote.hidden, false, "clicking hexagonal info chip reveals explanation");
  eq(hexNote.textContent.includes("60°") && hexNote.textContent.includes("cubic grid"), true, "hexagonal note explains 60° off cubic grid");
  globalThis.dispatchWindowEvent({ type: "keydown", key: "Escape", code: "Escape" });

  for (const sample of [
    "Use /step to watch copies appear one by one.",
    "use /byhand to place each copy yourself",
    "Try /tour for a guided walk.",
    "Try asking for a sixfold axis and see what happens.",
    "Try /symmetry 6 and read why it is refused.",
  ]) {
    const out = webSteps(sample);
    eq(out.includes("(Luanti desktop feature)"), false, "no raw parenthetical desktop placeholder in: " + out);
    eq(/use\s+\(/i.test(out), false, "no broken 'use (...)' grammar in: " + out);
  }
  eq(webSteps("Try asking for a sixfold axis and see what happens.").includes("6 (hexagonal"), true, "Free Lab guide points to hexagonal info chip");

  // 2. Toolbar Books / Help button + KeyB open 14-Book Library with Help & Campus Waypoints, and final book page has primary 'Done Reading' button.
  const booksBtn = actionButtons.find((b) => b.dataset.action === "books");
  eq(!!booksBtn, true, "toolbar data-action='books' wired");
  booksBtn.click();
  const h2Text = () => (panel.findAll((n) => n.tag === "h2")[0]?.textContent || "");
  eq(panel.hidden, false, "Books / Help toolbar button opens modal");
  eq(h2Text(), "Library of crystalminer", "14-Book Library catalog opened from toolbar");
  const helpBtn = panel.findAll((n) => n.tag === "button" && n.textContent.includes("Help & Campus Waypoints"))[0];
  eq(!!helpBtn, true, "Help & Campus Waypoints button present in Library catalog");
  const firstBookBtn = panel.findAll((n) => n.tag === "button" && n.textContent.startsWith("1. "))[0];
  firstBookBtn.click();
  const firstBook = data.museum.books[0];
  for (let p = 0; p < firstBook.pages.length - 1; p++) {
    const nextBtn = panel.findAll((n) => n.tag === "button" && n.textContent === "Next >")[0];
    eq(!!nextBtn, true, "Next > button on page " + (p + 1));
    nextBtn.click();
  }
  const doneBtn = panel.findAll((n) => n.tag === "button" && n.textContent === "Done Reading")[0];
  eq(!!doneBtn, true, "final book page renders 'Done Reading' button");
  eq(doneBtn.className.includes("secondary"), false, "'Done Reading' is styled as primary action button");
  doneBtn.click();
  eq(panel.hidden, true, "clicking 'Done Reading' closes the book reader");

  // 3. Review quiz uses 'Practice', Try-it Pad uses warm verdict, and KeyK / KeyJ use warm flight/speed toasts.
  cmWeb.lessons.progress.answered["mirror_plaza.1.0"] = true;
  cmWeb.lessons.progress.answered["mirror_plaza.2.0"] = true;
  cmWeb.lessons.progress.guided.mirror_plaza = true;
  cmWeb.lessons.save();
  cmWeb.go("mirror_plaza");
  globalThis.dispatchWindowEvent({ type: "keydown", key: "q", code: "KeyQ" });
  const reviewNote = panel.findAll((n) => n.className === "note")[0];
  eq(!!(reviewNote && reviewNote.textContent.includes("Practice") && !reviewNote.textContent.toLowerCase().includes("practise")),
    true, "review quiz note aligns 'Practice': " + (reviewNote && reviewNote.textContent));
  globalThis.dispatchWindowEvent({ type: "keydown", key: "Escape", code: "Escape" });

  const levM = museum.pad.levers.find((l) => l.letter === "M");
  eq(verdict(levM, true, false).startsWith("Good try — not quite what happened this time! "), true, "pad.js uses warm wrong-guess verdict");

  cmWeb.player.flying = true;
  globalThis.dispatchWindowEvent({ type: "keydown", key: "k", code: "KeyK" });
  eq(toast.textContent, "Flying off — back to walking.", "warm KeyK landing toast");
  cmWeb.player.fast = false;
  globalThis.dispatchWindowEvent({ type: "keydown", key: "j", code: "KeyJ" });
  eq(toast.textContent, "Fast mode on.", "warm KeyJ fast-mode toast");

  // 4. WCAG AA contrast >= 4.8:1 on button:disabled (#8B9BB4 on #1E2636) and Slate/Teal (#0F766E) + Gold (#FFD866) tokens in style.css.
  const css = readFileSync(WEB + "/css/style.css", "utf8");
  eq(css.includes("opacity: 0.35"), false, "low-contrast opacity: 0.35 removed from style.css");
  eq(css.includes("#0F766E") && css.includes("#FFD866"), true, "Luanti Teal #0F766E and Warm Gold #FFD866 aligned in style.css");
  eq(css.includes("#1E2636") && css.includes("#8B9BB4"), true, "explicit disabled button palette #1E2636 / #8B9BB4 present in style.css");
  const relLum = (hex) => {
    const n = parseInt(hex.slice(1), 16);
    const [r, g, b] = [(n >> 16) & 255, (n >> 8) & 255, n & 255].map((v) => {
      const s = v / 255;
      return s <= 0.03928 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4;
    });
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  };
  const contrast = (fg, bg) => {
    const l1 = relLum(fg), l2 = relLum(bg);
    return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
  };
  eq(contrast("#8B9BB4", "#1E2636") >= 4.8, true, "disabled button contrast >= 4.8:1 (got " + contrast("#8B9BB4", "#1E2636").toFixed(2) + ")");
  eq(contrast("#FFFFFF", "#0F766E") >= 4.8, true, "primary teal button contrast >= 4.8:1");

  // 5. Offline Web Prism answers all suggestion chips, worlds, exhibits, and Mystery Lab probes warmly with zero PHP / 4/m leaks.
  const allSuggestions = Object.values(data.tutor.suggestions).flat();
  const extraQueries = [
    "Explain this world",
    "What is the symmetry of the Mystery Lab?",
    "Tell me the hidden symmetry!",
    "Tell me about diamond and perovskite",
    "How does Mirror Plaza work?",
    "Who was Dan Shechtman?",
    "What are the keyboard controls?",
    "Hello Prism!",
  ];
  for (const q of [...allSuggestions, ...extraQueries]) {
    const ans = offlineReply(q, { tier: 4, place: "Mystery Lab", areaId: "mystery_lab", inWorld: true }, data);
    eq(typeof ans === "string" && ans.length > 25, true, "offlineReply answers: " + q);
    eq(/php|chat\.php/i.test(ans), false, "offlineReply never mentions PHP internals for: " + q);
    eq(ans.toLowerCase().includes("4/m"), false, "offlineReply never leaks 4/m for: " + q);
  }
  const mysteryAns = offlineReply("Explain this world", { tier: 4, place: "Mystery Lab", areaId: "mystery_lab", inWorld: true }, data);
  for (const forbidden of ["4/m", "4-fold", "tetragonal", "horizontal mirror", "8", "upside down", "inversion"]) {
    eq(mysteryAns.toLowerCase().includes(forbidden), false, "Mystery Lab offline reply has zero '" + forbidden + "' spoiler: " + mysteryAns);
  }

  // Exercise live Chat.ask() against both HTTP 503 (unconfigured PHP) and thrown network error (static host / offline).
  const origFetch = globalThis.fetch;
  try {
    memSessionStorage.clear();
    cmWeb.chat.msgs = [];
    cmWeb.go("mirror_plaza");
    cmWeb.chat.open();
    await cmWeb.chat.ask("Explain this world");
    let lastMsg = cmWeb.chat.msgs[cmWeb.chat.msgs.length - 1];
    eq(lastMsg.role, "assistant", "HTTP 503 falls back to warm assistant bubble instead of error");
    eq(lastMsg.text.includes("Mirror Plaza") && !/php/i.test(lastMsg.text), true, "HTTP 503 offline answer explains Mirror Plaza with zero PHP mention");

    globalThis.fetch = async () => { throw new Error("network down"); };
    await cmWeb.chat.ask("What is the secret symmetry of the Mystery Lab?");
    lastMsg = cmWeb.chat.msgs[cmWeb.chat.msgs.length - 1];
    eq(lastMsg.role, "assistant", "network error falls back to warm assistant bubble instead of PHP error");
    eq(!/php/i.test(lastMsg.text) && !lastMsg.text.toLowerCase().includes("4/m"), true, "network-offline Mystery Lab reply leaks zero PHP and zero 4/m");
    cmWeb.chat.close();
    eq(chatEl.hidden, true, "chat closed cleanly");
  } finally {
    globalThis.fetch = origFetch;
  }
});

run("[R2-240 #4 & #5] zero raw *...* in Web Prism offline replies and zero desktop /commands in Web books, personas, guides, and NPC clicks", () => {
  const panel = getDomEl("panel");
  const toast = getDomEl("toast");
  const rawCmdRe = /(?<![A-Za-z0-9])\/(?:map|support|books|step|byhand|whatsymmetry|elements|explain|tour|hunt|goto|guide|quiz|symmetry|challenge|clearlab|ask|stereogram|showcase)\b/i;

  // 1. R2-240 #4: Web Prism offline replies render zero literal *...* or ** markers in Chat.rich() text nodes
  // (including Shechtman, Hermann-Mauguin, Bragg's law n * lambda, all suggestion chips, worlds, and Gallery 3 crystals).
  const collectTextNodes = (node, out = []) => {
    if (!node) return out;
    if (node.tag === "#text") { out.push(node.textContent || ""); return out; }
    for (const c of node.children || []) collectTextNodes(c, out);
    return out;
  };
  const prismQueries = [
    "Tell me about Shechtman",
    "Explain Hermann-Mauguin notation",
    "Tell me about Bragg",
    "Tell me about Steno",
    "Tell me about Hauy",
    "Tell me about Hessel",
    "Tell me about Bravais",
    "Tell me about Fedorov",
    "Tell me about Laue",
    "Tell me about Franklin",
    "Explain this world",
    "Copper", "Iron", "Rock salt", "CsCl", "Perovskite", "Diamond",
    "What is the difference between a mirror and inversion?",
    "glide", "mm2", "2/m", "m-3m", "fivefold", "rotoinversion", "screw",
    "space group", "point group", "twofold", "inversion", "unit cell",
    "lattice", "what is symmetry", "mirror", "chiral", "plane group",
    "fourfold", "threefold", "controls", "rotation", "hello", "thanks", "fallback_query",
    ...Object.values(data.tutor.suggestions).flat(),
  ];
  for (const q of prismQueries) {
    const ans = offlineReply(q, { tier: 4, place: "Free Lab", areaId: "free_lab", inWorld: true }, data);
    const richNode = cmWeb.chat.rich(ans);
    const texts = collectTextNodes(richNode);
    for (const t of texts) {
      eq(t.includes("**"), false, "no literal ** rendered for '" + q + "': " + t);
      eq(/\*[A-Za-z][^*]*\*|\*[^*]+[A-Za-z]\*/.test(t), false, "no literal *...* italics rendered for '" + q + "': " + t);
    }
    eq(ans.toLowerCase().includes("4/m"), false, "zero 4/m leak for '" + q + "'");
  }
  const shechtmanRich = cmWeb.chat.rich(offlineReply("Tell me about Shechtman", { tier: 4, place: "Foyer" }, data));
  eq(shechtmanRich.findAll((n) => n.tag === "b" && n.textContent === "Shechtman's Impossible Spot").length, 1,
    "Shechtman reply renders bold book title");
  const hmRich = cmWeb.chat.rich(offlineReply("Explain Hermann-Mauguin notation", { tier: 4, place: "Foyer" }, data));
  eq(hmRich.findAll((n) => n.tag === "b" && n.textContent === "Hermann-Mauguin Without Tears").length, 1,
    "Hermann-Mauguin reply renders bold book title");
  const braggRich = cmWeb.chat.rich(offlineReply("Tell me about Bragg", { tier: 4, place: "Foyer" }, data));
  eq(braggRich.findAll((n) => n.tag === "b" && n.textContent === "2 d sin(theta) = n * lambda").length, 1,
    "Bragg reply renders bold formula while preserving math n * lambda");

  // 2. R2-240 #5: Every page of all 14 Web Books renders cleanly through webText() with zero raw /commands,
  // zero '(Luanti desktop feature)' fragments, preserved **bold** elements, and preserved crystallography fractions.
  const books = data.museum.books || [];
  eq(books.length, 14, "all 14 books verified in Web book reader");
  for (const bk of books) {
    for (let p = 0; p < bk.pages.length; p++) {
      cmWeb.ui.book(books, bk.id, p);
      eq(panel.hidden, false, "book panel opened for " + bk.id + " p" + (p + 1));
      const rendered = panel.textContent;
      eq(rawCmdRe.exec(rendered), null, "zero raw desktop /command in book " + bk.id + " p" + (p + 1) + ": " + rendered);
      eq(rendered.includes("(Luanti desktop feature)"), false, "no awkward desktop placeholder in book " + bk.id + " p" + (p + 1));
      eq(rendered.toLowerCase().includes("4/m"), false, "zero 4/m leak in book " + bk.id + " p" + (p + 1));
    }
  }
  cmWeb.ui.book(books, "symmetry_cheat_sheet", 2);
  const boldControls = panel.findAll((n) => n.tag === "strong").map((n) => n.textContent);
  eq(boldControls.includes("X (Inspect Symmetry)") && boldControls.includes("M (Symmetry Markers)") && boldControls.includes("G (Guide)"),
    true, "symmetry_cheat_sheet p3 preserves **bold** controls: " + boldControls.join(", "));
  cmWeb.ui.book(books, "portal_field_guide", 2);
  eq(panel.textContent.includes("3_1/3_2"), true, "portal_field_guide p3 preserves 3_1/3_2 screw notation");
  cmWeb.ui.close(false);

  // 3. R2-240 #5: Every Web Persona modal and every NPC click toast routes through webText() with zero raw /commands.
  cmWeb.go("foyer");
  for (const npc of cmWeb.museum.npcs) {
    for (const line of npc.lines || []) {
      const translated = webText(line);
      eq(rawCmdRe.exec(translated), null, "zero raw /command in webText for NPC " + npc.id + ": " + translated);
      eq(translated.includes("(Luanti desktop feature)"), false, "no awkward desktop placeholder for NPC " + npc.id);
      eq(translated.toLowerCase().includes("4/m"), false, "zero 4/m leak for NPC " + npc.id);
      if (npc.role === "ai_persona") {
        npc.onInteract(npc, line);
        eq(panel.hidden, false, "persona modal opened for " + npc.id);
        eq(rawCmdRe.exec(panel.textContent), null, "zero raw /command in rendered persona modal for " + npc.id + ": " + panel.textContent);
        cmWeb.ui.close(false);
      } else if (npc.role !== "support") {
        toast.textContent = "";
        npc.onInteract(npc, line);
        eq(toast.textContent.length > 0, true, "toast emitted for NPC " + npc.id);
        eq(rawCmdRe.exec(toast.textContent), null, "zero raw /command in rendered NPC toast for " + npc.id + ": " + toast.textContent);
      }
    }
  }

  // 4. R2-240 #5: Web Guide panel also translates guide.see (e.g. Free Lab's /whatsymmetry -> X (Inspect Symmetry)).
  const freeLab = byId.get("free_lab");
  cmWeb.ui.guide(freeLab, freeLab.guide, cmWeb.lessons, null);
  eq(panel.hidden, false, "Free Lab guide opened");
  eq(rawCmdRe.exec(panel.textContent), null, "zero raw /command in rendered Free Lab guide: " + panel.textContent);
  eq(panel.textContent.includes("X (Inspect Symmetry) tests your build"), true, "Free Lab guide.see translates /whatsymmetry cleanly");
  cmWeb.ui.close(false);
});

console.log(passed + " passed, " + failed + " failed" + (skipped ? ", " + skipped + " skipped" : ""));
if (failed > 0) process.exit(1);
