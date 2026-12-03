#!/usr/bin/env python3
"""Collects the Portuguese app's source code into one HTML page to read (Desktop/Portugues App Code.html)."""
import html, os, sys
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
N = "native/Portugues/Portugues/"
parts = [
  ("iPhone / iPad / Mac app (Swift)", [
    (N+"PortuguesApp.swift", "App start, window and orientation rules"),
    (N+"HomeView.swift", "Start screen: Learn, Quiz, Difficult words, topic tiles"),
    (N+"LearnSessionView.swift", "Learning with flashcards (spaced repetition)"),
    (N+"QuizView.swift", "Multiple-choice quiz"),
    (N+"DeckView.swift", "One topic: its word list"),
    (N+"FavoritesView.swift", "Starred 'difficult words'"),
    (N+"WordDetailsPane.swift", "Word details beside the card on big screens"),
    (N+"ConjugationSheet.swift", "Verb tables"),
    (N+"SettingsView.swift", "Settings"),
    (N+"ProgressStore.swift", "Remembers progress, iCloud sync"),
    (N+"Vocab.swift", "Loads the word list (bundled + online update)"),
    (N+"Speaker.swift", "Pronunciation (text to speech)"),
    (N+"Screen.swift", "Screen size helpers (iPad, Duo, small iPhones)"),
  ]),
  ("Web app – portuguesvocab.com (JavaScript)", [
    ("vokabeln/index.html", "The page"),
    ("vokabeln/app.js", "The whole web app"),
    ("vokabeln/styles.css", "Look and layout"),
    ("vokabeln/sw.js", "Offline support"),
    ("vokabeln/manifest.webmanifest", "Install as app (name, icon)"),
  ]),
]
lang = {".swift": "swift", ".js": "javascript", ".html": "xml", ".css": "css", ".webmanifest": "json"}
toc, body, total = [], [], 0
for title, files in parts:
    toc.append(f"<h3>{html.escape(title)}</h3><ol>")
    body.append(f"<h2 class=part>{html.escape(title)}</h2>")
    for path, desc in files:
        text = open(os.path.join(root, path), encoding="utf-8").read()
        n = text.count("\n") + 1; total += n
        aid = path.replace("/", "-").replace(".", "-")
        name = os.path.basename(path)
        toc.append(f'<li><a href="#{aid}">{name}</a> <span>{html.escape(desc)} · {n} lines</span></li>')
        l = lang.get(os.path.splitext(path)[1], "plaintext")
        body.append(f'<section id="{aid}"><h2>{name}</h2><p class=desc>{html.escape(desc)} — <code>{path}</code> · {n} lines · <a href="#top">↑ contents</a></p>'
                    f'<pre><code class="language-{l}">{html.escape(text)}</code></pre></section>')
    toc.append("</ol>")
page = f"""<!DOCTYPE html><html lang=en><head><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1">
<title>Português App – Code</title>
<link rel=stylesheet href="https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/styles/github.min.css" media="(prefers-color-scheme: light)">
<link rel=stylesheet href="https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/styles/github-dark.min.css" media="(prefers-color-scheme: dark)">
<style>
:root{{--bg:#fff;--fg:#1d1d1f;--mut:#6e6e73;--card:#f5f5f7;--acc:#0b7a4b}}
@media (prefers-color-scheme:dark){{:root{{--bg:#111;--fg:#eee;--mut:#9a9aa0;--card:#1c1c1e;--acc:#3ec486}}}}
body{{background:var(--bg);color:var(--fg);font:16px/1.5 -apple-system,system-ui,sans-serif;margin:0 auto;max-width:1000px;padding:16px}}
a{{color:var(--acc)}} h1{{margin:.2em 0}} .mut,.desc,li span{{color:var(--mut)}} li{{margin:.3em 0}} li span{{font-size:.9em}}
h2.part{{margin-top:2.5em;border-bottom:2px solid var(--acc)}} section h2{{margin:1.6em 0 0}}
pre{{background:var(--card);border-radius:10px;overflow-x:auto;font-size:13px;line-height:1.45;margin:.5em 0}} pre code.hljs{{background:transparent;padding:14px}}
</style></head><body id=top>
<h1>Português App 🇵🇹 – the complete code</h1>
<p class=mut>{total:,} lines in {sum(len(f) for _,f in parts)} files. Not included: the word lists (data.js, conjugations.js, renamed.js, vocab.json) – they are data, not program code.</p>
{''.join(toc)}{''.join(body)}
<script src="https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/highlight.min.js"></script>
<script src="https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/languages/swift.min.js"></script>
<script>hljs.highlightAll()</script></body></html>"""
out = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/Desktop/Portugues App Code.html")
open(out, "w", encoding="utf-8").write(page)
print("wrote", out, total, "lines")
