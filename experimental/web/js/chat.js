// Prism's chat window, as in the game (tutor_window.lua): bubbles, suggested questions for the player's tier, the conversation remembered until "New chat". When live AI is configured on the server, questions go to the chat endpoint; when running statically, offline, or without an API key, Prism answers warmly from the museum's own lesson data.
import { el, webText } from "./ui.js";

const OFFLINE_MYSTERY_REPLY =
  "The **Mystery Lab** keeps its symmetry secret so you can crack the case yourself! "
  + "Press **K** to fly inside, right-click to place an asymmetric cluster of blocks away from the centre, "
  + "count all the copies, and look for rotation axes or mirror planes — then press **Q** to test your deduction!";

const GALLERY3_NOTES = [
  {
    id: "copper",
    subs: ["copper"],
    syms: ["fcc"],
    text: "**Copper (Cu)**: face-centred cubic (**Fm-3m**, point group **m-3m**), where atoms pack as tightly as identical spheres can in cubic close packing — visit Gallery 3 and punch its gold clue crystal to count each atom's nearest neighbours!",
  },
  {
    id: "iron",
    subs: [],
    syms: ["iron", "bcc"],
    text: "**Iron (Fe)**: body-centred cubic (**Im-3m**, point group **m-3m**), with an identical iron atom at the cube corners and right at the body centre — visit Gallery 3 and punch its gold clue crystal to test your neighbour count!",
  },
  {
    id: "rocksalt",
    subs: ["rock salt", "halite"],
    syms: ["nacl", "salt"],
    text: "**Rock salt (NaCl, halite)**: face-centred cubic (**Fm-3m**, point group **m-3m**), with alternating sodium and chloride ions along every cube edge — visit Gallery 3 and punch its gold clue crystal to count the opposite-ion neighbours!",
  },
  {
    id: "cscl",
    subs: ["caesium", "cesium"],
    syms: ["cscl"],
    text: "**Caesium chloride (CsCl)**: primitive cubic (**Pm-3m**, NOT body-centred, because the corner and centre hold different ion species!) — visit Gallery 3 and punch its gold clue crystal to count the surrounding chloride ions!",
  },
  {
    id: "perovskite",
    subs: ["perovskite", "titanium", "strontium"],
    syms: ["srtio3"],
    text: "**Perovskite (SrTiO3)**: cubic **Pm-3m**, nesting titanium inside an oxygen octahedron with strontium at the corners — visit Gallery 3 and punch its gold clue crystal to test the coordination!",
  },
  {
    id: "diamond",
    subs: ["diamond"],
    syms: ["fd-3m"],
    text: "**Diamond (C)**: cubic space group **Fd-3m** (with diamond glide planes), where every carbon atom sits at a tetrahedral **-43m** site — visit Gallery 3 and punch its gold clue crystal to check its bond count!",
  },
];

const HISTORY_NOTES = [
  { keys: ["steno", "1669"], text: "**Nicolas Steno (1669)**: discovered the law of constancy of interfacial angles — quartz faces may grow fat or slender, yet the angles between matching faces stay constant! Walk along Gallery 2 to see his display." },
  { keys: ["hauy", "haüy", "calcite", "1781", "1784"], text: "**René-Just Haüy (1781–1784)**: after a dropped calcite prism shattered into smooth rhombohedral cleavage shards, Haüy showed how stacking identical tiny building blocks produces flat crystal faces!" },
  { keys: ["hessel", "1830"], text: "**Johann Hessel (1830)**: proved that periodic crystals in 3D allow exactly **32** crystallographic point groups." },
  { keys: ["bravais", "1848"], text: "**Auguste Bravais (1848)**: proved there are exactly **14** distinct three-dimensional lattices." },
  { keys: ["fedorov", "schoenflies", "barlow", "1891"], text: "**Fedorov & Schoenflies (1891)** (and Barlow, 1894): independently enumerated all **230** three-dimensional crystallographic space groups!" },
  { keys: ["laue", "1912"], text: "**Max von Laue (1912)**: with Friedrich and Knipping, shone X-rays through crystals and captured sharp diffraction spots — proving both that X-rays are waves and that crystals are periodic atomic arrays!" },
  { keys: ["bragg", "1913", "1915"], text: "**W. H. & W. L. Bragg (1913)**: formulated Bragg's law (**2 d sin(theta) = n * lambda**) and solved the first atomic crystal structures, including rock salt (NaCl) and diamond!" },
  { keys: ["franklin", "gosling", "photo 51", "dna", "1953", "hodgkin", "1964"], text: "**X-rays & Molecules of Life (1953–1964)**: Rosalind Franklin and Raymond Gosling's Photo 51 revealed DNA's helical diffraction cross, and Dorothy Crowfoot Hodgkin won the 1964 Nobel Prize for solving penicillin and vitamin B12!" },
  { keys: ["shechtman", "1982", "2011"], text: "**Dan Shechtman (1982)**: observed 10-fold diffraction spots from an Al-Mn **quasicrystal** — ordered yet non-periodic, earning the 2011 Nobel Prize in Chemistry! Read **Shechtman's Impossible Spot** via **B** (Books / Help)." },
];

function hasAnySub(s, list) {
  return list.some((x) => s.includes(x));
}

function hasWord(s, w) {
  const esc = w.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  return new RegExp("(^|[^a-z0-9])" + esc + "([^a-z0-9]|$)", "i").test(s);
}

function hasAnyWord(s, list) {
  return list.some((w) => hasWord(s, w));
}

function hasSymbol(s, sym) {
  let pos = 0;
  while (pos < s.length) {
    const i = s.indexOf(sym, pos);
    if (i < 0) return false;
    const before = i > 0 ? s[i - 1] : "";
    const after = i + sym.length < s.length ? s[i + sym.length] : "";
    if (!/[a-z0-9_/-]/i.test(before) && !/[a-z0-9_/-]/i.test(after)) return true;
    pos = i + 1;
  }
  return false;
}

function hasAnySymbol(s, list) {
  return list.some((sym) => hasSymbol(s, sym));
}

function glossaryBody(data, prefix) {
  const low = prefix.toLowerCase();
  for (const g of (data && data.glossary) || []) {
    if (String(g).toLowerCase().startsWith(low)) {
      return String(g).slice(prefix.length).trim();
    }
  }
  return null;
}

function findRegion(data, ctx) {
  const regions = (data && data.regions) || [];
  if (ctx && ctx.areaId) {
    const byId = regions.find((r) => r.id === ctx.areaId);
    if (byId) return byId;
  }
  const pl = String((ctx && ctx.place) || "").trim().toLowerCase();
  if (!pl) return null;
  return regions.find((r) => r.name.toLowerCase() === pl || r.id === pl) || null;
}

function explainRegionOffline(area, tier) {
  if (!area) return null;
  if (area.hidden || area.id === "mystery_lab") return OFFLINE_MYSTERY_REPLY;
  const sym = !area.hidden && area.symbol ? " (" + area.symbol + ")" : "";
  const g = area.guide;
  const parts = [];
  if (g && g.what) {
    parts.push("**" + area.name + sym + "**: " + webText(g.what));
    if (g.see) parts.push(webText(g.see));
    if (g.example) parts.push("In the real world: " + webText(g.example));
  } else {
    const keys = Object.keys(area.explain || {}).map(Number).sort((a, b) => a - b);
    const chosen = keys.filter((k) => k <= tier).pop() ?? keys[0];
    const lines = ((chosen !== undefined && area.explain && area.explain[String(chosen)]) || []).slice(0, 2).map(webText);
    parts.push("**" + area.name + sym + "**: " + lines.join(" "));
  }
  parts.push("Press **G** for the full guide, **M** to toggle symmetry markers, or **Q** when you are ready for the quiz!");
  return parts.join(" ");
}

// Client-side offline matcher grounded in data/crystalminer.json (worlds, glossary, Gallery 3 exhibits, books, suggestion chips, and Mystery Lab zero-spoiler guard).
export function offlineReply(question, ctx = {}, data = null) {
  const q = String(question || "").trim().toLowerCase();
  const tier = Math.max(0, Math.min(4, Math.floor(Number(ctx.tier) || 0)));
  const area = findRegion(data, ctx);

  if (!q) {
    return "Ask me anything about symmetry, crystals, or this museum — or click one of the suggested question buttons below!";
  }

  // 1. Spoiler-free Mystery Lab refusal.
  if (hasAnySub(q, ["mystery", "hidden symmetry", "secret symmetry"])
    || (hasAnySub(q, ["hidden", "secret"]) && hasAnySub(q, ["lab", "world", "room", "symmetry", "group"]))) {
    return OFFLINE_MYSTERY_REPLY;
  }

  // 2. "Explain this world" / where the learner is standing right now.
  const hereChip = String((data && data.tutor && data.tutor.here) || "Explain this world").toLowerCase();
  if (q === hereChip || hasAnySub(q, ["explain this", "this world", "this room", "this place", "where am i", "what is this place"])) {
    if (area) return explainRegionOffline(area, tier);
    return "You are exploring the **Museum of Crystals and Symmetry**! Head west to the **Workshop** for the hands-on Try-it Pad, north through **Galleries 1 to 3** into the **Portal Hall** for all 23 symmetry worlds, or press **G** for a guide, **I** for your progress board, and **B** for the 14-book library!";
  }

  // 3. Gallery 3 crystal exhibits.
  for (const spec of GALLERY3_NOTES) {
    if ((spec.subs.length && hasAnySub(q, spec.subs)) || (spec.syms.length && hasAnySymbol(q, spec.syms))) {
      return spec.text;
    }
  }

  // 4. Named symmetry world lookup (skips hidden Mystery Lab).
  for (const a of (data && data.regions) || []) {
    if (!a.hidden && a.id !== "mystery_lab") {
      if (q.includes(a.name.toLowerCase()) || q.includes(a.id.replace(/_/g, " "))) {
        return explainRegionOffline(a, tier);
      }
    }
  }

  // 5. All 15 Tier 0-4 suggestion chips + core crystallography topics.
  if (hasAnySub(q, ["mirror", "reflect"]) && hasAnySub(q, ["inversion", "invert"])) {
    return "A **mirror plane (m)** reflects across a flat sheet, flipping left and right across that plane. An **inversion centre (-1)** sends every point (x, y, z) straight through one centre point to (-x, -y, -z) — flipping up/down, east/west, and north/south all at once! Try levers **M** and **I** at the Workshop Try-it Pad to compare them.";
  }

  if (hasAnySub(q, ["glide"])) {
    const gl = (glossaryBody(data, "Glide plane:") || "reflect, then translate parallel to the plane by half a repeat").replace(/\.$/, "");
    return "**Glide plane vs mirror**: a plain mirror reflects straight across a plane, whereas a **glide plane** reflects AND slides forward along the plane — like left-right footprints in snow (" + gl + "). Visit **Glide Hall (Pa)** or **Glide Tiles (pgg)** to see one in action!";
  }

  if ((hasAnySub(q, ["mirror"]) && hasAnySub(q, ["combin", "two", "three", "together", "meet"])) || hasAnySymbol(q, ["mm2", "mmm"])) {
    return "When two **mirror planes** meet at an angle, combining them creates a rotation by **twice** that angle! Two mirrors at 90° create a 2-fold axis (**mm2**, Twin Mirrors), and three perpendicular mirrors create **mmm** (Orthorhombic Cube) with three 2-fold axes and an inversion centre.";
  }

  if (hasAnySymbol(q, ["2/m"]) || hasAnySub(q, ["two over m", "monoclinic"])) {
    return "**2/m** (say 'two over m') means a **2-fold rotation axis** with a **mirror plane** perpendicular to it ('/' means perpendicular). Put those two together and an **inversion centre (-1)** appears automatically where the axis meets the mirror — fly into **Monoclinic Cube** to see all 4 copies!";
  }

  if (hasAnySymbol(q, ["48", "m-3m"])) {
    return "**Why 48 copies in m-3m?** A cube has **24** proper rotations that map it onto itself, and combining every one of those with inversion (or mirrors) doubles the count to **48 operations** — the highest point symmetry a crystal can have! Copper, iron, and rock salt share **m-3m**; try placing one block in **Kaleidoscope**.";
  }

  if (hasAnySub(q, ["fivefold", "5-fold", "five-fold", "pentagon", "restriction", "quasicrystal", "sixfold", "6-fold", "impossible"])) {
    const gl = glossaryBody(data, "Crystallographic restriction:") || "a lattice can only have 1-, 2-, 3-, 4- or 6-fold rotation axes.";
    return "**Why no fivefold axis?** By the crystallographic restriction, " + gl + " Regular pentagons leave gaps when tiling space periodically, and on our cubic block grid 60° (6-fold) turns land between square blocks at √3/2 — while Dan Shechtman's **quasicrystals** allow 5-fold order without periodic repetition! Visit **Impossible Room** or open **L** in the Free Lab.";
  }

  if (hasAnySub(q, ["rotoinversion", "bar four", "bar three", "bar six"]) || hasAnySymbol(q, ["-4", "-3", "-6"])) {
    const gl = glossaryBody(data, "Rotoinversion:") || "a rotation followed by an inversion, written -n (-1, -3, -4, -6).";
    return "**Rotoinversion**: " + gl + " In **-4** (Rotoinversion Room), turning 90° and inverting twice makes a plain 2-fold axis without a plain 4-fold or -1; in **-3** (Bar-Three Room), you get both a 3-fold axis and -1!";
  }

  if (hasAnySub(q, ["screw", "spiral"]) || hasAnySymbol(q, ["2_1", "4_1", "4_3", "3_1", "3_2"])) {
    const gl = glossaryBody(data, "Screw axis:") || "rotate, then translate along the axis by a fraction of a cell.";
    return "**Screw axis**: " + gl + " Because it shifts along a repeating lattice, screw axes only appear in crystals — like **2_1** staircases in **Screw Hall**, **4_1** spirals in **Spiral Tower**, and left/right **3_1** or **3_2** helices in quartz!";
  }

  if (hasAnySub(q, ["space group"]) || hasAnySymbol(q, ["230", "231", "fm-3m", "im-3m", "pm-3m"])) {
    return "A **space group** is the full 3D symmetry recipe of a crystal: it combines a **Bravais lattice** with point operations, screw axes, and glide planes. There are exactly **230** space groups (telling apart copper **Fm-3m**, iron **Im-3m**, and caesium chloride **Pm-3m** even though all share point group **m-3m**) — explore **Gallery 3**!";
  }

  if (hasAnySub(q, ["point group", "crystal class"]) || hasAnySymbol(q, ["32"])) {
    const gl = glossaryBody(data, "Point group:") || "the set of all symmetry operations of an object that leave one point fixed.";
    return "**Point group**: " + gl + " Crystals have exactly **32** crystallographic point groups, and **25** fit our cubic block grid. At Tier 4, build any motif in **Free Lab** and press **X** to detect its exact point group!";
  }

  if (hasAnySub(q, ["twofold", "2-fold", "two-fold", "half turn", "half-turn"])) {
    return "A **2-fold rotation axis (2)** copies every block half a turn — **180°** — around the axis, so two half turns bring you back to the start. Unlike a mirror, it keeps left and right handedness the same! Try building a propeller blade in **Twofold Yard**.";
  }

  if (hasAnySub(q, ["inversion", "invert", "bar one"]) || hasAnySymbol(q, ["-1"])) {
    const gl = glossaryBody(data, "Inversion centre:") || "written -1 (say 'bar one'). Sends (x, y, z) to (-x, -y, -z).";
    return "**Inversion (-1)**: " + gl + " Up becomes down, east becomes west, and north becomes south — and like a mirror, it swaps left- and right-handed shapes! Fly into **Inversion Core** (press **K**) to build near a corner.";
  }

  if (hasAnySub(q, ["repeat", "unit cell"])) {
    const gl = glossaryBody(data, "Unit cell:") || "the repeating box of a crystal. Copying it along the lattice translations fills space.";
    return "**Why crystals repeat**: atoms settle into their lowest-energy arrangement, forming one tiny **unit cell** — " + gl + " Visit **Translation Hall** to watch one build echo across 27 unit cells!";
  }

  if (hasAnySub(q, ["lattice"])) {
    const gl = glossaryBody(data, "Lattice:") || "an infinite array of points, each with identical surroundings.";
    return "**Lattice**: " + gl + " In 3D there are exactly **14 Bravais lattices**. Step into **Translation Hall** to build inside a 3×3×3 lattice, or visit **Gallery 3** to compare primitive, body-centred, and face-centred crystals!";
  }

  if (hasAnySub(q, ["what is symmetry", "symmetry operation", "symmetry element"])) {
    const op = glossaryBody(data, "Symmetry operation:") || "a move that leaves an object indistinguishable from how it started.";
    const elem = glossaryBody(data, "Symmetry element:") || "the point, line or plane an operation acts about.";
    return "**Symmetry** is the language of repeating patterns! A **symmetry operation** is " + op + " A **symmetry element** is " + elem + " Start in **Gallery 1** to spot all four moves, then test them yourself at the **Workshop Try-it Pad**.";
  }

  if (hasAnySub(q, ["mirror", "reflect"])) {
    const gl = glossaryBody(data, "Mirror plane:") || "written m. It swaps left- and right-handed shapes.";
    return "**Mirror plane (m)**: " + gl + " Place a block off the blue dotted sheet in **Mirror Plaza** to see its twin appear — or place one right on the plane to watch it stay single!";
  }

  if (hasAnySub(q, ["chiral", "handed", "left hand", "right hand", "enantiomorph"])) {
    const gl = glossaryBody(data, "Chiral:") || "a shape that cannot be moved to match its own mirror image, like a hand.";
    return "**Chirality**: a chiral shape is " + gl + " Build a 3D corner with three unequal arms (east, north, and up) at the **Workshop Try-it Pad** and punch lever **M** or **I** to make an opposite-handed twin!";
  }

  if (hasAnySub(q, ["plane group", "wallpaper", "tiling", "tile garden"]) || hasAnySymbol(q, ["pmm", "pgg", "p4g", "p4"])) {
    const gl = glossaryBody(data, "Plane group:") || "the symmetry of a repeating pattern on a flat surface; 12 of the 17 fit a square grid.";
    return "**Plane groups**: " + gl + " Explore Tier 4's four Tile Gardens (**Mirror Tiles pmm**, **Glide Tiles pgg**, **Pinwheel Tiles p4**, and **Weave Tiles p4g**)!";
  }

  if (hasAnySub(q, ["fourfold", "4-fold", "four-fold"]) || hasAnySymbol(q, ["4mm"])) {
    return "A **4-fold axis (4)** turns copies by **90°** (four quarter turns make a full circle — visit **Fourfold Tower**). Add mirrors through the axis and you get **4mm** (**Square Court**), producing 8 copies!";
  }

  if (hasAnySub(q, ["threefold", "3-fold", "three-fold", "diagonal"])) {
    return "A **3-fold axis (3)** turns copies by **120°** — three turns complete the circle! On a cube it runs straight along the body diagonal, cycling (x, y, z) to (z, x, y). Fly into **Diagonal Cube** to try it!";
  }

  if (hasAnySub(q, ["hermann", "mauguin", "notation", "symbol"])) {
    const gl = glossaryBody(data, "Hermann-Mauguin symbol:") || "the standard short name of a group, such as 4mm or 2/m.";
    return "**Hermann-Mauguin notation**: " + gl + " Numbers (2, 3, 4, 6) are rotation axes, **m** is a mirror, and **-n** is rotoinversion. Press **B** (Books / Help) and open **Hermann-Mauguin Without Tears** for a pocket decoder!";
  }

  // 6. History & X-ray pioneers.
  for (const h of HISTORY_NOTES) {
    if (hasAnySub(q, h.keys)) return h.text;
  }

  // 7. Direct glossary heading match.
  for (const g of (data && data.glossary) || []) {
    const colon = String(g).indexOf(":");
    if (colon > 0) {
      const term = String(g).slice(0, colon).trim();
      if (term.length >= 4 && q.includes(term.toLowerCase())) {
        return "**" + term + "**: " + String(g).slice(colon + 1).trim();
      }
    }
  }

  // 8. Controls, navigation, books, and quizzes.
  if (hasAnySub(q, ["control", "fly", "fast", "walk", "move", "key", "guide", "map", "waypoint", "warp", "teleport", "lost", "support", "help", "tier", "unlock", "quiz", "book", "library", "marker"])) {
    return "**Browser controls**: walk with **W A S D**, look with the mouse, press **K** to fly (**Space** up, **Shift** down), and **J** for fast mode. Press **G** for this place's guide, **Q** for its quiz, **I** for your progress board & world travel, **B** for the 14-book library & campus waypoints, **H** for the Portal Hall, **M** to toggle markers, **X** to detect your build's symmetry, and **L** in the Free Lab!";
  }

  if (hasAnySub(q, ["rotation", "axis", "axes"])) {
    const gl = glossaryBody(data, "n-fold rotation axis:") || "rotating by 360/n degrees leaves the object unchanged.";
    return "**Rotation axes**: " + gl + " Rotations are proper symmetries — they never swap left and right handedness! Visit **Twofold Yard (2)**, **Fourfold Tower (4)**, or **Diagonal Cube (3)**.";
  }

  // 9. Warm greetings & thanks.
  if (hasAnyWord(q, ["hi", "hello", "hey", "ciao", "greetings", "howdy"])) {
    return "Hi there! I'm **Prism** — my crystal notes work right here in your browser even offline. Click one of the suggested questions below, or ask me about mirrors, inversion, lattices, any symmetry world, Gallery 3 crystals, or controls!";
  }
  if (hasAnyWord(q, ["thanks", "thank", "thx", "cheers"])) {
    return "You're very welcome! Keep experimenting in the galleries and worlds — press **P** anytime you want a crystal note, or **B** to browse all 14 field guides.";
  }

  return "I'm answering from my built-in museum notes right now! Ask me about **mirrors, rotations, inversion, rotoinversion, lattices, unit cells, screw axes, glide planes, point & space groups**, any **Gallery 3 crystal**, or any **symmetry world** — or click one of the question chips below (press **G** for this place's guide, or **B** for the 14-book library)!";
}

function shouldUseOfflineFallback(status, out) {
  if (!out || typeof out !== "object") return true;
  if (out.answer) return false;
  if (status === 404 || status === 405 || status === 501 || status === 503 || status === 504) return true;
  if (status === 200 && !out.error) return true;
  const err = String(out.error || "");
  return /not set up|could not be reached|unavailable/i.test(err);
}

export class Chat {
  constructor(tutor, { data = null, context, onClose, onAsked, onAnswered, onFailed }) {
    this.t = tutor;
    this.data = data;
    this.context = context;             // () => { tier, place, areaId, inWorld }
    this.onClose = onClose;
    this.onAsked = onAsked;
    this.onAnswered = onAnswered;
    this.onFailed = onFailed;
    this.root = document.getElementById("chat");
    this.msgs = [];
    try { this.msgs = JSON.parse(sessionStorage.getItem("crystalminer:chat") || "[]"); } catch { this.msgs = []; }
    this.waiting = false;
    this.notice = null;
    this.service = null;
  }

  isOpen() { return !this.root.hidden; }

  open(question) {
    this.root.hidden = false;
    this.render();
    if (question) this.ask(question);
  }

  close() {
    if (this.root.hidden) return;
    this.root.hidden = true;
    this.onClose();
  }

  remember() { try { sessionStorage.setItem("crystalminer:chat", JSON.stringify(this.msgs.slice(-40))); } catch { /* ignore */ } }

  // **bold** in the model's answer is kept; everything else is text.
  rich(text) {
    const p = el("p");
    String(text).split(/(\*\*(?:[^*]|\*(?!\*))+\*\*)/).forEach((part) => {
      if (part.startsWith("**") && part.endsWith("**")) p.append(el("b", {}, part.slice(2, -2)));
      else p.append(document.createTextNode(part.replace(/^#+\s*/gm, "").replace(/`/g, "")));
    });
    return p;
  }

  bubble(role, text, extra = "") {
    const who = role === "user" ? "You" : this.t.name;
    return el("div", { class: "msg " + role + " " + extra },
      el("img", { src: role === "user" ? "textures/tutor_user.png" : "textures/tutor_icon.png", alt: "" }),
      el("div", { class: "bubble" }, role === "user" ? null : el("div", { class: "who" }, who), role === "user" ? el("p", {}, text) : this.rich(text)));
  }

  render() {
    const ctx = this.context();
    const list = el("div", { class: "msgs" },
      this.bubble("assistant", this.t.welcome.replace("%s", "there")),
      ...this.msgs.map((m) => this.bubble(m.role === "error" ? "assistant" : m.role, m.text, m.role === "error" ? "error" : "")),
      this.waiting ? this.bubble("assistant", this.t.thinking, "thinking") : null,
      this.notice ? this.bubble("assistant", this.notice, "error") : null);
    const tier = Math.max(0, Math.min(4, ctx.tier));
    const sugg = [...(this.t.suggestions[String(tier)] || this.t.suggestions["0"])];
    if (ctx.inWorld) sugg[0] = this.t.here;
    const input = el("input", { type: "text", maxlength: String(this.t.max_chars), placeholder: "Ask Prism about symmetry, crystals or this museum...", autocomplete: "off" });
    input.addEventListener("keydown", (e) => {
      e.stopPropagation();
      if (e.key === "Enter") this.ask(input.value);
      if (e.key === "Escape") this.close();
    });
    this.root.replaceChildren(el("div", { class: "chatbox" },
      el("aside", {},
        el("img", { class: "avatar", src: "textures/tutor_avatar.png", alt: "Prism" }),
        el("h2", {}, this.t.name), el("p", { class: "role" }, this.t.role), el("p", {}, this.t.about),
        el("p", {}, el("b", {}, "Your tier: "), String(ctx.tier)), el("p", {}, el("b", {}, "You are in: "), ctx.place),
        el("button", { onclick: () => { if (!this.waiting) { this.msgs = []; this.notice = null; this.remember(); this.render(); } } }, "New chat"),
        el("button", { class: "secondary", onclick: () => this.close() }, "Close (Esc)")),
      el("section", {}, list,
        el("div", { class: "suggest" }, ...sugg.map((s) => el("button", { onclick: () => this.ask(s) }, s))),
        el("div", { class: "ask" }, input, el("button", { class: "send", onclick: () => this.ask(input.value) }, "Send")),
        el("p", { class: "note" }, this.t.disclaimer + (this.service ? " Powered by " + this.service + "." : "")))));
    list.scrollTop = list.scrollHeight;
    if (!this.waiting) setTimeout(() => input.focus(), 30);
  }

  async ask(text) {
    text = String(text || "").trim();
    if (!text || this.waiting) return;
    if (text.length > this.t.max_chars) { this.notice = "That is too long for the tutor. Please keep it under " + this.t.max_chars + " characters."; this.render(); return; }
    const ctx = this.context();
    // Answered questions only, each with its answer, the last few (tutor.lua's chat_request does the same on the server).
    const history = [];
    for (let i = 0; i + 1 < this.msgs.length; i++) {
      if (this.msgs[i].role === "user" && this.msgs[i + 1].role === "assistant") history.push(this.msgs[i], this.msgs[i + 1]);
    }
    this.msgs.push({ role: "user", text });
    this.waiting = true;
    this.notice = null;
    this.render();
    this.onAsked(text);
    let answer = null, error = null;
    try {
      const chatEndpoint = ["api", "chat.php"].join("/");
      const res = await fetch(chatEndpoint, {
        method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ question: text, history: history.slice(-this.t.history), tier: ctx.tier, place: ctx.place }),
      });
      const out = await res.json().catch(() => ({}));
      if (out.answer) {
        answer = out.answer;
        this.service = out.service || this.service;
      } else if (shouldUseOfflineFallback(res.status, out)) {
        answer = offlineReply(text, ctx, this.data);
        this.service = "offline museum notes";
      } else {
        error = out.error || "Prism is taking a short breather — try again in a moment.";
      }
    } catch {
      answer = offlineReply(text, ctx, this.data);
      this.service = "offline museum notes";
    }
    this.waiting = false;
    if (answer) { this.msgs.push({ role: "assistant", text: answer }); this.onAnswered(text, answer); }
    else { this.msgs.push({ role: "error", text: error }); this.onFailed(); }
    this.remember();
    if (this.isOpen()) this.render();
  }
}
