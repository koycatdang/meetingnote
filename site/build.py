"""Writes the website to site/public. Usage: python3 site/build.py [--final]   (without --final every page says it is a draft)"""
import hashlib, math, pathlib, sys
from pages import T, DOCS, CONTACT
D = pathlib.Path(__file__).parent; OUT = D / "public"; FINAL = "--final" in sys.argv
GH = "https://github.com/koycatdang/meetingnote"; LOGO = (D / "logo.svg").read_text().replace("<svg ", '<svg aria-hidden="true" ')
if FINAL and not CONTACT: sys.exit("STOP: set MN_CONTACT, the privacy policy needs a private address")

def v(name):
    """Browsers keep these files for hours: a changed file needs a changed address."""
    return name + "?v=" + hashlib.sha256((D / name if name == "style.css" else OUT / name).read_bytes()).hexdigest()[:10]

def waves():
    """Two bundles of sound waves, one per side of a call. Each repeats after half its width, so the drift has no seam."""
    W, H, out = 1600, 400, ""
    for name, cycles, lines in (("a", (2, 3, 5), 5), ("b", (1, 4, 3), 4)):
        paths = ""
        for n in range(lines):
            k = 1 - n / lines * .8
            pts = []
            for x in range(0, 2 * W + 1, 20):
                p = 2 * math.pi * x / W
                y = (math.sin(cycles[0] * p + n * .22) + .5 * math.sin(cycles[1] * p + 1 + n * .3)) * (.6 + .4 * math.sin(p * cycles[2] + 2))
                pts.append(f"{x} {H / 2 + y * k * 105:.0f}")
            paths += f'<path d="M{"L".join(pts)}" opacity="{.42 - n * .07:.2f}"/>'
        out += f'<svg class="w {name}" viewBox="0 0 {2 * W} {H}" preserveAspectRatio="none" fill="none" stroke="#fff" stroke-width="1.5">{paths}</svg>'
    return f'<div class="sky" aria-hidden="true"><i></i><i></i>{out}</div>'

def page(lang, name, title, desc, top, body):
    t, up = T[lang], "" if lang == "vi" else "../"
    file = "" if name == "index" else name + ".html"; other = ("en/" + file if lang == "vi" else "../" + file) or "./"
    nav = f'''<nav><a class="home" href="./">{LOGO}MeetingNote</a><a href="./#install">{t["n_install"]}</a><a href="./#tech">{t["n_tech"]}</a><a href="privacy.html">{t["n_privacy"]}</a><a href="{GH}">GitHub</a><a href="{other}" lang="{t["o"]}" hreflang="{t["o"]}">{t["other"]}</a></nav>'''
    draft = "" if FINAL else f'<div class="draft">{t["draft"]}</div>'
    html = f'''<!DOCTYPE html>
<html lang="{lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{title}</title><meta name="description" content="{desc}"><meta property="og:title" content="{title}"><meta property="og:description" content="{desc}"><meta property="og:image" content="https://mnote.sentrux.vn/app-{lang}.png"><link rel="icon" href="{up}icon.png"><link rel="stylesheet" href="{up}{v("style.css")}">{"" if FINAL else '<meta name="robots" content="noindex">'}</head>
<body>{draft}{top.replace("@NAV", nav)}
{body}
<footer><nav><span style="margin-right:auto">MeetingNote</span><a href="privacy.html">{t["n_privacy"]}</a><a href="terms.html">{t["n_terms"]}</a><a href="{GH}/releases">{t["n_rel"]}</a><a href="{GH}/issues">{t["n_bug"]}</a></nav></footer>
</body></html>'''
    p = OUT / ("" if lang == "vi" else "en") / (name + ".html"); p.parent.mkdir(parents=True, exist_ok=True); p.write_text(html)

def label(x): return x if x.endswith("?") else x + ":"

def wave(seed, on):
    return "".join(f'<b style="height:{(12 + (i * seed * 7 + i * i * 3) % 40) if on(i) else 4}px"></b>' for i in range(72))

(OUT / "style.css").write_text((D / "style.css").read_text()); (OUT / ".nojekyll").write_text("")
for lang, t in T.items():
    up = "" if lang == "vi" else "../"
    top = f'''<header class="hero">{waves()}<div class="in">@NAV<div class="lead"><div class="txt"><h1>{t["h1"]}</h1><p>{t["lead"]}</p><a class="btn" href="{GH}/releases/latest">{t["get"]}</a><a class="btn ghost" href="{GH}">{t["src"]}</a><small>{t["need"]}</small></div><div class="mark">{LOGO}</div></div>
<div class="shot"><img src="{up}{v(f"app-{lang}.png")}" width="1160" height="680" alt="{t["alt"]}"></div></div></header>'''
    me = lambda i: i % 36 < 15; them = lambda i: i % 36 > 17
    body = f'''<main><section class="band" style="padding-top:0"><div class="in"><p class="cap">{t["cap"]}</p></div></section>
<section class="band" style="padding-top:0"><div class="in"><h2>{t["h_how"]}</h2><div class="voices" aria-hidden="true"><div class="v me">{t["me"]}<i>{wave(5, me)}</i></div><div class="v">{t["others"]}<i>{wave(9, them)}</i></div></div>
<div class="grid">{"".join(f"<div><h3>{a}</h3><p>{b}</p></div>" for a, b in t["feat"])}</div></div></section>
<section class="band soft"><div class="in"><h2>{t["h_data"]}</h2><table><thead><tr>{"".join(f"<th>{c}</th>" for c in t["cols"])}</tr></thead><tbody>
{"".join(f'<tr><th scope="row">{a}</th><td data-l="{label(t["cols"][1])}">{b}</td><td data-l="{label(t["cols"][2])}">{c}</td></tr>' for a, b, c in t["data"])}</tbody></table><p style="margin-top:22px"><a href="privacy.html">{t["more"]}</a></p></div></section>
<section class="band" id="tech"><div class="in"><h2>{t["h_tech"]}</h2><p>{t["tech_lead"]}</p><table class="m"><thead><tr>{"".join(f"<th>{c}</th>" for c in t["m_cols"])}</tr></thead><tbody>
{"".join('<tr><th scope="row">' + x[0] + "</th>" + "".join(f'<td data-l="{label(t["m_cols"][i])}">{x[i]}</td>' for i in range(1, 5)) + "</tr>" for x in t["models"])}</tbody></table><p class="cap" style="margin-bottom:36px">{t["m_note"]}</p>
<div class="grid pair">{"".join(f"<div><h3>{a}</h3><p>{b}</p></div>" for a, b in t["tools"])}</div><p class="cap" style="margin-top:32px">{t["marks"]}</p></div></section>
<section class="band soft" id="install"><div class="in two"><div><h2>{t["h_inst"]}</h2><ol>{"".join(f"<li>{x}</li>" for x in t["inst"])}</ol></div><div><h2>{t["h_know"]}</h2>{"".join(f"<h3>{a}</h3><p>{b}</p>" for a, b in t["know"])}</div></div></section></main>'''
    page(lang, "index", t["title"], t["desc"], top, body)
    for name, (title, desc, text) in DOCS[lang].items():
        page(lang, name, f"{title} · MeetingNote", desc, '<header class="top"><div class="in">@NAV</div></header>', f'<main class="band"><div class="doc"><h1>{title}</h1>{text}</div></main>')
print("ok:", ", ".join(sorted(str(p.relative_to(OUT)) for p in OUT.rglob("*.html"))))
