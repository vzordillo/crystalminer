// The screen around the 3D view: where you are, the "Next:" line, the hotbar, messages, and the panels (guide, quiz, progress board, prediction, Free Lab). Text is always set with textContent, never as HTML.

export function el(tag, attrs = {}, ...children) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (k === "class") e.className = v;
    else if (k.startsWith("on")) e.addEventListener(k.slice(2), v);
    else if (v !== undefined && v !== null && v !== false) e.setAttribute(k, v === true ? "" : v);
  }
  for (const c of children.flat()) if (c !== null && c !== undefined && c !== false) e.append(c instanceof Node ? c : document.createTextNode(String(c)));
  return e;
}

const $ = (id) => document.getElementById(id);

export class UI {
  constructor({ onClose, onOpen } = {}) {
    this.onClose = onClose || (() => {});
    this.onOpen = onOpen || (() => {});
    this.onDismiss = null;
    this.panel = $("panel");
    this.toastTimer = null;
  }

  isOpen() { return !this.panel.hidden; }

  open(title, body, { wide = false, buttons = [], onDismiss = null } = {}) {
    this.onOpen();
    this.onDismiss = onDismiss;
    this.panel.replaceChildren(el("div", { class: "card" + (wide ? " wide" : "") },
      el("h2", {}, title), body,
      el("div", { class: "buttons" }, ...buttons, el("button", { class: "secondary", onclick: () => this.close(true) }, "Close (Esc)"))));
    this.panel.hidden = false;
  }

  close(dismissed = true) {
    if (this.panel.hidden) return;
    this.panel.hidden = true;
    this.panel.replaceChildren();
    const dismiss = this.onDismiss;
    this.onDismiss = null;
    if (dismissed && dismiss) dismiss();
    this.onClose();
  }

  toast(text, kind = "", ms = 4200) {
    const t = $("toast");
    t.textContent = text;
    t.className = "show " + kind;
    clearTimeout(this.toastTimer);
    this.toastTimer = setTimeout(() => (t.className = ""), ms);
  }

  // The centred notice of a live exhibit load (exhibit_notice.lua): a title and a status line; null hides it.
  notice(title, status) {
    const n = $("notice");
    n.hidden = title === null;
    if (title !== null) n.replaceChildren(el("div", { class: "title" }, title), el("div", { class: "status" }, status || ""));
  }

  setPlace(name, sub) { $("place-name").textContent = name; $("place-sub").textContent = sub || ""; }
  setHint(text) { $("hint").textContent = text ? "Next: " + text : ""; }
  setLegend(on) { $("legend").hidden = !on; }

  hotbar(colours, selected, onSelect) {
    $("hotbar").replaceChildren(...colours.map((c, i) => el("div", {
      class: "slot" + (i === selected ? " on" : ""),
      title: c.replace("_", " "),
      onclick: onSelect ? () => onSelect(i) : undefined,
    }, el("img", { src: "textures/" + c + ".png", alt: c }), el("span", {}, i < 8 ? String(i + 1) : "⇧" + String(i - 7)))));
  }

  // The guide to a place (guides.lua), its explanation for the player's tier, and a note when it is locked.
  guide(area, guide, lessons, locked) {
    const hasPic = !(guide && guide.has_pic === false);
    const body = el("div", { class: "guide" + (hasPic ? "" : " single") });
    const text = el("div", { class: "text" });
    if (guide) {
      if (locked) text.append(el("p", { class: "warn" }, locked));
      text.append(el("p", {}, guide.what ? webText(guide.what) : ""), el("h3", {}, "What to do"));
      text.append(el("ol", {}, ...(guide.steps || []).map((s) => el("li", {}, webText(s)))));
      text.append(el("h3", {}, "What you will see"), el("p", {}, guide.see ? webText(guide.see) : ""));
      if (guide.example) text.append(el("h3", {}, "In the real world"), el("p", {}, webText(guide.example)));
      text.append(el("h3", {}, "The word for it"), el("p", {}, guide.word ? webText(guide.word) : ""));
    }
    const more = lessons.explanation(area);
    if (more.length) text.append(el("h3", {}, "For your tier"), el("ul", {}, ...more.map((l) => el("li", {}, webText(l)))));
    if (hasPic) {
      const pic = el("img", { class: "pic", src: "textures/guide_" + area.id + ".png", alt: "" });
      pic.onerror = () => { pic.remove(); body.classList.add("single"); };
      body.append(pic);
    }
    body.append(text);
    this.open(guide ? guide.title : area.name, body, { wide: true });
  }

  // One quiz question. A wrong option is greyed out and the hint shown; a right one shows why. onRight(question) runs once.
  quiz(title, q, onRight, { review = false, onDismiss = null } = {}) {
    const status = el("p", { class: "status" });
    const opts = el("div", { class: "options" });
    let done = false;
    q.options.forEach((o, i) => {
      const b = el("button", {
        onclick: () => {
          if (done || b.disabled) return;
          if (i === q.answer) {
            done = true;
            b.classList.add("right");
            status.className = "status right";
            status.textContent = "Right! " + (q.why || "");
            onRight(q, status);
          } else {
            b.disabled = true;
            status.className = "status wrong";
            status.textContent = "Not quite. " + (q.hint || "Take another look around the build space and trace what each symmetry operation does to one block.");
          }
        },
      }, o);
      opts.append(b);
    });
    this.open(title, el("div", { class: "quiz" }, review ? el("p", { class: "note" }, "Practice review — this question keeps your current tier.") : null,
      el("p", { class: "question" }, q.q), opts, status), { onDismiss });
  }

  // The progress board (the game's inventory screen): tier, questions left in each place, a button to go to each.
  progress(lessons, data, go, reset) {
    const p = lessons.progress;
    const rows = lessons.areas.map((a) => {
      const qs = lessons.questions(a, p.tier);
      if (qs.length === 0) return null;
      const done = qs.filter((q) => p.answered[q.id]).length;
      return el("tr", {}, el("td", {}, a.name), el("td", { class: done === qs.length ? "done" : "todo" }, done === qs.length ? "done" : done + " of " + qs.length),
        el("td", {}, el("button", { onclick: () => go(a.id) }, "Go there")));
    }).filter(Boolean);
    const rem = lessons.remaining();
    const remNote = rem === 0 ? "all questions for this tier complete!" : rem + " question" + (rem === 1 ? "" : "s") + " left";
    const body = el("div", {},
      el("p", {}, "Tier " + p.tier + ": " + (data.tiers[String(p.tier)] || "") + " (" + remNote + ")"),
      rows.length ? el("table", { class: "board" }, ...rows) : el("p", {}, "You have completed every quiz question! Explore any world freely, or try the building challenges in the Free Lab."),
      el("h3", {}, "All worlds"),
      el("div", { class: "worlds" }, ...data.regions.map((r) => el("button", { class: lessons.unlocked(r) ? "" : "locked", onclick: () => go(r.id), title: "Tier " + r.tier },
        r.name + " (" + r.symbol + ")"))));
    this.open("Your progress", body, { wide: true, buttons: [el("button", { class: "secondary", onclick: reset }, "Start again")] });
  }

  // A question with a few answers as buttons (the Try-it Pad's "could you turn it to match?"). choices: [[label, action], ...].
  choose(title, text, choices) {
    const body = el("div", { class: "quiz" }, ...String(text).split(/\n\n/).map((p) => el("p", {}, p)),
      el("div", { class: "options" }, ...choices.map(([label, action]) => el("button", { onclick: action }, label))));
    this.open(title, body);
  }

  // Predict before you see: how many blocks will one block become here?
  predict(onAnswer, onDismiss) {
    const input = el("input", { type: "number", min: "1", max: "999", value: "", placeholder: "How many?" });
    const status = el("p", { class: "status" });
    const clearStatus = () => {
      status.className = "status";
      status.textContent = "";
    };
    input.addEventListener("input", clearStatus);
    const go = () => {
      const raw = String(input.value ?? "").trim();
      const n = Number(raw);
      if (!raw) {
        status.className = "status wrong";
        status.textContent = "Take a guess first! Enter a whole number (1 or more), or press Esc to place your block right away.";
        input.focus();
        return;
      }
      if (!Number.isInteger(n) || n < 1) {
        status.className = "status wrong";
        status.textContent = "Please enter a whole number of 1 or more — your own block counts too!";
        input.focus();
        return;
      }
      if (n > 999) {
        status.className = "status wrong";
        status.textContent = "Try a whole number between 1 and 999.";
        input.focus();
        return;
      }
      this.onDismiss = null;
      onAnswer(n);
    };
    input.addEventListener("keydown", (e) => {
      e.stopPropagation();
      if (e.key === "Enter") go();
      else if (e.key === "Escape") { if (e.preventDefault) e.preventDefault(); this.close(true); }
    });
    this.open("Predict first", el("div", {},
      el("p", {}, "You are about to place your first block here! Counting your own block, how many blocks will appear in total once this world's symmetry copies it?"),
      input, status), { buttons: [el("button", { onclick: go }, "That many")], onDismiss });
    setTimeout(() => { if (!this.panel.hidden) input.focus(); }, 50);
  }

  // The Free Lab: choose its symmetry, check a build's symmetry, clear the lab, and view challenges.
  freeLab(groups, current, challenge, pick, detect, clear) {
    const systems = [...new Set(groups.map((g) => g.system))];
    const hexNote = el("p", { class: "note hex-note" },
      "Why 6-fold is off the cubic grid: real crystals DO allow 6-fold and -6 axes (such as emerald, snowflakes, and high-temperature quartz) because 60° and 120° triangles tile a hexagonal plane. On a cubic grid of 90° square blocks, a 60° turn lands at √3/2 ≈ 0.866 — right between block centres! That is why 25 of the 32 crystal point groups fit this cubic grid, while the 7 hexagonal groups (6, -6, 6/m, 622, 6mm, -62m, 6/mmm) require a hexagonal lattice.");
    hexNote.hidden = true;
    const hexBtn = el("button", {
      class: "secondary hex-info",
      onclick: () => {
        hexNote.hidden = !hexNote.hidden;
      },
    }, "6 (hexagonal — off cubic grid)");
    const body = el("div", { class: "freelab" },
      el("p", {}, "Pick any point-group symmetry that fits the cubic block grid. Blocks already in the lab stay right where they are so you can compare symmetries."),
      ...systems.map((s) => el("div", { class: "system" }, el("span", {}, s),
        ...groups.filter((g) => g.system === s).map((g) => el("button", { class: g.symbol === current ? "on" : "", onclick: () => pick(g.symbol) }, g.symbol)))),
      el("div", { class: "system" }, el("span", {}, "hexagonal"), hexBtn),
      hexNote,
      challenge ? el("p", { class: "challenge" }, "Challenge: " + challenge.text + " (choose symmetry 1 to build without copies, then check it).") : el("p", {}, "You have completed every Free Lab challenge — keep experimenting with your own crystal motifs!"));
    const buttons = [];
    if (clear) buttons.push(el("button", { class: "secondary", onclick: clear }, "Clear lab"));
    buttons.push(el("button", { onclick: detect }, "What symmetry is my build?"));
    this.open("Free Lab: symmetry " + current, body, { wide: true, buttons });
  }

  // Interactive crystallography book reader (library_books.lua): paginated view + 14-book index, pure DOM text nodes.
  book(books, bookId, page = 0, opts = {}) {
    const list = Array.isArray(books) ? books : [];
    const bk = list.find((b) => b.id === bookId);
    if (!bk) return this.bookCatalog(list, opts);
    const pages = Array.isArray(bk.pages) && bk.pages.length ? bk.pages : [""];
    const p = Math.max(0, Math.min(pages.length - 1, page));
    const metaLine = [bk.subtitle, bk.author, bk.location ? "(" + bk.location + ")" : ""].filter(Boolean).join(" · ");
    const body = el("div", { class: "text" },
      el("p", { class: "note" }, metaLine),
      ...renderBookPage(webText(pages[p])),
      el("p", { class: "note" }, "Page " + (p + 1) + " of " + pages.length));
    const buttons = [];
    if (p > 0) buttons.push(el("button", { class: "secondary", onclick: () => this.book(list, bk.id, p - 1, opts) }, "< Previous"));
    buttons.push(el("button", { class: "secondary", onclick: () => this.bookCatalog(list, opts) }, "All " + list.length + " Books"));
    if (p < pages.length - 1) buttons.push(el("button", { onclick: () => this.book(list, bk.id, p + 1, opts) }, "Next >"));
    else buttons.push(el("button", { onclick: () => this.close(true) }, "Done Reading"));
    this.open(bk.title, body, { wide: true, buttons });
  }

  bookCatalog(books, opts = {}) {
    const list = Array.isArray(books) ? books : [];
    const body = el("div", {},
      el("p", { class: "note" }, list.length + " crystallography field guides and stories from the Museum & Royal Library."),
      el("div", { class: "worlds" }, ...list.map((bk, i) =>
        el("button", { onclick: () => this.book(list, bk.id, 0, opts), title: bk.subtitle || bk.title }, (i + 1) + ". " + bk.title))));
    const buttons = [];
    if (opts.onHelp) buttons.push(el("button", { onclick: opts.onHelp }, "Help & Campus Waypoints"));
    this.open("Library of crystalminer", body, { wide: true, buttons });
  }

  // Concierge Aura Support & Campus/Town Waypoints modal (pure DOM text nodes).
  support({ waypoints = {}, books = [], onWarp, onBooks, onChat } = {}) {
    const order = [
      "park", "cafe", "library", "observatory", "amphitheatre", "promenade",
      "market", "clocktower", "synchrotron", "glasshouse", "mine", "belltower", "artisans",
      "help_desk",
    ];
    const warpIds = order.filter((id) => waypoints[id]).concat(Object.keys(waypoints).filter((id) => !order.includes(id)));
    const body = el("div", { class: "text" },
      el("p", {}, "Welcome to crystalminer! Every gallery, symmetry world, and field guide works offline by default — no account or API key needed."),
      el("h3", {}, "Controls"),
      el("ul", {},
        el("li", {}, "W A S D walk · Mouse look · Space jump · K fly · J fast"),
        el("li", {}, "G guide · Q quiz · I progress board · B 14-book library & help · H Portal Hall · X symmetry check · L Free Lab"),
        el("li", {}, "Click any reading lectern to open the 14-book crystallography library, or click any guide or visitor to chat.")),
      el("h3", {}, "Campus & Museum Waypoints"),
      el("div", { class: "worlds" }, ...warpIds.map((id) => {
        const wp = waypoints[id];
        return el("button", { onclick: () => onWarp && onWarp(id) }, (wp && wp.label) || id);
      })),
      el("h3", {}, "Optional AI Tutor"),
      el("p", {}, "Live AI chat with Prism is off by default. Teachers and server hosts can optionally connect local Ollama, LM Studio, llama.cpp, hosted APIs, or the local CLI bridge (tools/ai_bridge.py) — never paste API keys into chat."));
    const buttons = [];
    if (Array.isArray(books) && books.length && onBooks) {
      buttons.push(el("button", { class: "secondary", onclick: onBooks }, "Browse " + books.length + "-Book Library"));
    }
    if (onChat) buttons.push(el("button", { onclick: onChat }, "Open AI Chat (Prism)"));
    this.open("Concierge Aura · Support & Campus", body, { wide: true, buttons });
  }

  // Persona NPC modal for Archivist Clara, Barista Matteo, and Scout Nova (pure DOM text nodes).
  persona(npc, line, { onNextLine, onBooks, onChat } = {}) {
    const titles = {
      librarian: "Royal Crystallographic Library (East Campus)",
      barista: "Café Lattice (West Bravais Park)",
      scout: "Portal Hall Expedition Guide",
    };
    const sub = titles[npc.persona] || "Museum Specialist";
    const body = el("div", { class: "text" },
      el("p", { class: "note" }, sub),
      el("p", {}, webText(line)),
      el("p", { class: "note" }, "Click \"Another note\" for more stories and crystal tips offline, or open AI chat to ask Prism a question of your own."));
    const buttons = [];
    if (onNextLine) buttons.push(el("button", { class: "secondary", onclick: onNextLine }, "Another note"));
    if (onBooks) buttons.push(el("button", { class: "secondary", onclick: onBooks }, "Browse 14-Book Library"));
    if (onChat) buttons.push(el("button", { onclick: onChat }, "Ask AI Chat"));
    this.open(npc.name || "Specialist", body, { buttons });
  }
}

function inlineNodes(text) {
  const out = [];
  const re = /\*\*(.+?)\*\*|\*(\S[^*]*?\S)\*/g;
  let last = 0, m;
  while ((m = re.exec(text)) !== null) {
    if (m.index > last) out.push(text.slice(last, m.index));
    if (m[1] !== undefined) out.push(el("strong", {}, m[1]));
    else if (m[2] !== undefined) out.push(el("em", {}, m[2]));
    last = re.lastIndex;
  }
  if (last < text.length) out.push(text.slice(last));
  return out;
}

function renderBookPage(pageText) {
  const blocks = [];
  let listItems = null;
  const flushList = () => {
    if (listItems) { blocks.push(el("ul", {}, ...listItems)); listItems = null; }
  };
  for (const para of String(pageText || "").split(/\n\n+/)) {
    const lines = para.split("\n").map((l) => l.trim()).filter(Boolean);
    if (!lines.length) continue;
    for (const line of lines) {
      const h = line.match(/^#{1,2}\s+(.+)$/);
      const li = line.match(/^-\s+(.+)$/);
      if (h) {
        flushList();
        blocks.push(el("h3", {}, h[1]));
      } else if (li) {
        if (!listItems) listItems = [];
        listItems.push(el("li", {}, ...inlineNodes(li[1])));
      } else {
        flushList();
        blocks.push(el("p", {}, ...inlineNodes(line)));
      }
    }
    flushList();
  }
  return blocks;
}

// The game's texts name its chat commands; in the browser, keys and panels replace chat commands.
export function webText(text) {
  return String(text)
    .replace(/^## Handy Commands in crystalminer\b/gm, "## Handy Controls in crystalminer")
    .replace(/\*\*\/step\*\*/g, "**Step-by-step mode (Luanti desktop)**")
    .replace(/\*\*\/byhand\*\*/g, "**By-hand mode (Luanti desktop)**")
    .replace(/\*\*\/whatsymmetry\*\*/g, "**X (Inspect Symmetry)**")
    .replace(/\*\*\/elements\*\*/g, "**M (Symmetry Markers)**")
    .replace(/\*\*\/explain\*\*/g, "**G (Guide)**")
    .replace(/Try typing \/guide to see every command in crystalminer, from \/step to \/whatsymmetry\./g,
      "Press B (Books / Help) to see every control in crystalminer, from G (Guide) to X (Inspect Symmetry).")
    .replace(/Type \/map,\s*type \/support,/g, "Press I (world travel), press B (Books / Help),")
    .replace(/Open \/map or warp straight with \/goto\b/g, "Press B (Books / Help) to warp straight to")
    .replace(/\band \/goto help_desk\b/g, "and pressing B (Books / Help) for the Foyer Help Desk")
    .replace(/\bwith \/symmetry\s+<[^>]+>/g, "with L (Free Lab)")
    .replace(/\bvia \/quiz\b/g, "via Q (Quiz)")
    .replace(/\(use \/whatsymmetry afterward\b/g, "(press X afterward")
    .replace(/\buse \/whatsymmetry\b/g, "use X (Inspect Symmetry)")
    .replace(/\bwith \/whatsymmetry\b/g, "with X (Inspect Symmetry)")
    .replace(/\band \/books lecterns\b/g, "and library lecterns (B)")
    .replace(/\bor use \/map\b/g, "or press B for Help & Waypoints")
    .replace(/\btoggle \/step on in a new world\b/g, "try step-by-step mode in the Luanti desktop app")
    .replace(/\bcomplete \/hunt\b/g, "complete the crystal hunt")
    .replace(/\brun \/tour for\b/g, "explore each gallery with G (Guide) for")
    .replace(/\bor \/tour\b/g, "or B (Books / Help)")
    .replace(/Press T, type \/quiz and press Enter/g, "Press Q")
    .replace(/Type \/quiz\b/g, "Press Q")
    .replace(/type \/quiz\b/g, "press Q")
    .replace(/Try \/step here[^.]*\./g, "Watch how each copy turns and rises by a quarter of the cell height.")
    .replace(/Try asking for a sixfold axis[^.]*\./g, "Open L (Free Lab) and click '6 (hexagonal — off cubic grid)' to see why 60° turns step off a cubic block grid.")
    .replace(/(?:[Tt]ry|[Tt]ype) \/symmetry\s+6\b[^.]*\./g, "Open L (Free Lab) and click '6 (hexagonal — off cubic grid)' to see why regular hexagons cannot tile a cubic block grid.")
    .replace(/[Tt]ype \/symmetry followed by[^.]*\./g, "Press L to pick any point-group symmetry that fits the cubic block grid.")
    .replace(/[Tt]ype \/whatsymmetry\b/g, (m) => (m[0] === "T" ? "Press X" : "press X"))
    .replace(/check it with \/whatsymmetry\b/g, "check it with key X")
    .replace(/(?<![A-Za-z0-9])\/whatsymmetry\b/g, "X (Inspect Symmetry)")
    .replace(/[Tt]ype \/symmetry\s+(?!followed\b)([^\s(,.)]+)/g, (m, sym) => (m[0] === "T" ? "Press L and choose " : "press L and choose ") + sym)
    .replace(/(?<![A-Za-z0-9])\/symmetry\s+<[^>]+>/g, "L (Free Lab)")
    .replace(/(?<![A-Za-z0-9])\/symmetry\s+(?!followed\b)([1-6m/-][0-9m/-]*)/g, "L (Free Lab: $1)")
    .replace(/(?<![A-Za-z0-9])\/symmetry\b/g, "L (Free Lab)")
    .replace(/[Tt]ype \/challenge\b/g, (m) => (m[0] === "T" ? "Press L" : "press L"))
    .replace(/(?<![A-Za-z0-9])\/challenge\b/g, "L (Free Lab)")
    .replace(/(?<![A-Za-z0-9])\/clearlab\b/g, "L (Clear lab)")
    .replace(/[Tt]ype \/books\b/g, (m) => (m[0] === "T" ? "Press B" : "press B"))
    .replace(/(?<![A-Za-z0-9])\/books\b/g, "B (Books / Help)")
    .replace(/[Tt]ype \/support\b/g, (m) => (m[0] === "T" ? "Press B (Books / Help)" : "press B (Books / Help)"))
    .replace(/(?<![A-Za-z0-9])\/support\b/g, "B (Books / Help)")
    .replace(/[Tt]ype \/map\b/g, (m) => (m[0] === "T" ? "Press I or B" : "press I or B"))
    .replace(/(?<![A-Za-z0-9])\/map\b/g, "I (progress board) or B (Help & Waypoints)")
    .replace(/[Tt]ype \/guide\b/g, (m) => (m[0] === "T" ? "Press B (Books / Help)" : "press B (Books / Help)"))
    .replace(/(?<![A-Za-z0-9])\/guide\b/g, "B (Books / Help)")
    .replace(/(?<![A-Za-z0-9])\/explain\b/g, "G (Guide)")
    .replace(/(?<![A-Za-z0-9])\/quiz\b/g, "Q (Quiz)")
    .replace(/(?<![A-Za-z0-9])\/ask\b/g, "P (Prism AI Chat)")
    .replace(/(?<![A-Za-z0-9])\/goto\s+\S+/g, "I (world travel) or B (Help & Waypoints)")
    .replace(/(?<![A-Za-z0-9])\/goto\b/g, "I (world travel) or B (Help & Waypoints)")
    .replace(/(?<![A-Za-z0-9])\/elements\b/g, "M (Symmetry Markers)")
    .replace(/\b(?:[Yy]ou can\s+)?(?:[Uu]se|[Tt]ry|[Tt]ype|[Rr]un)\s+\/(?:step|byhand|tour|stereogram|hunt|showcase)\b\s+to\b/g,
      (m) => (/^[A-Z]/.test(m) ? "In the Luanti desktop app you can" : "in the Luanti desktop app you can"))
    .replace(/\b(?:[Uu]se|[Tt]ry|[Tt]ype|[Rr]un)\s+\/(?:step|byhand|tour|stereogram|hunt|showcase)\b/g,
      (m) => (/^[A-Z]/.test(m) ? "Use the Luanti desktop app" : "use the Luanti desktop app"))
    .replace(/(?<![A-Za-z0-9])\/(?:step|byhand|tour|stereogram|hunt|showcase)\b/g, "the Luanti desktop app")
    .replace(/Press K to fly(?!\s*\()/g, "Press K to fly (Space up, Shift down)");
}

export const webSteps = webText;
