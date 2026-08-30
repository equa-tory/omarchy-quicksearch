// Routing table tests. Run: node tests/test_router.mjs
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";
import path from "node:path";

const require = createRequire(import.meta.url);
const here = path.dirname(fileURLToPath(import.meta.url));
const Router = require(path.join(here, "..", "Router.js"));

let passed = 0;
let failed = 0;

function eq(actual, expected, label) {
  const a = JSON.stringify(actual);
  const e = JSON.stringify(expected);
  if (a === e) {
    passed++;
  } else {
    failed++;
    console.error(`FAIL  ${label}\n      expected ${e}\n      got      ${a}`);
  }
}

function ok(cond, label) {
  if (cond) { passed++; } else { failed++; console.error(`FAIL  ${label}`); }
}

const { config } = Router.normalizeConfig({
  version: 1,
  defaultEngine: "ddg",
  engines: [
    { keyword: "ddg", name: "DuckDuckGo", url: "https://duckduckgo.com/?q={input}" },
    { keyword: "v", name: "YouTube", url: "https://www.youtube.com/results?search_query={input}" },
    { keyword: "gh", name: "GitHub", url: "https://github.com/search?q={input}" },
    { keyword: "hn", name: "Hacker News", url: "https://news.ycombinator.com" }
  ]
});

// --- bare keyword routing ---
eq(Router.resolve(config, "v lofi beats").mode, "keyword", "bare keyword routes");
eq(Router.resolve(config, "v lofi beats").url,
  "https://www.youtube.com/results?search_query=lofi%20beats", "keyword builds encoded url");
eq(Router.resolve(config, "gh quickshell/quickshell").url,
  "https://github.com/search?q=quickshell%2Fquickshell", "slash in query is encoded");

// --- lone keyword must NOT route ---
eq(Router.resolve(config, "v").mode, "default", "lone keyword falls through to default");
eq(Router.resolve(config, "v").url, "https://duckduckgo.com/?q=v", "lone keyword searched literally");
eq(Router.resolve(config, "  v  ").mode, "default", "lone keyword with padding still falls through");

// --- ! prefix forces the route ---
eq(Router.resolve(config, "!v cats").mode, "keyword", "! prefix still routes to keyword");
eq(Router.resolve(config, "!v cats").url,
  "https://www.youtube.com/results?search_query=cats", "! prefix stripped from token");
eq(Router.resolve(config, "!gh").mode, "keyword", "lone ! keyword is forced through");
eq(Router.resolve(config, "!gh").url, "https://github.com/search?q=", "forced template gets empty query");

// --- bookmark keyword opens with no query ---
eq(Router.resolve(config, "hn").mode, "keyword", "lone bookmark keyword routes");
eq(Router.resolve(config, "hn").url, "https://news.ycombinator.com", "lone bookmark opens the url");
eq(Router.previewText(config, "hn"), "Open  Hacker News", "preview names the bookmark");

// --- forceDefault (Ctrl+Enter) ---
eq(Router.resolve(config, "v for vendetta", true).mode, "default", "forceDefault skips keyword parse");
eq(Router.resolve(config, "v for vendetta", true).url,
  "https://duckduckgo.com/?q=v%20for%20vendetta", "forceDefault searches whole phrase");
eq(Router.resolve(config, "v for vendetta", false).mode, "keyword", "without force, v-prefix routes");

// --- URL passthrough ---
eq(Router.resolve(config, "https://example.com/a?b=1").mode, "url", "full url passes through");
eq(Router.resolve(config, "https://example.com/a?b=1").url, "https://example.com/a?b=1", "url unchanged");
eq(Router.resolve(config, "github.com").mode, "url", "bare domain detected as url");
eq(Router.resolve(config, "github.com").url, "https://github.com", "bare domain gets https scheme");
eq(Router.resolve(config, "wiki.archlinux.org/title/Systemd").mode, "url", "domain with path is url");
eq(Router.resolve(config, "hello world").mode, "default", "two plain words are a search");
eq(Router.resolve(config, "3.14 as a fraction").mode, "default", "dotted token with spaces is a search");

// --- bookmark (no {input}) ---
eq(Router.resolve(config, "hn whatever").mode, "keyword", "bookmark keyword routes");
eq(Router.resolve(config, "hn whatever").url, "https://news.ycombinator.com", "bookmark ignores query");

// --- default engine fallback ---
eq(Router.resolve(config, "just a normal search").mode, "default", "plain text hits default");
eq(Router.resolve(config, "unknownkw thing").mode, "default", "unknown keyword hits default");
eq(Router.resolve(config, "unknownkw thing").url,
  "https://duckduckgo.com/?q=unknownkw%20thing", "unknown keyword kept in query");
eq(Router.resolve(config, "").mode, "empty", "empty input is empty mode");
eq(Router.resolve(config, "    ").mode, "empty", "whitespace-only input is empty mode");

// --- config normalization ---
const bad = Router.normalizeConfig("{ not json");
eq(bad.config.engines.length, Router.DEFAULT_CONFIG.engines.length, "broken JSON falls back to defaults");
ok(bad.warning.length > 0, "broken JSON surfaces a warning");

const empty = Router.normalizeConfig("");
eq(empty.config.defaultEngine, "ddg", "empty file yields default config");
ok(empty.warning === "", "empty file is not a warning (first run)");

const missingDefault = Router.normalizeConfig({
  defaultEngine: "nope",
  engines: [{ keyword: "x", name: "X", url: "https://x/?q={input}" }]
});
eq(missingDefault.config.defaultEngine, "x", "unknown defaultEngine falls back to first engine");
ok(missingDefault.warning.length > 0, "unknown defaultEngine warns");

const dupes = Router.normalizeConfig({
  defaultEngine: "a",
  engines: [
    { keyword: "a", name: "A", url: "https://a/?q={input}" },
    { keyword: "a", name: "A2", url: "https://a2/?q={input}" },
    { keyword: "", name: "bad", url: "https://b" },
    { keyword: "c" }
  ]
});
eq(dupes.config.engines.map(e => e.keyword), ["a"], "dupes and invalid entries are dropped");

// --- previewText ---
eq(Router.previewText(config, "v cats"), "YouTube  ·  cats", "preview shows target and query");
eq(Router.previewText(config, "plain"), "DuckDuckGo  ·  plain", "preview shows default target");
eq(Router.previewText(config, "github.com"), "Open  https://github.com", "preview shows url open");
eq(Router.previewText(config, ""), "", "preview empty for empty input");
eq(Router.previewText(config, "plain", false, true), "", "minimal preview stays quiet for plain search");
eq(Router.previewText(config, "v cats", false, true), "YouTube  ·  cats", "minimal preview still shows keyword route");

// --- validateEngine ---
ok(Router.validateEngine({ keyword: "y", name: "Y", url: "https://y/?q={input}" }, config.engines).ok,
  "valid new engine passes");
ok(!Router.validateEngine({ keyword: "v", name: "V", url: "https://v/?q={input}" }, config.engines).ok,
  "duplicate keyword rejected");
ok(Router.validateEngine({ keyword: "v", name: "V", url: "https://v/?q={input}" }, config.engines, "v").ok,
  "editing an engine may keep its own keyword");
ok(!Router.validateEngine({ keyword: "z z", name: "Z", url: "https://z" }, config.engines).ok,
  "keyword with space rejected");
ok(!Router.validateEngine({ keyword: "z", name: "Z", url: "ftp://z" }, config.engines).ok,
  "non-http url rejected");
ok(Router.validateEngine({ keyword: "hn2", name: "HN2", url: "https://news.ycombinator.com" }, config.engines).isBookmark,
  "template without {input} flagged as bookmark");

console.log(`\n${passed} passed, ${failed} failed`);
process.exit(failed === 0 ? 0 : 1);
