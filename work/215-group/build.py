#!/usr/bin/env python3
"""Builds design/215-group/index.html (version A, approved) from src/, on design A's toolkit (work/212-addon-look/src).
Versions B and C were written to versions/ while Robert chose; their captures are in screenshots/all/.
Run from anywhere: python3 work/215-group/build.py"""
import base64, pathlib, subprocess
here = pathlib.Path(__file__).resolve().parent
repo = here.parents[1]
media = repo / "spec/probe/BFProbe/Media"
kit = repo / "work/212-addon-look/src"  # design A, the style authority
out = repo / "design/215-group"
site = pathlib.Path("/git/bureaucracy-forever")
def b64(p): return base64.b64encode(pathlib.Path(p).read_bytes()).decode()
def site_file(path):  # site commit ac394c2, as design A
    return subprocess.run(["git", "-C", str(site), "show", "ac394c2:" + path], capture_output=True, check=True).stdout
logo = subprocess.run(["magick", str(repo / "Media/Logo.tga"), "png:-"], capture_output=True, check=True).stdout
subs = {
    "ARCHIVO400": b64(media / "Archivo-Regular.ttf"), "ARCHIVO500": b64(media / "Archivo-Medium.ttf"),
    "ARCHIVO600": b64(media / "Archivo-SemiBold.ttf"), "NEWS400": b64(media / "Newsreader-Regular.ttf"),
    "NEWS600": b64(media / "Newsreader-SemiBold.ttf"), "CINZEL600": b64(media / "Cinzel-SemiBold.ttf"),
    "WORDMARK": base64.b64encode(site_file("public/brand/wordmark.png")).decode(),
    "MARK": base64.b64encode(site_file("public/brand/mark.png")).decode(),
    "LOGO": base64.b64encode(logo).decode(),
    "CSS": (kit / "style.css").read_text() + (kit / "shell.css").read_text() + (here / "src/group.css").read_text(),
    "JS": (here / "src/app.js").read_text(),
}
names = {"a": "stacked like the raid page"}
tpl = (here / "src/page.html").read_text()
out.mkdir(parents=True, exist_ok=True)
for v, n in names.items():
    html = tpl
    for k, val in {**subs, "V": v, "VU": v.upper(), "VNAME": n}.items():
        html = html.replace("{{" + k + "}}", val)
    (out / "index.html").write_text(html)
    print(out / "index.html", len(html))
