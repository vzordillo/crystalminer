// The symmetry worlds of the web version, one per region, laid out as the game lays them out (init.lua's build_region, worlds.lua), simplified. The museum is museum.js.
//
// A place is { id, name, spawn: [x, y, z], yaw, region?, area?, portals: Map "x,y,z" -> target id, objects: [three.js objects], clickables: [{ mesh, action }] }. Positions are the game's (see voxels.js).
import * as THREE from "three";
import { sign, put } from "./text.js";
import { key } from "./voxels.js";

const TIER_COLOURS = ["#9A9A9A", "#3AAFD9", "#5BAF2B", "#F0A020", "#B040FF"];

// A world's ground: a large textured plane whose top is level with the top of the floor blocks (y = 0.5).
function ground(size = 400) {
  const tex = new THREE.TextureLoader().load("textures/ground.png");
  tex.magFilter = THREE.NearestFilter;
  tex.wrapS = tex.wrapT = THREE.RepeatWrapping;
  tex.repeat.set(size, size);
  tex.colorSpace = THREE.SRGBColorSpace;
  // Pushed back in depth, so the floor blocks (whose tops are a hair above it) always win.
  const m = new THREE.Mesh(new THREE.PlaneGeometry(size, size), new THREE.MeshLambertMaterial({ map: tex, polygonOffset: true, polygonOffsetFactor: 4, polygonOffsetUnits: 4 }));
  m.userData.ownedMap = true;
  m.rotation.x = -Math.PI / 2;
  m.position.y = 0.499;
  return m;
}

// Symmetry markers as points and ITA symbol badges: 2-fold axes yellow, 3 / -3 green, 4-fold red, -4 purple, mirror planes light blue, centres white, unit cells orange (elements.lua, International Tables colours & shapes).
const SYM_BADGES = new Set(["2", "3", "-3", "4", "-4", "6", "-6"]);
const MARKER_SCALE = 0.15;

function regularPolygonPath(ctx, cx, cy, r, sides, startAngle = -Math.PI / 2) {
  for (let i = 0; i < sides; i++) {
    const a = startAngle + (i * 2 * Math.PI) / sides;
    const x = cx + Math.cos(a) * r, y = cy + Math.sin(a) * r;
    if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
  }
  ctx.closePath();
}

function lensPath(ctx, cx, cy, rx, ry) {
  ctx.moveTo(cx - rx, cy);
  ctx.quadraticCurveTo(cx, cy - ry * 1.65, cx + rx, cy);
  ctx.quadraticCurveTo(cx, cy + ry * 1.65, cx - rx, cy);
  ctx.closePath();
}

// Draws a 64x64 white-on-transparent International Tables badge (tinted per vertex by d[3]) matching crystalminer_sym_*.png and crystalminer_centre.png.
export function markerBadgeTexture(badge) {
  if (!badge) return null;
  const c = document.createElement("canvas");
  c.width = 64;
  c.height = 64;
  c._badge = badge;
  const ctx = c.getContext("2d");
  if (ctx && typeof ctx.beginPath === "function") {
    ctx.clearRect(0, 0, 64, 64);
    ctx.fillStyle = "#FFFFFF";
    ctx.strokeStyle = "#FFFFFF";
    if (badge === "centre") {
      // Wide translucent outer disc + crisp outer ring + bright inner core so size=4 (-1) visibly surrounds overlapping axes.
      ctx.globalAlpha = 0.42;
      ctx.beginPath();
      ctx.arc(32, 32, 27, 0, Math.PI * 2);
      ctx.fill();
      ctx.globalAlpha = 1;
      ctx.lineWidth = 4.5;
      ctx.beginPath();
      ctx.arc(32, 32, 26, 0, Math.PI * 2);
      ctx.stroke();
      ctx.beginPath();
      ctx.arc(32, 32, 12, 0, Math.PI * 2);
      ctx.fill();
    } else if (badge === "2") {
      ctx.beginPath();
      lensPath(ctx, 32, 32, 26, 13);
      ctx.fill();
    } else if (badge === "3") {
      ctx.beginPath();
      regularPolygonPath(ctx, 32, 36, 26, 3);
      ctx.fill();
    } else if (badge === "-3") {
      // Equilateral triangle with an open circular hole in the middle (ITA bar-3).
      ctx.beginPath();
      regularPolygonPath(ctx, 32, 36, 26, 3);
      ctx.moveTo(32 + 9.5, 36);
      ctx.arc(32, 36, 9.5, 0, Math.PI * 2, true);
      ctx.fill("evenodd");
    } else if (badge === "4") {
      ctx.fillRect(10, 10, 44, 44);
    } else if (badge === "-4") {
      // Hollow square frame enclosing a 2-fold lens (ITA bar-4).
      ctx.lineWidth = 6;
      ctx.strokeRect(9, 9, 46, 46);
      ctx.beginPath();
      lensPath(ctx, 32, 32, 16, 8);
      ctx.fill();
    } else if (badge === "6") {
      ctx.beginPath();
      regularPolygonPath(ctx, 32, 32, 26, 6);
      ctx.fill();
    } else if (badge === "-6") {
      // Hollow hexagon frame enclosing a solid 3-fold triangle (ITA bar-6).
      ctx.lineWidth = 5.5;
      ctx.beginPath();
      regularPolygonPath(ctx, 32, 32, 26, 6);
      ctx.stroke();
      ctx.beginPath();
      regularPolygonPath(ctx, 32, 34, 14, 3);
      ctx.fill();
    }
  }
  const tex = new THREE.CanvasTexture(c);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

export function markers(dots, filter = null) {
  const group = new THREE.Group();
  const list = Array.isArray(dots) ? dots : [];
  const buckets = new Map();
  const kinds = new Set();
  for (const d of list) {
    if (!Array.isArray(d) || d.length < 4) continue;
    const kind = typeof d[4] === "string" && d[4] ? d[4] : "dots";
    kinds.add(kind);
    const rawSize = Number(d[5]) > 0 ? Number(d[5]) : 1.5;
    const symbol = typeof d[6] === "string" ? d[6] : "";
    const badge = kind === "centres" ? "centre" : (SYM_BADGES.has(symbol) ? symbol : "");
    const bKey = kind + "|" + rawSize + "|" + badge + "|" + symbol;
    if (!buckets.has(bKey)) buckets.set(bKey, { kind, rawSize, symbol, badge, items: [] });
    buckets.get(bKey).items.push(d);
  }
  const c = new THREE.Color();
  for (const b of buckets.values()) {
    const n = b.items.length;
    const pos = new Float32Array(n * 3), col = new Float32Array(n * 3);
    b.items.forEach((d, i) => {
      pos.set([d[0], d[1], -d[2]], i * 3);
      c.set(d[3]).convertSRGBToLinear();
      col.set([c.r, c.g, c.b], i * 3);
    });
    const g = new THREE.BufferGeometry();
    g.setAttribute("position", new THREE.BufferAttribute(pos, 3));
    g.setAttribute("color", new THREE.BufferAttribute(col, 3));
    const tex = markerBadgeTexture(b.badge);
    const worldSize = Number((b.rawSize * MARKER_SCALE).toFixed(4));
    const mat = new THREE.PointsMaterial({
      size: worldSize,
      map: tex || null,
      transparent: Boolean(tex),
      alphaTest: tex ? 0.2 : 0,
      vertexColors: true,
      sizeAttenuation: true,
      depthWrite: false,
    });
    const p = new THREE.Points(g, mat);
    p.renderOrder = b.kind === "axes" ? 3 : 2;
    p.visible = !filter || filter === "all" || b.kind === filter;
    p.userData = {
      kind: b.kind,
      rawSize: b.rawSize,
      worldSize,
      symbol: b.symbol,
      badge: b.badge,
      count: n,
      ownedMap: Boolean(tex),
    };
    group.add(p);
  }
  group.userData = { kind: "markers", filter: filter || "all", kinds: [...kinds], total: list.length };
  group.setKindFilter = (nextFilter = null) => {
    const f = !nextFilter || nextFilter === "all" ? null : nextFilter;
    group.userData.filter = f || "all";
    for (const child of group.children) {
      child.visible = !f || (child.userData && child.userData.kind === f);
    }
  };
  return group;
}

function frameEdges(voxels, x0, x1, y0, y1, z0, z1) {
  for (let x = x0; x <= x1; x++) for (let y = y0; y <= y1; y++) for (let z = z0; z <= z1; z++) {
    const edges = (x === x0 || x === x1) + (y === y0 || y === y1) + (z === z0 || z === z1);
    if (edges >= 2) voxels.set(x, y, z, "frame");
  }
}

// A symmetry world: its build space on a floor with a tier-coloured border, a glass frame for a build space above the ground, its name, its markers and a portal back to the hall.
export function buildWorld(voxels, area, lessons) {
  const r = area.region;
  const [sx, sy, sz] = r.size;
  const gy = r.ground;
  const tier = Math.min(area.tier, 4);
  for (let x = -1; x <= sx; x++) for (let z = -1; z <= sz; z++) {
    const edge = x === -1 || x === sx || z === -1 || z === sz;
    let kind = "floor";
    if (edge) kind = "border_" + tier;
    else if (r.cell && (Math.floor(x / r.cell[0]) + Math.floor(z / r.cell[2])) % 2 === 1) kind = "floor_alt";
    voxels.set(x, 0, z, kind);
  }
  if (gy > 1) frameEdges(voxels, -1, sx, gy - 1, gy + sy, -1, sz);
  const cx = Math.floor(sx / 2);
  const place = { id: area.id, name: area.name, area, region: r, spawn: [cx, 1, -6], yaw: 0, portals: new Map(), objects: [ground()], clickables: [] };
  // The portal back, south of the build space, and its plaque.
  voxels.set(cx, 1, -9, "teleporter");
  place.portals.set(key(cx, 1, -9), "portal_hall");
  place.objects.push(put(sign({ title: "Portal Hall", body: "Punch the portal (left-click) to go back.", w: 2.4, h: 1, px: 160 }), cx, 2.6, -9.5, "n"));
  // The world's name over its south edge.
  const unlocked = lessons.unlocked(area);
  const title = sign({
    title: area.name, meta: (area.hidden ? "Symmetry: hidden" : "Symmetry " + area.symbol) + " · tier " + area.tier,
    body: unlocked ? "Build inside the border: every block is copied by the symmetry." : "Building here opens at tier " + area.tier + ": answer the quiz of the places you have unlocked.",
    w: 6, h: 1.8, bar: TIER_COLOURS[tier], px: 140,
  });
  // At eye level to the left of where players arrive, read from the south, so it never hides the build space.
  place.objects.push(put(title, cx - 6, 2.4, -4, "s"));
  place.markers = markers(area.dots);
  return place;
}
