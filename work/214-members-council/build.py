#!/usr/bin/env python3
"""Builds design/214-members-council/versions/{a,b,c}.html from src/ (design A's toolkit and window, design B's
loot pieces, and this design's members' pieces). Run from anywhere: python3 work/214-members-council/build.py"""
import base64, pathlib, subprocess
here = pathlib.Path(__file__).resolve().parent
repo = here.parents[1]
media = repo / "spec/probe/BFProbe/Media"
out = repo / "design/214-members-council/versions"
site = pathlib.Path("/git/bureaucracy-forever")
def b64(p): return base64.b64encode(pathlib.Path(p).read_bytes()).decode()
def site_file(path):
    return subprocess.run(["git", "-C", str(site), "show", "ac394c2:" + path], capture_output=True, check=True).stdout
logo = subprocess.run(["magick", str(repo / "Media/Logo.tga"), "png:-"], capture_output=True, check=True).stdout
subs = {
    "ARCHIVO400": b64(media / "Archivo-Regular.ttf"), "ARCHIVO500": b64(media / "Archivo-Medium.ttf"),
    "ARCHIVO600": b64(media / "Archivo-SemiBold.ttf"), "NEWS400": b64(media / "Newsreader-Regular.ttf"),
    "NEWS600": b64(media / "Newsreader-SemiBold.ttf"), "CINZEL600": b64(media / "Cinzel-SemiBold.ttf"),
    "WORDMARK": base64.b64encode(site_file("public/brand/wordmark.png")).decode(),
    "MARK": base64.b64encode(site_file("public/brand/mark.png")).decode(),
    "LOGO": base64.b64encode(logo).decode(),
    "CSS": "".join((here / "src" / f).read_text() for f in ("style.css", "shell.css", "loot.css", "members.css")),
    "JS": (here / "src/app.js").read_text(),
}
names = {"a": "one pop-up that stacks, your rows marked", "b": "one request at a time, a For you card", "c": "one pop-up that stacks, a For you card"}
tpl = (here / "src/page.html").read_text()
out.mkdir(parents=True, exist_ok=True)
for v, n in names.items():
    html = tpl
    for k, val in {**subs, "V": v, "VU": v.upper(), "VNAME": n}.items():
        html = html.replace("{{" + k + "}}", val)
    (out / (v + ".html")).write_text(html)
    print(out / (v + ".html"), len(html))
