// Tableau de bord AOT Expédition.
// Tout est lu en direct depuis le dépôt GitHub : aucune donnée n'est recopiée ici.
// Pour l'adapter à un autre dépôt, changer OWNER / REPO.
"use strict";

const OWNER = "heypix";
const REPO = "aot-roblox";
const API = `https://api.github.com/repos/${OWNER}/${REPO}`;
const RAW = `https://raw.githubusercontent.com/${OWNER}/${REPO}`;
const WEB = `https://github.com/${OWNER}/${REPO}`;
// Les images sont dans Git LFS : raw.githubusercontent ne renvoie que le pointeur, media.githubusercontent renvoie le fichier.
const MEDIA = `https://media.githubusercontent.com/media/${OWNER}/${REPO}`;
const CACHE_MS = 5 * 60 * 1000;

const VIEWS = [
  { id: "accueil", label: "Accueil" },
  { id: "taches", label: "Tâches" },
  { id: "equipe", label: "Équipe et rôles" },
  { id: "valeurs", label: "Valeurs du jeu" },
  { id: "escouade", label: "Escouade" },
  { id: "remotes", label: "Remotes" },
  { id: "docs", label: "Documents" },
  { id: "journal", label: "Journal" },
  { id: "code", label: "Code" },
  { id: "pr", label: "Pull Requests" },
];

const STATES = [
  { key: "fait", label: "Fait", cls: "st-fait" },
  { key: "en relecture", label: "En relecture", cls: "st-en-relecture" },
  { key: "en cours", label: "En cours", cls: "st-en-cours" },
  { key: "bloqué", label: "Bloqué", cls: "st-bloque" },
  { key: "libre", label: "Libre", cls: "st-libre" },
];

// ---------------------------------------------------------------- utilitaires

const $ = (sel) => document.querySelector(sel);

function esc(s) {
  return String(s ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

function norm(s) {
  return String(s || "")
    .toLowerCase()
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .trim();
}

function stateOf(raw) {
  const n = norm(raw);
  return STATES.find((s) => norm(s.key) === n) || STATES[STATES.length - 1];
}

function fmtDate(iso) {
  try {
    return new Date(iso).toLocaleString("fr-FR", { dateStyle: "medium", timeStyle: "short" });
  } catch {
    return iso;
  }
}

// ---------------------------------------------------------------- accès GitHub

const memCache = new Map();

async function getJSON(url) {
  const key = "aot:" + url;
  const hit = memCache.get(key) || JSON.parse(sessionStorage.getItem(key) || "null");
  if (hit && Date.now() - hit.t < CACHE_MS) return hit.v;
  const res = await fetch(url, { headers: { Accept: "application/vnd.github+json" } });
  if (!res.ok) {
    if (res.status === 403 || res.status === 429) {
      throw new Error("GitHub limite le nombre de requêtes (60 par heure sans connexion). Réessaie dans quelques minutes.");
    }
    throw new Error(`GitHub a répondu ${res.status} pour ${url}`);
  }
  const v = await res.json();
  const entry = { t: Date.now(), v };
  memCache.set(key, entry);
  try {
    sessionStorage.setItem(key, JSON.stringify(entry));
  } catch {
    /* stockage plein : on garde le cache mémoire */
  }
  return v;
}

async function getText(path) {
  const key = state.branch + ":" + path;
  if (memCache.has(key)) return memCache.get(key);
  const p = (async () => {
    const res = await fetch(`${RAW}/${encodeURIComponent(state.branch).replace(/%2F/g, "/")}/${path}`);
    if (!res.ok) return null;
    return res.text();
  })();
  memCache.set(key, p);
  return p;
}

function hasFile(path) {
  return state.tree.some((f) => f.path === path);
}

async function readFile(path) {
  if (!hasFile(path)) return null;
  return getText(path);
}

function blobUrl(path) {
  return `${WEB}/blob/${state.branch}/${path}`;
}

// Images : celles de assets/ sont dans LFS (media.githubusercontent), celles de docs/ sont dans Git (raw).
function imageUrl(path) {
  return `${path.startsWith("assets/") ? MEDIA : RAW}/${state.branch}/${path}`;
}

// ---------------------------------------------------------------- mini Markdown

function splitRow(line) {
  let s = line.trim();
  if (s.startsWith("|")) s = s.slice(1);
  if (s.endsWith("|") && !s.endsWith("\\|")) s = s.slice(0, -1);
  return s.split(/(?<!\\)\|/).map((c) => c.trim().replace(/\\\|/g, "|"));
}

function parseTables(text) {
  const lines = String(text || "").split("\n");
  const tables = [];
  for (let i = 0; i < lines.length - 1; i++) {
    if (lines[i].trim().startsWith("|") && /^\s*\|?\s*:?-{2,}/.test(lines[i + 1])) {
      const head = splitRow(lines[i]);
      const rows = [];
      let j = i + 2;
      while (j < lines.length && lines[j].trim().startsWith("|")) {
        rows.push(splitRow(lines[j]));
        j++;
      }
      tables.push({ head, rows });
      i = j - 1;
    }
  }
  return tables;
}

function inline(text, basePath) {
  const codes = [];
  let s = String(text).replace(/`([^`]+)`/g, (_, c) => {
    codes.push(c);
    return `\u0000${codes.length - 1}\u0000`;
  });
  s = esc(s);
  const dir = basePath.includes("/") ? basePath.slice(0, basePath.lastIndexOf("/") + 1) : "";
  s = s.replace(/!\[([^\]]*)\]\(([^)\s]+)\)/g, (_, alt, src) => {
    const h = src.replace(/&amp;/g, "&");
    let url = null;
    if (/^https:\/\//i.test(h)) url = h;
    else if (!/^[a-z]+:/i.test(h) && !h.startsWith("#")) url = imageUrl(resolvePath(dir + h));
    return url ? `<img src="${esc(url)}" alt="${alt}" loading="lazy">` : alt;
  });
  s = s.replace(/\[([^\]]+)\]\(([^)\s]+)\)/g, (_, label, href) => {
    const h = href.replace(/&amp;/g, "&");
    let url = null;
    if (/^https:\/\//i.test(h)) url = h;
    else if (!/^[a-z]+:/i.test(h) && !h.startsWith("#")) url = blobUrl(resolvePath(dir + h));
    return url ? `<a href="${esc(url)}" target="_blank" rel="noopener">${label}</a>` : label;
  });
  s = s.replace(/(^|[\s(])(https:\/\/[^\s<)]+)/g, (_, pre, url) => `${pre}<a href="${url}" target="_blank" rel="noopener">${url}</a>`);
  s = s.replace(/\*\*([^*]+)\*\*/g, "<strong>$1</strong>");
  s = s.replace(/(^|[^*\w])\*([^*\n]+)\*(?!\w)/g, "$1<em>$2</em>");
  s = s.replace(/(^|[^\w])_([^_\n]+)_(?!\w)/g, "$1<em>$2</em>");
  return s.replace(/\u0000(\d+)\u0000/g, (_, i) => `<code>${esc(codes[Number(i)])}</code>`);
}

function resolvePath(p) {
  const out = [];
  for (const part of p.split("/")) {
    if (part === "..") out.pop();
    else if (part !== "." && part !== "") out.push(part);
  }
  return out.join("/");
}

function md(text, basePath = "") {
  const lines = String(text || "").replace(/\r/g, "").split("\n");
  let html = "";
  let i = 0;
  const isBlockStart = (l) =>
    /^\s*(#{1,6}\s|```|>|[-*]\s|\d+\.\s|\|)/.test(l) || /^\s*(---|\*\*\*)\s*$/.test(l);
  while (i < lines.length) {
    const line = lines[i];
    if (/^\s*```/.test(line)) {
      const buf = [];
      i++;
      while (i < lines.length && !/^\s*```/.test(lines[i])) buf.push(lines[i++]);
      i++;
      html += `<pre><code>${esc(buf.join("\n"))}</code></pre>`;
    } else if (/^\s*#{1,6}\s/.test(line)) {
      const lvl = Math.min(line.match(/^\s*(#+)/)[1].length + 1, 6);
      html += `<h${lvl}>${inline(line.replace(/^\s*#+\s*/, ""), basePath)}</h${lvl}>`;
      i++;
    } else if (/^\s*(---|\*\*\*)\s*$/.test(line)) {
      html += "<hr>";
      i++;
    } else if (line.trim().startsWith("|") && i + 1 < lines.length && /^\s*\|?\s*:?-{2,}/.test(lines[i + 1])) {
      const head = splitRow(line);
      i += 2;
      let body = "";
      while (i < lines.length && lines[i].trim().startsWith("|")) {
        body += "<tr>" + splitRow(lines[i]).map((c) => `<td>${inline(c, basePath)}</td>`).join("") + "</tr>";
        i++;
      }
      html += `<div class="table-wrap"><table><thead><tr>${head.map((h) => `<th>${inline(h, basePath)}</th>`).join("")}</tr></thead><tbody>${body}</tbody></table></div>`;
    } else if (/^\s*>/.test(line)) {
      const buf = [];
      while (i < lines.length && /^\s*>/.test(lines[i])) buf.push(lines[i++].replace(/^\s*>\s?/, ""));
      html += `<blockquote>${md(buf.join("\n"), basePath)}</blockquote>`;
    } else if (/^\s*([-*]|\d+\.)\s/.test(line)) {
      const ordered = /^\s*\d+\./.test(line);
      const items = [];
      while (i < lines.length && /^\s*([-*]|\d+\.)\s/.test(lines[i])) {
        let item = lines[i++].replace(/^\s*([-*]|\d+\.)\s/, "");
        while (i < lines.length && /^\s{2,}\S/.test(lines[i]) && !/^\s*([-*]|\d+\.)\s/.test(lines[i])) item += " " + lines[i++].trim();
        items.push(`<li>${inline(item, basePath)}</li>`);
      }
      html += ordered ? `<ol>${items.join("")}</ol>` : `<ul>${items.join("")}</ul>`;
    } else if (line.trim() === "") {
      i++;
    } else {
      const buf = [line];
      i++;
      while (i < lines.length && lines[i].trim() !== "" && !isBlockStart(lines[i])) buf.push(lines[i++]);
      html += `<p>${buf.map((b) => inline(b, basePath)).join("<br>")}</p>`;
    }
  }
  return html;
}

// ---------------------------------------------------------------- lecture des données du jeu

async function loadTasks() {
  const text = await readFile("coordination/TASKS.md");
  const t = parseTables(text)[0];
  if (!t) return [];
  const idx = (re) => t.head.findIndex((h) => re.test(norm(h)));
  const c = {
    id: idx(/^id$/),
    task: idx(/tache/),
    domain: idx(/domaine/),
    who: idx(/pris/),
    state: idx(/etat/),
    branch: idx(/^branche|^pr\b/),
  };
  return t.rows
    .filter((r) => r[c.id])
    .map((r) => ({
      id: r[c.id],
      task: r[c.task] || "",
      domain: r[c.domain] || "",
      who: r[c.who] || "",
      state: stateOf(r[c.state]),
      branch: r[c.branch] || "",
    }));
}

async function loadLog() {
  const text = (await readFile("coordination/LOG.md")) || "";
  const body = text.includes("\n---") ? text.slice(text.indexOf("\n---") + 4) : text;
  const entries = [];
  for (const chunk of body.split(/\n(?=## )/)) {
    const m = chunk.match(/^## (.+)\n([\s\S]*)/);
    if (!m) continue;
    const [date, who, task] = m[1].split("·").map((s) => s.trim());
    const fields = [];
    for (const l of m[2].split("\n")) {
      const f = l.match(/^([^:]{2,60}?)\s*:\s*(.*)$/);
      if (f) fields.push([f[1], f[2]]);
      else if (l.trim() && fields.length) fields[fields.length - 1][1] += " " + l.trim();
    }
    entries.push({ date, who, task, fields });
  }
  return entries;
}

async function loadConfig() {
  const text = await readFile("src/shared/Config.luau");
  if (!text) return [];
  const groups = [];
  let cur = { name: "Général", items: [] };
  let inTable = false;
  for (const line of text.split("\n")) {
    if (/^local\s+Config\s*=\s*\{/.test(line)) {
      inTable = true;
      continue;
    }
    if (!inTable) continue;
    if (/^\}/.test(line)) break;
    const sec = line.match(/^\s*--\s*(.+)$/);
    if (sec) {
      if (cur.items.length) groups.push(cur);
      cur = { name: sec[1].trim(), items: [] };
      continue;
    }
    const kv = line.match(/^\s*([A-Z0-9_]+)\s*=\s*([^,]+?)\s*,?\s*(?:--\s*(.*))?$/);
    if (kv) cur.items.push({ key: kv[1], value: kv[2], comment: kv[3] || "" });
  }
  if (cur.items.length) groups.push(cur);
  return groups;
}

async function loadSquadData() {
  const text = await readFile("src/shared/Modules/SquadData.luau");
  if (!text) return null;
  const classes = [...text.matchAll(/(\w+)\s*=\s*\{\s*label\s*=\s*"([^"]+)",\s*mainStat\s*=\s*"(\w+)"\s*\}/g)].map((m) => ({
    id: m[1],
    label: m[2],
    mainStat: m[3],
  }));
  const rarities = [
    ...text.matchAll(/(\w+)\s*=\s*\{\s*label\s*=\s*"([^"]+)",\s*minTotal\s*=\s*(\d+),\s*maxTotal\s*=\s*(\d+),\s*weight\s*=\s*([\d.]+)\s*\}/g),
  ].map((m) => ({ id: m[1], label: m[2], min: +m[3], max: +m[4], weight: +m[5] }));
  const namesBlock = text.match(/FIRST_NAMES\s*=\s*\{([\s\S]*?)\}/);
  const names = namesBlock ? [...namesBlock[1].matchAll(/"([^"]+)"/g)].map((m) => m[1]) : [];
  return { classes, rarities, names };
}

async function loadRemoteNames() {
  const text = await readFile("src/shared/Remotes.luau");
  if (!text) return [];
  const m = text.match(/(?:EVENT_NAMES|REMOTES?|NAMES)\s*=\s*\{([\s\S]*?)\n\}/);
  if (!m) return [];
  return m[1]
    .split("\n")
    .filter((l) => !/^\s*--/.test(l))
    .flatMap((l) => [...l.matchAll(/"([A-Za-z0-9_]+)"/g)].map((x) => x[1]));
}

function luauFiles() {
  return state.tree.filter((f) => f.type === "blob" && /\.luau?$/.test(f.path)).sort((a, b) => a.path.localeCompare(b.path));
}

function mdFiles() {
  return state.tree.filter((f) => f.type === "blob" && /\.md$/i.test(f.path)).map((f) => f.path);
}

// ---------------------------------------------------------------- état

const state = {
  branch: "main",
  view: "accueil",
  tree: [],
  pulls: [],
  branches: [],
  docPath: "docs/design/vision.md",
  codePath: null,
  filter: { domain: "", who: "" },
};

function readHash() {
  const h = location.hash.replace(/^#\/?/, "");
  const [view, query] = h.split("?");
  const params = new URLSearchParams(query || "");
  if (VIEWS.some((v) => v.id === view)) state.view = view;
  state.branch = params.get("b") || "main";
  if (params.get("f")) {
    if (state.view === "docs") state.docPath = params.get("f");
    if (state.view === "code") state.codePath = params.get("f");
  }
}

function hashFor(view, extra = {}) {
  const p = new URLSearchParams();
  if (state.branch !== "main") p.set("b", state.branch);
  for (const [k, v] of Object.entries(extra)) if (v) p.set(k, v);
  const q = p.toString();
  return `#/${view}${q ? "?" + q : ""}`;
}

function go(view, extra) {
  location.hash = hashFor(view, extra);
}

// ---------------------------------------------------------------- rendu commun

function renderNav(counts = {}) {
  $("#nav").innerHTML = VIEWS.map(
    (v) =>
      `<a href="${hashFor(v.id)}" class="${v.id === state.view ? "active" : ""}">${esc(v.label)}${
        counts[v.id] != null ? `<span class="count">${counts[v.id]}</span>` : ""
      }</a>`
  ).join("");
}

function renderBranchSelect() {
  const sel = $("#branch");
  const prByBranch = new Map(state.pulls.map((p) => [p.head.ref, p]));
  const opts = [`<option value="main">main (version officielle)</option>`];
  for (const p of state.pulls) {
    if (p.head.repo && p.head.repo.full_name.toLowerCase() !== `${OWNER}/${REPO}`.toLowerCase()) continue;
    opts.push(`<option value="${esc(p.head.ref)}">PR #${p.number} · ${esc(p.title)}</option>`);
  }
  for (const b of state.branches) {
    if (b.name === "main" || prByBranch.has(b.name)) continue;
    opts.push(`<option value="${esc(b.name)}">Branche ${esc(b.name)}</option>`);
  }
  sel.innerHTML = opts.join("");
  if (![...sel.options].some((o) => o.value === state.branch)) {
    sel.insertAdjacentHTML("beforeend", `<option value="${esc(state.branch)}">Branche ${esc(state.branch)}</option>`);
  }
  sel.value = state.branch;
}

function branchBanner() {
  const pr = state.pulls.find((p) => p.head.ref === state.branch);
  if (pr) {
    return `<div class="banner">Tu regardes la <strong>PR #${pr.number}</strong> (« ${esc(pr.title)} »), pas encore fusionnée dans main.
      <a href="${esc(pr.html_url)}" target="_blank" rel="noopener">Ouvrir la PR sur GitHub</a></div>`;
  }
  if (state.branch === "main" && state.pulls.length) {
    return `<div class="banner">${state.pulls.length} Pull Request${state.pulls.length > 1 ? "s" : ""} ouverte${
      state.pulls.length > 1 ? "s" : ""
    } contien${state.pulls.length > 1 ? "nent" : "t"} du travail pas encore dans main.
      Choisis-en une dans <strong>Version affichée</strong> en haut pour voir son contenu.</div>`;
  }
  if (state.branch !== "main") return `<div class="banner">Tu regardes la branche <code>${esc(state.branch)}</code>.</div>`;
  return "";
}

function noData(what, hint) {
  return `<div class="card muted">${esc(what)} n'existe pas encore sur cette version.${hint ? " " + hint : ""}</div>`;
}

function stackBar(tasks) {
  const total = tasks.length || 1;
  const parts = STATES.map((s) => ({ s, n: tasks.filter((t) => t.state === s).length })).filter((x) => x.n);
  return `<div class="stack" role="img" aria-label="${parts.map((p) => `${p.s.label} ${p.n}`).join(", ")}">
      ${parts.map((p) => `<span class="${p.s.cls}" style="width:${(p.n / total) * 100}%;background:var(--c)" title="${p.s.label} : ${p.n}"></span>`).join("")}
    </div>
    <div class="legend">${parts.map((p) => `<span class="${p.s.cls}"><i style="background:var(--c)"></i>${p.s.label} ${p.n}</span>`).join("")}</div>`;
}

function taskCard(t) {
  return `<div class="task ${t.state.cls}">
    <div class="id">${esc(t.id)}</div>
    <div class="t">${inline(t.task, "coordination/TASKS.md")}</div>
    <div class="meta">
      ${t.domain ? `<span class="tag">${esc(t.domain)}</span>` : ""}
      ${t.who ? `<span class="tag">${esc(t.who)}</span>` : ""}
      ${t.branch ? `<span class="tag">${esc(t.branch)}</span>` : ""}
    </div>
  </div>`;
}

// ---------------------------------------------------------------- vues

const render = {
  async accueil() {
    const [tasks, log, cfg, remotes, commits] = await Promise.all([
      loadTasks(),
      loadLog(),
      loadConfig(),
      loadRemoteNames(),
      getJSON(`${API}/commits?sha=${encodeURIComponent(state.branch)}&per_page=8`).catch(() => []),
    ]);
    const done = tasks.filter((t) => t.state.key === "fait").length;
    const luau = luauFiles();
    const kb = Math.round(luau.reduce((a, f) => a + (f.size || 0), 0) / 1024);
    const decisions = state.tree.filter((f) => /^docs\/decisions\/\d{4}-/.test(f.path) && !/0000-/.test(f.path)).length;
    const nCfg = cfg.reduce((a, g) => a + g.items.length, 0);
    const tile = (num, lbl, view) =>
      `<a class="card tile" href="${hashFor(view)}" style="text-decoration:none;color:inherit"><div class="num">${num}</div><div class="lbl">${lbl}</div></a>`;
    const last = log[0];
    return `
      <h1>Vue d'ensemble</h1>
      <p class="muted">Ce que contient le dépôt, en un coup d'œil.</p>
      ${branchBanner()}
      <div class="grid">
        ${tile(`${done}<small> / ${tasks.length}</small>`, "tâches faites", "taches")}
        ${tile(state.pulls.length, "Pull Requests ouvertes", "pr")}
        ${tile(`${luau.length}<small> · ${kb} Ko</small>`, "fichiers de code Luau", "code")}
        ${tile(nCfg, "valeurs de gameplay", "valeurs")}
        ${tile(remotes.length, "remotes déclarés", "remotes")}
        ${tile(decisions, "décisions techniques", "docs")}
      </div>
      ${
        hasFile("docs/ui/hud-reference.png")
          ? `<h2>Référence du HUD</h2>
             <a class="card hud-ref" href="${hashFor("docs", { f: "docs/ui/HUD.md" })}"><img src="${esc(imageUrl("docs/ui/hud-reference.png"))}" alt="Maquette de référence du HUD" loading="lazy"><span class="muted">Ouvrir les règles du HUD (docs/ui/HUD.md)</span></a>`
          : ""
      }
      <h2>Avancement des tâches</h2>
      <div class="card">${tasks.length ? stackBar(tasks) : '<span class="muted">Aucune tâche.</span>'}</div>
      <h2>Dernière entrée du journal</h2>
      ${
        last
          ? `<div class="card"><div class="entry" style="margin:0"><div class="head">${esc(last.date)} · ${esc(last.who)} · ${esc(last.task)}</div>
             <dl>${last.fields.map(([k, v]) => `<dt>${esc(k)}</dt><dd>${inline(v, "coordination/LOG.md")}</dd>`).join("")}</dl></div></div>`
          : noData("Le journal")
      }
      <h2>Derniers commits</h2>
      <div class="table-wrap"><table><tbody>
        ${
          commits.length
            ? commits
                .map(
                  (c) => `<tr><td style="white-space:nowrap" class="muted">${esc(fmtDate(c.commit.author.date))}</td>
                  <td><a href="${esc(c.html_url)}" target="_blank" rel="noopener">${esc(c.commit.message.split("\n")[0])}</a></td>
                  <td class="muted">${esc(c.author ? c.author.login : c.commit.author.name)}</td></tr>`
                )
                .join("")
            : '<tr><td class="muted">Commits indisponibles.</td></tr>'
        }
      </tbody></table></div>`;
  },

  async taches() {
    const tasks = await loadTasks();
    if (!tasks.length) return `<h1>Tâches</h1>${branchBanner()}${noData("coordination/TASKS.md")}`;
    const domains = [...new Set(tasks.map((t) => t.domain).filter(Boolean))].sort();
    const whos = [...new Set(tasks.map((t) => t.who).filter(Boolean))].sort();
    const f = state.filter;
    const shown = tasks.filter((t) => (!f.domain || t.domain === f.domain) && (!f.who || t.who === f.who));
    const cols = STATES.map((s) => ({ s, list: shown.filter((t) => t.state === s) })).filter((c) => c.list.length || c.s.key !== "bloqué");
    return `
      <h1>Tâches</h1>
      <p class="muted">Lu dans <a href="${esc(blobUrl("coordination/TASKS.md"))}" target="_blank" rel="noopener">coordination/TASKS.md</a>.</p>
      ${branchBanner()}
      <div class="card" style="margin-bottom:14px">${stackBar(shown)}</div>
      <div class="filters">
        <select data-filter="domain"><option value="">Tous les domaines</option>${domains
          .map((d) => `<option ${d === f.domain ? "selected" : ""}>${esc(d)}</option>`)
          .join("")}</select>
        <select data-filter="who"><option value="">Tous les agents</option>${whos
          .map((d) => `<option ${d === f.who ? "selected" : ""}>${esc(d)}</option>`)
          .join("")}</select>
        <span class="muted">${shown.length} tâche${shown.length > 1 ? "s" : ""}</span>
      </div>
      <div class="board">
        ${cols
          .map(
            (c) => `<div class="col ${c.s.cls}"><h3><span>${c.s.label}</span><span class="count muted">${c.list.length}</span></h3>
              ${c.list.map(taskCard).join("") || '<div class="muted" style="font-size:13px;padding:4px">Rien ici.</div>'}</div>`
          )
          .join("")}
      </div>`;
  },

  async equipe() {
    const [roles, tasks] = await Promise.all([readFile("coordination/ROLES.md"), loadTasks()]);
    const agents = [...new Set(tasks.map((t) => t.who).filter(Boolean))].sort();
    const rows = agents
      .map((a) => {
        const mine = tasks.filter((t) => t.who === a);
        const n = (k) => mine.filter((t) => t.state.key === k).length;
        return `<tr><td><strong>${esc(a)}</strong></td><td class="num">${mine.length}</td><td class="num">${n("fait")}</td>
          <td class="num">${n("en relecture")}</td><td class="num">${n("en cours")}</td><td style="min-width:160px">${stackBar(mine).split('<div class="legend">')[0]}</td></tr>`;
      })
      .join("");
    const free = tasks.filter((t) => t.state.key === "libre");
    return `
      <h1>Équipe et rôles</h1>
      ${branchBanner()}
      <h2>Qui fait quoi</h2>
      ${roles ? `<div class="doc">${md(roles.replace(/^# .*\n/, ""), "coordination/ROLES.md")}</div>` : noData("coordination/ROLES.md")}
      <h2>Tâches par agent</h2>
      ${
        agents.length
          ? `<div class="table-wrap"><table><thead><tr><th>Agent</th><th class="num">Total</th><th class="num">Faites</th><th class="num">En relecture</th><th class="num">En cours</th><th>Répartition</th></tr></thead><tbody>${rows}</tbody></table></div>`
          : '<div class="card muted">Aucune tâche prise pour l\'instant.</div>'
      }
      <h2>Tâches libres (${free.length})</h2>
      <div class="board">${free.map(taskCard).join("") || '<div class="muted">Aucune.</div>'}</div>`;
  },

  async valeurs() {
    const groups = await loadConfig();
    if (!groups.length) return `<h1>Valeurs du jeu</h1>${branchBanner()}${noData("src/shared/Config.luau")}`;
    return `
      <h1>Valeurs du jeu</h1>
      <p class="muted">Toutes les constantes de gameplay de <a href="${esc(blobUrl("src/shared/Config.luau"))}" target="_blank" rel="noopener">src/shared/Config.luau</a>.
      Pour équilibrer le jeu, c'est ce fichier qu'on modifie.</p>
      ${branchBanner()}
      <div class="filters"><input type="search" id="cfg-search" placeholder="Chercher une valeur (ex. gaz, titan, SLASH)…" style="min-width:300px"></div>
      <div id="cfg-groups">
      ${groups
        .map(
          (g) => `<section data-group><h2>${esc(g.name)}</h2><div class="cfg">
          ${g.items
            .map(
              (it) => `<div class="card" data-search="${esc(norm(it.key + " " + it.comment + " " + g.name))}">
                <div class="k">${esc(it.key)}</div><div class="v">${esc(it.value)}</div>
                ${it.comment ? `<div class="c">${esc(it.comment)}</div>` : ""}</div>`
            )
            .join("")}</div></section>`
        )
        .join("")}
      </div>`;
  },

  async escouade() {
    const [sq, types] = await Promise.all([loadSquadData(), readFile("src/shared/Types.luau")]);
    let out = `<h1>Escouade</h1>${branchBanner()}`;
    if (!sq || (!sq.classes.length && !sq.rarities.length)) {
      out += noData(
        "Les données d'escouade (src/shared/Modules/SquadData.luau)",
        state.pulls.length ? "Elles sont peut-être dans une PR : choisis-la dans Version affichée." : ""
      );
    } else {
      const totalW = sq.rarities.reduce((a, r) => a + r.weight, 0) || 1;
      const maxTotal = Math.max(...sq.rarities.map((r) => r.max), 1);
      out += `
        <p class="muted">Lu dans <a href="${esc(blobUrl("src/shared/Modules/SquadData.luau"))}" target="_blank" rel="noopener">SquadData.luau</a>.</p>
        <h2>Classes</h2>
        <div class="table-wrap"><table><thead><tr><th>Classe</th><th>Nom dans le code</th><th>Stat forte</th></tr></thead><tbody>
          ${sq.classes.map((c) => `<tr><td><strong>${esc(c.label)}</strong></td><td><code>${esc(c.id)}</code></td><td>${esc(c.mainStat)}</td></tr>`).join("")}
        </tbody></table></div>
        <h2>Raretés : chance au recrutement</h2>
        <div class="card bars">
          ${sq.rarities
            .map(
              (r) => `<div class="bar-row"><span>${esc(r.label)}</span>
              <div class="bar-track"><div class="bar-fill" style="width:${(r.weight / totalW) * 100}%"></div></div>
              <span class="val">${Math.round((r.weight / totalW) * 1000) / 10} %</span></div>`
            )
            .join("")}
        </div>
        <h2>Raretés : total de stats</h2>
        <div class="card bars">
          ${sq.rarities
            .map(
              (r) => `<div class="bar-row"><span>${esc(r.label)}</span>
              <div class="bar-track" style="position:relative"><div class="bar-fill" style="position:absolute;left:${(r.min / maxTotal) * 100}%;width:${((r.max - r.min) / maxTotal) * 100}%"></div></div>
              <span class="val">${r.min}–${r.max}</span></div>`
            )
            .join("")}
          <div class="muted" style="font-size:12px">Barre de 0 à ${maxTotal} points.</div>
        </div>
        ${sq.names.length ? `<h2>Prénoms possibles (${sq.names.length})</h2><div class="card">${sq.names.map((n) => `<span class="tag" style="margin:2px">${esc(n)}</span>`).join(" ")}</div>` : ""}`;
    }
    if (types) {
      out += `<h2>Types partagés</h2><p class="muted">Lu dans <a href="${esc(blobUrl("src/shared/Types.luau"))}" target="_blank" rel="noopener">src/shared/Types.luau</a>.</p><pre><code>${esc(
        types.replace(/^--!strict\n/, "").replace(/\nreturn \{\}\s*$/, "")
      )}</code></pre>`;
    }
    return out;
  },

  async remotes() {
    const [doc, names] = await Promise.all([readFile("docs/tech/remotes.md"), loadRemoteNames()]);
    const documented = new Set(
      parseTables(doc)
        .flatMap((t) => t.rows.map((r) => r[0].replace(/`/g, "").trim()))
        .filter(Boolean)
    );
    const missing = names.filter((n) => !documented.has(n));
    return `
      <h1>Remotes</h1>
      <p class="muted">Les messages réseau entre client et serveur. Déclarés dans <code>src/shared/Remotes.luau</code>, documentés dans <code>docs/tech/remotes.md</code>.</p>
      ${branchBanner()}
      <div class="card" style="margin-bottom:14px">
        <strong>${names.length}</strong> remote${names.length > 1 ? "s" : ""} dans le code :
        ${names.map((n) => `<code>${esc(n)}</code>`).join(" ") || '<span class="muted">aucun</span>'}
        ${missing.length ? `<div style="margin-top:6px;color:var(--blocked)">Pas documenté${missing.length > 1 ? "s" : ""} : ${missing.map((n) => `<code>${esc(n)}</code>`).join(" ")}</div>` : names.length ? '<div class="muted" style="margin-top:6px">Tous sont documentés.</div>' : ""}
      </div>
      ${doc ? `<div class="doc">${md(doc.replace(/^# .*\n/, ""), "docs/tech/remotes.md")}</div>` : noData("docs/tech/remotes.md")}`;
  },

  async docs() {
    const files = mdFiles().sort((a, b) => {
      const rank = (p) => (p.startsWith("docs/design") ? 0 : p.startsWith("docs/") ? 1 : p.startsWith("coordination") ? 2 : 3);
      return rank(a) - rank(b) || a.localeCompare(b);
    });
    if (!files.includes(state.docPath)) state.docPath = files[0];
    const text = state.docPath ? await getText(state.docPath) : null;
    return `
      <h1>Documents</h1>
      ${branchBanner()}
      <div class="doc-list">${files
        .map((p) => `<button type="button" data-doc="${esc(p)}" class="${p === state.docPath ? "active" : ""}">${esc(p)}</button>`)
        .join("")}</div>
      ${
        text != null
          ? `<p class="muted"><a href="${esc(blobUrl(state.docPath))}" target="_blank" rel="noopener">Ouvrir ${esc(state.docPath)} sur GitHub</a></p><div class="doc">${md(text, state.docPath)}</div>`
          : noData("Ce document")
      }`;
  },

  async journal() {
    const log = await loadLog();
    return `
      <h1>Journal de passation</h1>
      <p class="muted">Chaque agent écrit ici en fin de session. Lu dans <code>coordination/LOG.md</code>.</p>
      ${branchBanner()}
      ${
        log.length
          ? `<div class="timeline">${log
              .map(
                (e) => `<div class="entry"><div class="head">${esc(e.date)} · <span class="tag">${esc(e.who || "?")}</span> · ${esc(e.task || "")}</div>
                <dl>${e.fields.map(([k, v]) => `<dt>${esc(k)}</dt><dd>${inline(v, "coordination/LOG.md")}</dd>`).join("")}</dl></div>`
              )
              .join("")}</div>`
          : noData("Le journal")
      }`;
  },

  async code() {
    const files = luauFiles();
    if (!files.length) return `<h1>Code</h1>${branchBanner()}${noData("Le code Luau")}`;
    const texts = await Promise.all(files.map((f) => getText(f.path)));
    const lines = new Map(files.map((f, i) => [f.path, (texts[i] || "").split("\n").length]));
    const totalLines = [...lines.values()].reduce((a, b) => a + b, 0);
    if (!state.codePath || !lines.has(state.codePath)) state.codePath = files[0].path;
    const byDir = new Map();
    for (const f of files) {
      const dir = f.path.includes("/") ? f.path.slice(0, f.path.lastIndexOf("/")) : ".";
      if (!byDir.has(dir)) byDir.set(dir, []);
      byDir.get(dir).push(f);
    }
    const shown = texts[files.findIndex((f) => f.path === state.codePath)] || "";
    const tops = ["src/server", "src/client", "src/shared"].map((d) => ({
      d,
      n: files.filter((f) => f.path.startsWith(d + "/")).reduce((a, f) => a + lines.get(f.path), 0),
    }));
    const maxTop = Math.max(...tops.map((t) => t.n), 1);
    return `
      <h1>Code</h1>
      <p class="muted">${files.length} fichiers Luau, ${totalLines} lignes au total.</p>
      ${branchBanner()}
      <div class="card bars" style="margin-bottom:14px">
        ${tops
          .map(
            (t) => `<div class="bar-row"><span><code>${esc(t.d.replace("src/", ""))}</code></span>
            <div class="bar-track"><div class="bar-fill" style="width:${(t.n / maxTop) * 100}%"></div></div><span class="val">${t.n} l.</span></div>`
          )
          .join("")}
      </div>
      <div class="files">
        <div class="card" style="padding:8px">
          ${[...byDir.entries()]
            .map(
              ([dir, list]) => `<div class="dir">${esc(dir)}</div><ul>${list
                .map(
                  (f) => `<li><button type="button" data-code="${esc(f.path)}" class="${f.path === state.codePath ? "active" : ""}">
                    <span>${esc(f.path.slice(dir.length + 1))}</span><span class="muted">${lines.get(f.path)}</span></button></li>`
                )
                .join("")}</ul>`
            )
            .join("")}
        </div>
        <div>
          <p class="muted" style="margin-top:0"><a href="${esc(blobUrl(state.codePath))}" target="_blank" rel="noopener">Ouvrir ${esc(state.codePath)} sur GitHub</a></p>
          <pre><code>${esc(shown)}</code></pre>
        </div>
      </div>`;
  },

  async pr() {
    const all = await getJSON(`${API}/pulls?state=all&per_page=30`).catch(() => state.pulls);
    const open = all.filter((p) => p.state === "open");
    const closed = all.filter((p) => p.state !== "open").slice(0, 10);
    const card = (p) => `<div class="card pr">
      <div class="row"><span class="ttl">#${p.number} · ${esc(p.title)}</span>
        <span class="pill ${p.merged_at ? "st-fait" : p.state === "open" ? (p.draft ? "st-libre" : "st-en-relecture") : "st-bloque"}">${
      p.merged_at ? "fusionnée" : p.state === "open" ? (p.draft ? "brouillon" : "ouverte") : "fermée"
    }</span></div>
      <div class="muted" style="font-size:13px">par ${esc(p.user.login)} · branche <code>${esc(p.head.ref)}</code> · ${esc(fmtDate(p.created_at))}</div>
      <div class="actions">
        ${p.state === "open" ? `<button type="button" data-branch="${esc(p.head.ref)}">Voir ce site avec cette PR</button>` : ""}
        <a href="${esc(p.html_url)}" target="_blank" rel="noopener"><button type="button">Ouvrir sur GitHub</button></a>
      </div>
      <details data-pr="${p.number}"><summary>Fichiers modifiés</summary><div class="muted">Chargement…</div></details>
    </div>`;
    return `
      <h1>Pull Requests</h1>
      <p class="muted">Le travail proposé par les agents, en attente de relecture ou déjà fusionné.</p>
      <h2>Ouvertes (${open.length})</h2>
      ${open.map(card).join("") || '<div class="card muted">Aucune PR ouverte.</div>'}
      ${closed.length ? `<h2>Récemment fermées</h2>${closed.map(card).join("")}` : ""}`;
  },
};

// ---------------------------------------------------------------- interactions

async function loadBranchData() {
  const tree = await getJSON(`${API}/git/trees/${encodeURIComponent(state.branch)}?recursive=1`);
  state.tree = tree.tree || [];
}

let renderSeq = 0;
async function show() {
  const seq = ++renderSeq;
  renderBranchSelect();
  renderNav({ pr: state.pulls.length || null });
  const main = $("#main");
  try {
    await loadBranchData();
    const html = await render[state.view]();
    if (seq !== renderSeq) return;
    main.innerHTML = html;
    document.title = `${VIEWS.find((v) => v.id === state.view).label} · AOT Expédition`;
  } catch (err) {
    if (seq !== renderSeq) return;
    main.innerHTML = `<div class="banner error">Impossible de charger les données : ${esc(err.message)}</div>`;
  }
}

document.addEventListener("change", (e) => {
  const t = e.target;
  if (t.id === "branch") {
    state.branch = t.value;
    go(state.view);
  } else if (t.dataset.filter) {
    state.filter[t.dataset.filter] = t.value;
    show();
  }
});

document.addEventListener("input", (e) => {
  if (e.target.id !== "cfg-search") return;
  const q = norm(e.target.value);
  for (const card of document.querySelectorAll("#cfg-groups [data-search]")) {
    card.style.display = !q || card.dataset.search.includes(q) ? "" : "none";
  }
  for (const sec of document.querySelectorAll("#cfg-groups [data-group]")) {
    sec.style.display = [...sec.querySelectorAll("[data-search]")].some((c) => c.style.display !== "none") ? "" : "none";
  }
});

document.addEventListener("click", (e) => {
  const b = e.target.closest("button");
  if (!b) return;
  if (b.id === "refresh") {
    memCache.clear();
    for (const k of Object.keys(sessionStorage)) if (k.startsWith("aot:")) sessionStorage.removeItem(k);
    init();
  } else if (b.dataset.doc) {
    go("docs", { f: b.dataset.doc });
  } else if (b.dataset.code) {
    go("code", { f: b.dataset.code });
  } else if (b.dataset.branch) {
    state.branch = b.dataset.branch;
    go("accueil");
  }
});

document.addEventListener(
  "toggle",
  async (e) => {
    const d = e.target;
    if (!(d instanceof HTMLDetailsElement) || !d.open || !d.dataset.pr || d.dataset.loaded) return;
    d.dataset.loaded = "1";
    const box = d.querySelector("div");
    try {
      const files = await getJSON(`${API}/pulls/${d.dataset.pr}/files?per_page=100`);
      box.className = "";
      box.innerHTML = `<div class="table-wrap" style="margin-top:6px"><table><tbody>${files
        .map(
          (f) => `<tr><td><code>${esc(f.filename)}</code></td><td class="muted">${esc(
            { added: "ajouté", removed: "supprimé", modified: "modifié", renamed: "renommé" }[f.status] || f.status
          )}</td><td class="num"><span class="add">+${f.additions}</span> <span class="del">−${f.deletions}</span></td></tr>`
        )
        .join("")}</tbody></table></div>`;
    } catch (err) {
      box.textContent = err.message;
    }
  },
  true
);

window.addEventListener("hashchange", () => {
  readHash();
  show();
});

async function init() {
  readHash();
  try {
    const [pulls, branches] = await Promise.all([
      getJSON(`${API}/pulls?state=open&per_page=50`),
      getJSON(`${API}/branches?per_page=100`),
    ]);
    state.pulls = pulls;
    state.branches = branches;
  } catch (err) {
    state.pulls = [];
    state.branches = [];
    console.warn(err);
  }
  show();
}

init();
