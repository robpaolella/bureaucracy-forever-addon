#!/usr/bin/env python3
"""Build design/198-roster-tab/versions/{a,b,c}.html from revision 1's approved index.html (the host)."""
import sys, pathlib

here = pathlib.Path(__file__).parent
out_dir = pathlib.Path(sys.argv[1])
host = (out_dir.parent / "host.html").read_text()
rt_js = (here / "roster.js").read_text()
rt_css = (here / "roster.css").read_text()

def rep(s, old, new, count=1):
    n = s.count(old)
    if n != count:
        raise SystemExit(f"expected {count} of {old[:70]!r}, found {n}")
    return s.replace(old, new)

base = rep(host, "</style>", rt_css + "</style>")
# Switcher lists: only this design's states
a = base.index("const GROUPS = [")
b = base.index("const STATE_IDS = GROUPS.flatMap((g) => g[1]);")
base = base[:a] + rt_js + "\nconst GROUPS = RT_GROUPS;\nconst LABELS = RT_LABELS;\n" + base[b:]
base = rep(base, "function sceneFor(state, V) {\n", "function sceneFor(state, V) {\n  return rosterScene(state, V);\n")
# The window gains a fourth tab, Roster; the other tabs are inert here (their screens are unchanged)
base = rep(base, 'const tabs = ["Awards", "Reserves", "Sync"].map((t) => {', 'const tabs = ["Awards", "Reserves", "Sync", "Roster"].map((t) => {')
base = rep(base, 'const target = id === "awards" ? (o.readOnly ? "awards-officer" : "awards") : id === "reserves" ? "reserves" : "sync-loaded";',
           'const target = id === "roster" ? "typical" : "";')
base = rep(base, 'btn("Test drop", { size: "tiny", goto: "practice" })', 'btn("Test drop", { size: "tiny" })')
base = rep(base, 'data-goto="awards" aria-label="Bureaucracy Forever: open the window"', 'data-goto="typical" aria-label="Bureaucracy Forever: open the window"')
# The Skip people who declined checkbox toggles locally
base = rep(base, '    const v = e.target.closest("[data-focus], [data-page]");\n',
           '    const sk = e.target.closest("[data-rt-skip]");\n'
           '    if (sk) { VIEW.rt = { skip: sk.dataset.rtSkip === "1" }; render("view"); return; }\n'
           '    const v = e.target.closest("[data-focus], [data-page]");\n')

for key in sys.argv[2:] or ["a", "b", "c"]:
    s = rep(base, 'boot(VERSIONS["d"]);', f'boot(Object.assign({{}}, VERSIONS.d, {{ letter: "{key.upper()}", name: RT_V.{key}.name, blurb: RT_V.{key}.blurb, rtKey: "{key}" }}));')
    s = rep(s, "<title>Design #9, version D: loot pop-up and officers' window</title>",
            f"<title>Design #198, version {key.upper()}: the Roster tab</title>")
    (out_dir / f"{key}.html").write_text(s)
    print("wrote", out_dir / f"{key}.html", len(s))
