"""Builds the website into dist/.

Fills in the domain name and prints the page to a one-page PDF resume, so the
site and the PDF can't drift apart. Needs Google Chrome.

Usage: python scripts/build_site.py DOMAIN
"""

import functools
import http.server
import os
import re
import shutil
import subprocess
import sys
import threading
from pathlib import Path

from pypdf import PdfReader

ROOT = Path(__file__).resolve().parent.parent
DIST = ROOT / "dist"
PDF = DIST / "omar-al-qinneh-resume.pdf"


class QuietHandler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass


def copy_site(domain):
    shutil.rmtree(DIST, ignore_errors=True)
    shutil.copytree(ROOT / "website", DIST)
    for page in DIST.glob("*.html"):
        page.write_text(page.read_text("utf-8").replace("{{DOMAIN}}", domain), "utf-8")


def make_pdf():
    handler = functools.partial(QuietHandler, directory=DIST)
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    subprocess.run(
        [
            os.environ.get("CHROME", "google-chrome"),
            "--headless",
            "--no-sandbox",
            "--no-pdf-header-footer",
            "--virtual-time-budget=5000",
            f"--print-to-pdf={PDF}",
            f"http://127.0.0.1:{server.server_port}/",
        ],
        check=True,
        timeout=90,
        stderr=subprocess.DEVNULL,
    )
    server.shutdown()


def check(domain):
    problems = []

    pdf = PdfReader(PDF)
    if len(pdf.pages) != 1:
        problems.append(f"the PDF has {len(pdf.pages)} pages instead of 1")
    if domain not in pdf.pages[0].extract_text():
        problems.append("the PDF doesn't mention the domain")

    for page in DIST.glob("*.html"):
        html = page.read_text("utf-8")
        if "{{" in html:
            problems.append(f"{page.name} has an unfilled placeholder")
        for link in re.findall(r'(?:href|src)="([^"]+)"', html):
            if re.match(r"(https?:|mailto:|data:|#)", link) or link == "/":
                continue
            if not (DIST / link.lstrip("/")).is_file():
                problems.append(f"{page.name} links to a missing file: {link}")

    if problems:
        sys.exit("Build failed:\n- " + "\n- ".join(problems))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    copy_site(sys.argv[1])
    make_pdf()
    check(sys.argv[1])
    print(f"Built {DIST}")
