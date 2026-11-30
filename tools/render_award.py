"""Print the MathWorks award section to PDF and count its pages.

    python tools/render_award.py MATHWORKS_AWARD_2PAGE.md

Writes <name>.html and <name>.pdf next to the Markdown file (A4, 2 cm margins,
11 pt text, like a normal project report) and prints the page count. The rule
for the award: the Future Innovators section must be at most 2 pages.

It understands the small part of Markdown our award files use: # headings,
paragraphs, "- " lists, "1. " lists, **bold**, *italic*, `code`, [text](link)
and ![caption](picture.png){width=45%} pictures (paths are relative to the .md
file). It uses Microsoft Edge (or Chrome) in headless mode to print.
"""
import html, os, re, subprocess, sys

BROWSERS = [r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
            r"C:\Program Files\Google\Chrome\Application\chrome.exe"]

CSS = """
@page { size: A4; margin: 2cm; }
body { font-family: Calibri, Arial, sans-serif; font-size: 11pt; line-height: 1.25; color: #000; margin: 0; }
h1 { font-size: 15pt; margin: 0 0 4pt; }
h2 { font-size: 12pt; margin: 8pt 0 2pt; }
h3 { font-size: 11pt; margin: 6pt 0 2pt; }
p { margin: 0 0 4pt; }
ul, ol { margin: 0 0 4pt; padding-left: 16pt; }
li { margin: 0 0 1.5pt; }
code { font-family: Consolas, monospace; font-size: 9.5pt; }
a { color: #0645ad; text-decoration: none; }
figure { margin: 4pt 0; text-align: center; break-inside: avoid; }
figure img { max-width: 100%; }
figcaption { font-size: 9pt; color: #333; }
.figs { display: flex; gap: 8pt; align-items: flex-start; justify-content: space-between; }
.figs figure { flex: 0 1 auto; }
"""

def inline(t):
    t = html.escape(t, quote=False)
    t = re.sub(r"`([^`]+)`", r"<code>\1</code>", t)
    t = re.sub(r"\*\*([^*]+)\*\*", r"<b>\1</b>", t)
    t = re.sub(r"(?<![*\w])\*([^*]+)\*(?![*\w])", r"<i>\1</i>", t)
    t = re.sub(r"\[([^\]]+)\]\(([^)\s]+)\)", r'<a href="\2">\1</a>', t)
    return t

def figure(m, base):
    cap, src, width = m.group(1), m.group(2), m.group(3) or "100%"
    path = os.path.abspath(os.path.join(base, src)).replace("\\", "/")
    return (f'<figure style="width:{width};margin-left:auto;margin-right:auto"><img src="file:///{path}" alt="{html.escape(cap)}">'
            f"<figcaption>{inline(cap)}</figcaption></figure>")

def to_html(md, base):
    out, para, lst = [], [], None
    def flush():
        nonlocal para, lst
        if para:
            out.append("<p>" + inline(" ".join(para)) + "</p>"); para = []
        if lst:
            out.append(f"<{lst[0]}>" + "".join(f"<li>{inline(x)}</li>" for x in lst[1]) + f"</{lst[0]}>"); lst = None
    figrow = []
    for raw in md.splitlines():
        line = raw.rstrip()
        img = re.fullmatch(r"!\[(.*)\]\((\S+)\)(?:\{width=(\d+%)\})?", line.strip())
        if img:
            flush(); figrow.append(figure(img, base)); continue
        if figrow:
            out.append('<div class="figs">' + "".join(figrow) + "</div>" if len(figrow) > 1 else figrow[0]); figrow = []
        if not line.strip() or line.strip().startswith("<!--"):
            flush(); continue
        h = re.match(r"(#{1,3})\s+(.*)", line)
        if h:
            flush(); n = len(h.group(1)); out.append(f"<h{n}>{inline(h.group(2))}</h{n}>"); continue
        b = re.match(r"\s*[-*]\s+(.*)", line)
        o = re.match(r"\s*\d+\.\s+(.*)", line)
        if b or o:
            kind = "ul" if b else "ol"
            if para: flush()
            if lst and lst[0] != kind: flush()
            if not lst: lst = (kind, [])
            lst[1].append((b or o).group(1)); continue
        if lst and raw.startswith(("  ", "\t")):
            lst[1][-1] += " " + line.strip(); continue
        if lst: flush()
        para.append(line.strip())
    if figrow:
        out.append('<div class="figs">' + "".join(figrow) + "</div>" if len(figrow) > 1 else figrow[0])
    flush()
    return out

def main(md_path):
    md_path = os.path.abspath(md_path)
    base = os.path.dirname(md_path)
    stem = os.path.splitext(md_path)[0]
    body = "\n".join(to_html(open(md_path, encoding="utf-8").read(), base))
    page = f'<!doctype html><html><head><meta charset="utf-8"><title>MathWorks Modeling Award</title><style>{CSS}</style></head><body>{body}</body></html>'
    open(stem + ".html", "w", encoding="utf-8").write(page)
    browser = next((b for b in BROWSERS if os.path.exists(b)), None)
    if not browser:
        sys.exit("no Edge or Chrome found")
    pdf = stem + ".pdf"
    if os.path.exists(pdf):
        os.remove(pdf)
    subprocess.run([browser, "--headless=new", "--disable-gpu", "--no-pdf-header-footer",
                    "--allow-file-access-from-files", f"--print-to-pdf={pdf}",
                    "file:///" + (stem + ".html").replace("\\", "/")], check=True, timeout=120,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    from pypdf import PdfReader
    n = len(PdfReader(pdf).pages)
    words = len(re.sub(r"!\[.*?\]\(.*?\)|<!--.*?-->", "", open(md_path, encoding="utf-8").read(), flags=re.S).split())
    print(f"{os.path.basename(pdf)}: {n} page(s), about {words} words")
    return n

if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
