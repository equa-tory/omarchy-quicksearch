# Quicksearch

A keyboard-summoned search bar for the [Omarchy](https://omarchy.org) shell.
Press a key anywhere, type, hit Enter, land in your browser.

- **One key, from anywhere.** Default `ALT + SPACE`. No bar icon.
- **Bare-keyword quicklinks.** `v cats` → YouTube, `gh quickshell` → GitHub.
  You define the keywords and the URL templates.
- **Configurable default engine.** DuckDuckGo out of the box.
- **URLs pass straight through.** `github.com` opens the site, not a search.
- **Edit quicklinks without leaving the keyboard.** `Ctrl+,` inside the panel.

![preview](preview.png)

## Install

```bash
omarchy plugin add https://github.com/equa-tory/omarchy-quicksearch.git --enable --yes
git -C ~/.config/omarchy/plugins/io.github.equa-tory.quicksearch pull   # if already added
```

Then bind a key (this edits `~/.config/hypr/bindings.lua`, with a backup):

```bash
python3 ~/.config/omarchy/plugins/io.github.equa-tory.quicksearch/scripts/bindings.py set "ALT + SPACE"
```

Or do both at once:

```bash
~/.config/omarchy/plugins/io.github.equa-tory.quicksearch/install.sh
```

The key binding is separate from `omarchy plugin add` on purpose — the plugin
installer never edits your Hyprland config. Run `bindings.py` yourself, or add
the line by hand:

```lua
o.bind("ALT + SPACE", "Quicksearch", "omarchy-shell shell toggle io.github.equa-tory.quicksearch {}")
```

## Using it

| Key | Action |
|---|---|
| `Enter` | Search / open. Keyword prefix routes to that quicklink. |
| `Ctrl+Enter` | Force the default engine, ignoring any keyword prefix (`v for vendetta`). |
| `Ctrl+,` | Edit quicklinks. |
| `Esc` | Clear the field, then close. |
| click a chip | Prefill its keyword. |

Routing, in order: empty input does nothing → a URL (`https://…` or a bare
`host.tld/…`) opens directly → a first word that matches a keyword **with text
after it** routes to that quicklink → everything else searches the default
engine. A lone keyword (`v` by itself) is just searched — routing needs a
query. A leading `!` (`!v cats`) forces the keyword read if you ever need it.

## Configuration

`~/.config/omarchy/quicksearch.json`, created on first run, reloaded when you
save it:

```json
{
  "version": 1,
  "defaultEngine": "ddg",
  "engines": [
    { "keyword": "ddg", "name": "DuckDuckGo", "url": "https://duckduckgo.com/?q={input}", "icon": "" },
    { "keyword": "v",   "name": "YouTube",    "url": "https://www.youtube.com/results?search_query={input}", "icon": "" },
    { "keyword": "hn",  "name": "Hacker News","url": "https://news.ycombinator.com", "icon": "" }
  ]
}
```

- `{input}` is replaced with the URL-encoded query.
- A template with **no** `{input}` is a bookmark — the keyword opens it directly.
- `icon` is one Nerd Font glyph (optional).
- `defaultEngine` is a `keyword`. If it is missing or wrong, the first engine wins.
- A broken file falls back to the built-in defaults and shows a warning in the
  panel rather than breaking the key.

## Changing or removing the key

```bash
python3 scripts/bindings.py set "SUPER + P"   # rebind
python3 scripts/bindings.py status            # show current
python3 scripts/bindings.py remove            # remove the managed block
```

## Known limitations

- The panel appears on one monitor (the primary), like Omarchy's own emoji and
  clipboard overlays.

## Development

```bash
node tests/test_router.mjs                              # routing table
omarchy plugin validate .                               # manifest
omarchy-shell shell toggle io.github.equa-tory.quicksearch '{}'          # open
omarchy-shell shell toggle io.github.equa-tory.quicksearch '{"view":"editor"}'  # open the editor
```

Saving any file under `~/.config/omarchy/plugins/` hot-reloads QML. Changes to
`Router.js` need a full `omarchy-restart-shell` (the JS import is cached).

## License

MIT — see [LICENSE](LICENSE).
