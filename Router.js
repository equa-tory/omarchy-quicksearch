// Quicksearch routing core.
//
// Pure logic, no QML imports: QML loads it with `import "Router.js" as Router`
// and the test suite loads the same file under node. Keep it that way — every
// branch here is covered by tests/test_router.mjs.

var DEFAULT_CONFIG = {
  version: 1,
  defaultEngine: "ddg",
  engines: [
    { keyword: "ddg", name: "DuckDuckGo", url: "https://duckduckgo.com/?q={input}", icon: "󰇥" },
    { keyword: "g", name: "Google", url: "https://www.google.com/search?q={input}", icon: "󰊭" },
    { keyword: "gg", name: "ChatGPT", url: "https://chatgpt.com/?q={input}", icon: "󰚩" },
    { keyword: "x", name: "X", url: "https://x.com/search?q={input}", icon: "" },
    { keyword: "v", name: "YouTube", url: "https://www.youtube.com/results?search_query={input}", icon: "󰗃" },
    { keyword: "gh", name: "GitHub", url: "https://github.com/search?q={input}", icon: "" },
    { keyword: "w", name: "Wikipedia", url: "https://en.wikipedia.org/w/index.php?search={input}", icon: "" },
    { keyword: "aur", name: "AUR", url: "https://aur.archlinux.org/packages?K={input}", icon: "" }
  ]
};

// A token is domain-ish when it has no spaces, at least one internal dot, and
// ends in a 2+ letter TLD. Path/query/fragment after the host are allowed.
var URL_WITH_SCHEME = /^[a-z][a-z0-9+.-]*:\/\//i;
var BARE_DOMAIN = /^([a-z0-9-]+\.)+[a-z]{2,}([\/:?#].*)?$/i;

function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function deepClone(value) {
  return JSON.parse(JSON.stringify(value));
}

function cleanString(value) {
  return typeof value === "string" ? value.trim() : "";
}

// Accepts a parsed object OR a raw JSON string (what FileView hands us).
// Always returns a usable config plus an optional human-readable warning,
// so a broken file degrades to defaults instead of a dead panel.
function normalizeConfig(raw) {
  var parsed = raw;
  var warning = "";

  if (typeof raw === "string") {
    var text = raw.trim();
    if (text === "") return { config: deepClone(DEFAULT_CONFIG), warning: "" };
    try {
      parsed = JSON.parse(text);
    } catch (e) {
      return { config: deepClone(DEFAULT_CONFIG), warning: "quicksearch.json is not valid JSON — using defaults" };
    }
  }

  if (!isPlainObject(parsed)) {
    return { config: deepClone(DEFAULT_CONFIG), warning: "quicksearch.json is not an object — using defaults" };
  }

  var engines = [];
  var seen = {};
  var sourceEngines = Array.isArray(parsed.engines) ? parsed.engines : [];
  for (var i = 0; i < sourceEngines.length; i++) {
    var entry = sourceEngines[i];
    if (!isPlainObject(entry)) continue;
    var keyword = cleanString(entry.keyword).toLowerCase();
    var url = cleanString(entry.url);
    if (!keyword || !url) continue;
    if (seen[keyword]) continue;
    seen[keyword] = true;
    engines.push({
      keyword: keyword,
      name: cleanString(entry.name) || keyword,
      url: url,
      icon: cleanString(entry.icon)
    });
  }

  if (engines.length === 0) {
    engines = deepClone(DEFAULT_CONFIG.engines);
    if (sourceEngines.length > 0) warning = "No usable engines in quicksearch.json — using defaults";
  }

  var defaultEngine = cleanString(parsed.defaultEngine).toLowerCase();
  if (!defaultEngine || !seen[defaultEngine]) {
    if (!engines.some(function (e) { return e.keyword === defaultEngine; })) {
      if (defaultEngine) warning = warning || ("Default engine \"" + defaultEngine + "\" not found — using \"" + engines[0].keyword + "\"");
      defaultEngine = engines[0].keyword;
    }
  }

  return {
    config: { version: 1, defaultEngine: defaultEngine, engines: engines },
    warning: warning
  };
}

function findEngine(config, keyword) {
  if (!keyword) return null;
  var wanted = keyword.toLowerCase();
  var engines = config.engines || [];
  for (var i = 0; i < engines.length; i++) {
    if (engines[i].keyword.toLowerCase() === wanted) return engines[i];
  }
  return null;
}

function defaultEngineOf(config) {
  return findEngine(config, config.defaultEngine) || (config.engines && config.engines[0]) || null;
}

function looksLikeUrl(text) {
  if (/\s/.test(text)) return false;
  if (URL_WITH_SCHEME.test(text)) return true;
  return BARE_DOMAIN.test(text);
}

function normalizeUrl(text) {
  return URL_WITH_SCHEME.test(text) ? text : "https://" + text;
}

// Substitutes every {input} with the URL-encoded query. A template with no
// {input} is treated as a bookmark and opened verbatim.
function buildUrl(engine, query) {
  if (!engine || !engine.url) return "";
  if (engine.url.indexOf("{input}") === -1) return engine.url;
  return engine.url.split("{input}").join(encodeURIComponent(query || ""));
}

function isBookmark(engine) {
  return !!engine && !!engine.url && engine.url.indexOf("{input}") === -1;
}

// Core resolution. Returns one of:
//   { mode: "empty" }
//   { mode: "url",     url }
//   { mode: "keyword", target, query, url }
//   { mode: "default", target, query, url }
//   { mode: "error",   message }
//
// Keyword routing rules for a leading token that matches an engine:
//   - bookmark engine (no {input})  → always opens the bookmark, "v" or "v x" alike
//   - template engine               → routes only when there is a query after it
//   - a leading "!" forces the route either way ("!v" opens with an empty query)
function resolve(config, rawText, forceDefault) {
  var text = typeof rawText === "string" ? rawText.trim() : "";
  if (text === "") return { mode: "empty" };

  var fallback = defaultEngineOf(config);
  if (!fallback) return { mode: "error", message: "No search engines configured" };

  if (forceDefault) {
    return { mode: "default", target: fallback, query: text, url: buildUrl(fallback, text) };
  }

  if (looksLikeUrl(text)) {
    return { mode: "url", url: normalizeUrl(text) };
  }

  var firstSpace = text.search(/\s/);
  var head = firstSpace > 0 ? text.slice(0, firstSpace) : text;
  var rest = firstSpace > 0 ? text.slice(firstSpace + 1).trim() : "";
  var forced = head.charAt(0) === "!";
  var bareHead = forced ? head.slice(1) : head;
  var engine = findEngine(config, bareHead);

  if (engine && (forced || isBookmark(engine) || rest !== "")) {
    return { mode: "keyword", target: engine, query: rest, url: buildUrl(engine, rest) };
  }

  return { mode: "default", target: fallback, query: text, url: buildUrl(fallback, text) };
}

// One-line description of where Enter will land, for the panel's preview row.
// `minimal` (used by the panel) stays quiet for a plain default-engine search —
// it only speaks up when routing does something the user might not expect.
function previewText(config, rawText, forceDefault, minimal) {
  var r = resolve(config, rawText, forceDefault);
  switch (r.mode) {
    case "empty": return "";
    case "error": return r.message;
    case "url": return "Open  " + r.url;
    case "keyword":
      return isBookmark(r.target) ? "Open  " + r.target.name
                                  : r.target.name + "  ·  " + r.query;
    case "default":
      return minimal ? "" : r.target.name + "  ·  " + r.query;
  }
  return "";
}

// Editor-side validation. originalKeyword lets an edit keep its own keyword.
function validateEngine(engine, allEngines, originalKeyword) {
  var keyword = cleanString(engine && engine.keyword).toLowerCase();
  var name = cleanString(engine && engine.name);
  var url = cleanString(engine && engine.url);

  if (!keyword) return { ok: false, error: "Keyword is required" };
  if (/\s/.test(keyword)) return { ok: false, error: "Keyword cannot contain spaces" };
  if (!name) return { ok: false, error: "Name is required" };
  if (!url) return { ok: false, error: "URL is required" };
  if (!/^https?:\/\//i.test(url)) return { ok: false, error: "URL must start with http:// or https://" };

  var original = cleanString(originalKeyword).toLowerCase();
  var list = allEngines || [];
  for (var i = 0; i < list.length; i++) {
    var other = list[i].keyword.toLowerCase();
    if (other === keyword && other !== original) {
      return { ok: false, error: "Keyword \"" + keyword + "\" is already used" };
    }
  }

  var isBookmark = url.indexOf("{input}") === -1;
  return { ok: true, error: "", isBookmark: isBookmark };
}

var API = {
  DEFAULT_CONFIG: DEFAULT_CONFIG,
  normalizeConfig: normalizeConfig,
  resolve: resolve,
  previewText: previewText,
  buildUrl: buildUrl,
  findEngine: findEngine,
  defaultEngineOf: defaultEngineOf,
  looksLikeUrl: looksLikeUrl,
  normalizeUrl: normalizeUrl,
  validateEngine: validateEngine
};

// Inert under QML (no CommonJS there); picked up by the node test runner.
if (typeof module !== "undefined" && module.exports) module.exports = API;
