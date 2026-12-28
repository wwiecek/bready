"""Assemble the public site from the standalone reports, from project root."""

from html import escape
from pathlib import Path
import re
from shutil import copyfile

output = Path("website/_site")
pages = {
    "replication/": ("Replication", "replication/review.html"),
    "": ("Sensitivity analysis", "sensitivity-report.html"),
    "weights/": ("Exploration of weights", "replication/weights.html"),
    "weight-wheel/": ("Weight wheel", "replication/weight-wheel.html"),
    "pca/": ("PCA", "website/pca/pca.html"),
}
local_links = {
    "review.html": "replication/",
    "weights.html": "weights/",
    "weight-wheel.html": "weight-wheel/",
}

for route, (title, source) in pages.items():
    prefix = "../" if route else "./"
    tabs = []
    for target, (label, _) in pages.items():
        current = ' aria-current="page"' if target == route else ""
        tabs.append(f'<a href="{prefix}{target}"{current}>{label}</a>')
    nav = (
        '<div class="site-banner">'
        f'<a class="site-brand" href="{prefix}">B-READY 2025</a>'
        '<nav aria-label="Project pages" class="site-nav">'
        f'{"".join(tabs)}</nav>'
        '<a class="site-github" href="https://github.com/wwiecek/bready">GitHub</a>'
        '</div>'
    )
    html = Path(source).read_text(encoding="utf-8")
    if route:
        html = re.sub(r"<title>.*?</title>",
                      f"<title>{escape(title)} | B-READY 2025</title>", html, count=1)
    else:
        html = html.replace("<body>", '<body class="site-sensitivity">', 1)
        nav += '\n<div class="site-report">'
        html = html.replace("</body>", "</div>\n</body>", 1)
    html = html.replace("</head>", f'<link rel="stylesheet" href="{prefix}site.css">\n</head>', 1)
    html, inserted = re.subn(r"<body([^>]*)>", lambda match: match[0] + "\n" + nav,
                             html, count=1)
    if inserted != 1:
        raise ValueError(f"Missing HTML body in {source}")
    for old, new in local_links.items():
        html = html.replace(f'href="{old}"', f'href="{prefix}{new}"')
    if not route:
        html = re.sub(r'(class="csv-button" href=")data:[^"]+', r"\1robustness.csv", html)
    footer = (f'<footer class="site-footer"><a href="{prefix}LICENSE-world-bank.txt">'
              'World Bank reproducibility package licence</a></footer>')
    html = html.replace("</body>", footer + "\n</body>", 1)
    destination = output / route / "index.html"
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(html, encoding="utf-8")

copyfile("website/site.css", output / "site.css")
copyfile("sensitivity/group-drop/robustness.csv", output / "robustness.csv")
copyfile("LICENSE-world-bank.txt", output / "LICENSE-world-bank.txt")
