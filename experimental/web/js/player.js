// First-person movement, as in the game: W A S D to walk, the mouse to look, Space to jump (or rise while flying), Shift to sink while flying, K to fly, J to go fast. The player is a box 0.6 wide and 1.75 tall that cannot pass through blocks.
//
// Positions are the game's (x east, y up, z north). yaw 0 faces north; a larger yaw turns left, as in Luanti.

const HALF = 0.3, HEIGHT = 1.75, EYE = 1.6;
const GRAVITY = 26, JUMP = 8.2;
const WALK = 4.4, FAST = 10, FLY = 8, FLY_FAST = 22;

// See-through block kinds: drawn after opaque blocks, and rays pass through them.
export const CLEAR_KINDS = new Set(["frame", "glass", "crystalminer:frame", "crystalminer:roof_glass", "crystalminer:glass"]);

// Rounded voxel coordinates `dist` blocks ahead of `eye` along unit vector `dir` (init.lua place_in_air).
export function airTarget(eye, dir, dist = 3) {
  return [
    Math.round(eye[0] + dir[0] * dist),
    Math.round(eye[1] + dir[1] * dist),
    Math.round(eye[2] + dir[2] * dist),
  ];
}

// Camera position and angles facing Symmetry Gate Display A-D (init.lua face_display).
export function faceDisplayPose(gate, letter) {
  if (!gate || !Array.isArray(gate.displays) || !letter) return null;
  const d = gate.displays.find((x) => x.letter === letter);
  if (!d || !Array.isArray(d.look_at)) return null;
  const [lx, , lz] = d.look_at;
  const stand = [lx, 1, lz + 14];
  const eyeY = (stand[1] - 0.5) + EYE;
  const dx = lx - stand[0], dy = -2 - eyeY, dz = lz - stand[2];
  return {
    pos: stand,
    yaw: Math.atan2(stand[0] - lx, dz),
    pitch: Math.atan2(dy, Math.hypot(dx, dz)),
  };
}

// Pure voxel DDA raycast over a Map("x,y,z" -> kind). See-through blocks in CLEAR_KINDS are skipped.
export function raycastBlocks(blocks, from, dir, reach, groundEverywhere = true) {
  let x = Math.round(from[0]), y = Math.round(from[1]), z = Math.round(from[2]);
  const step = dir.map((d) => (d > 0 ? 1 : d < 0 ? -1 : 0));
  const next = [0, 1, 2].map((a) => {
    const c = [x, y, z][a];
    if (dir[a] === 0) return Infinity;
    const edge = c + 0.5 * step[a];
    return (edge - from[a]) / dir[a];
  });
  const delta = dir.map((d) => (d === 0 ? Infinity : Math.abs(1 / d)));
  let normal = [0, 0, 0];
  let t = 0;
  while (t <= reach) {
    const kind = blocks.get(x + "," + y + "," + z);
    if (kind && !CLEAR_KINDS.has(kind)) return { x, y, z, kind, normal, distance: t };
    if (!kind && y <= 0 && groundEverywhere) return { x, y, z, kind: "ground", normal, distance: t };
    const a = next[0] < next[1] ? (next[0] < next[2] ? 0 : 2) : (next[1] < next[2] ? 1 : 2);
    t = next[a];
    next[a] += delta[a];
    if (a === 0) x += step[0]; else if (a === 1) y += step[1]; else z += step[2];
    normal = [0, 0, 0];
    normal[a] = -step[a];
  }
  return null;
}

export class Player {
  constructor() {
    this.pos = [0, 1, 0];       // feet, at the centre of the box's base
    this.vel = [0, 0, 0];
    this.yaw = 0;
    this.pitch = 0;
    this.flying = false;
    this.fast = false;
    this.onGround = false;
  }

  place(pos, yaw) {
    this.pos = [pos[0], pos[1] - 0.5, pos[2]];   // standing on the block below: a block at y = 0 has its top at 0.5
    this.vel = [0, 0, 0];
    this.yaw = yaw || 0;
    this.pitch = 0;
  }

  eye() { return [this.pos[0], this.pos[1] + EYE, this.pos[2]]; }

  // Unit vector the player looks along, in game coordinates.
  look() {
    const c = Math.cos(this.pitch);
    return [-Math.sin(this.yaw) * c, Math.sin(this.pitch), Math.cos(this.yaw) * c];
  }

  turn(dx, dy) {
    this.yaw -= dx * 0.0025;
    this.pitch = Math.max(-1.55, Math.min(1.55, this.pitch - dy * 0.0025));
  }

  // Whether the player's box at `p` would overlap a solid block.
  blocked(p, voxels) {
    const x0 = Math.round(p[0] - HALF + 0.001), x1 = Math.round(p[0] + HALF - 0.001);
    const y0 = Math.round(p[1] + 0.001), y1 = Math.round(p[1] + HEIGHT - 0.001);
    const z0 = Math.round(p[2] - HALF + 0.001), z1 = Math.round(p[2] + HALF - 0.001);
    const box = [p[0] - HALF, p[1], p[2] - HALF, p[0] + HALF, p[1] + HEIGHT, p[2] + HALF];
    for (let x = x0; x <= x1; x++)
      for (let y = y0; y <= y1; y++)
        for (let z = z0; z <= z1; z++) if (voxels.collides ? voxels.collides(x, y, z, box) : voxels.solid(x, y, z)) return true;
    return false;
  }

  // Highest colliding surface Y inside the player's box at `p`, or null if none.
  supportTop(p, voxels) {
    const x0 = Math.round(p[0] - HALF + 0.001), x1 = Math.round(p[0] + HALF - 0.001);
    const y0 = Math.round(p[1] + 0.001), y1 = Math.round(p[1] + HEIGHT - 0.001);
    const z0 = Math.round(p[2] - HALF + 0.001), z1 = Math.round(p[2] + HALF - 0.001);
    const box = [p[0] - HALF, p[1], p[2] - HALF, p[0] + HALF, p[1] + HEIGHT, p[2] + HALF];
    let top = -Infinity;
    for (let x = x0; x <= x1; x++) {
      for (let y = y0; y <= y1; y++) {
        for (let z = z0; z <= z1; z++) {
          if (voxels.collides && voxels.blocks && voxels.shape) {
            const kind = voxels.blocks.get(x + "," + y + "," + z);
            if (!kind) {
              if (y <= 0 && box[1] < y + 0.5 && box[4] > y - 0.5) top = Math.max(top, y + 0.5);
              continue;
            }
            const shape = voxels.shape(kind, voxels.param2Of ? voxels.param2Of(x, y, z) : 0);
            if (shape === null) continue;
            if (shape === "full") {
              if (box[0] < x + 0.5 && box[3] > x - 0.5 && box[1] < y + 0.5 && box[4] > y - 0.5 && box[2] < z + 0.5 && box[5] > z - 0.5) {
                top = Math.max(top, y + 0.5);
              }
            } else {
              for (const b of shape) {
                if (box[0] < x + b[3] && box[3] > x + b[0] && box[1] < y + b[4] && box[4] > y + b[1] && box[2] < z + b[5] && box[5] > z + b[2]) {
                  top = Math.max(top, y + b[4]);
                }
              }
            }
          } else if (voxels.solid && voxels.solid(x, y, z)) {
            top = Math.max(top, y + 0.5);
          }
        }
      }
    }
    return top > -Infinity ? top : null;
  }

  // Whether a block at (x, y, z) would overlap the player, so it may not be placed there.
  occupies(x, y, z) {
    const p = this.pos;
    return x + 0.5 > p[0] - HALF && x - 0.5 < p[0] + HALF && y + 0.5 > p[1] && y - 0.5 < p[1] + HEIGHT
      && z + 0.5 > p[2] - HALF && z - 0.5 < p[2] + HALF;
  }

  update(dt, keys, voxels) {
    const f = (keys.KeyW ? 1 : 0) - (keys.KeyS ? 1 : 0);
    const s = (keys.KeyD ? 1 : 0) - (keys.KeyA ? 1 : 0);
    const speed = this.flying ? (this.fast ? FLY_FAST : FLY) : (this.fast ? FAST : WALK);
    // Forward along the ground (yaw only) and right, in game coordinates.
    const fx = -Math.sin(this.yaw), fz = Math.cos(this.yaw);
    const rx = Math.cos(this.yaw), rz = Math.sin(this.yaw);
    let mx = fx * f + rx * s, mz = fz * f + rz * s;
    const len = Math.hypot(mx, mz);
    if (len > 0) { mx = (mx / len) * speed; mz = (mz / len) * speed; }
    this.vel[0] = mx;
    this.vel[2] = mz;
    if (this.flying) {
      this.vel[1] = ((keys.Space ? 1 : 0) - (keys.ShiftLeft || keys.ShiftRight ? 1 : 0)) * speed;
    } else {
      this.vel[1] -= GRAVITY * dt;
      if (keys.Space && this.onGround) this.vel[1] = JUMP;
      this.vel[1] = Math.max(this.vel[1], -40);
    }
    // Move one axis at a time, so the player slides along walls instead of sticking to them.
    this.onGround = false;
    for (const a of [0, 2, 1]) {
      const d = this.vel[a] * dt;
      if (d === 0) continue;
      const p = this.pos.slice();
      p[a] += d;
      if (!this.blocked(p, voxels)) { this.pos = p; continue; }
      // A small step (up to half a block) is climbed when walking, as on the stairs of a plinth.
      if (a !== 1 && this.onGroundBefore && !this.flying) {
        const top = this.supportTop(p, voxels);
        if (top !== null && top > this.pos[1] && top - this.pos[1] <= 0.55) {
          const up = [p[0], top, p[2]];
          if (!this.blocked(up, voxels)) { this.pos = up; continue; }
        }
      }
      if (a === 1) {
        if (d < 0) {
          this.onGround = true;
          // Rest exactly on the highest supporting collision box below.
          const top = this.supportTop(p, voxels);
          if (top !== null && top <= this.pos[1] + 0.001) {
            const landed = [this.pos[0], top, this.pos[2]];
            if (!this.blocked(landed, voxels)) this.pos = landed;
          }
        }
        this.vel[1] = 0;
      }
    }
    this.onGroundBefore = this.onGround || this.flying;
  }
}
