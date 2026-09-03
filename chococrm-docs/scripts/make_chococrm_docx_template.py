#!/usr/bin/env python3
"""Build a reusable ChocoCRM official-document base template.

Takes the house reference document, strips its body, and keeps everything that
carries the house identity: styles.xml, theme, numbering, headers (logo + address
block), footers (filename / classification / page number) and page setup.
"""
import copy, os, re, shutil, zipfile
from docx import Document

SRC = "raw/[Choco-Internal] LMS_Performance_Test_Report_V1.0 (1).docx"
OUT = "_templates/chococrm-docx/ChocoCRM-Official-Base.docx"

os.makedirs(os.path.dirname(OUT), exist_ok=True)
shutil.copy(SRC, OUT)

# 1. strip the body, keep the final sectPr (page size, margins, header/footer refs)
doc = Document(OUT)
body = doc.element.body
sectPr = body.find('{http://schemas.openxmlformats.org/wordprocessingml/2006/main}sectPr')
keep = copy.deepcopy(sectPr) if sectPr is not None else None
for child in list(body):
    body.remove(child)
if keep is not None:
    body.append(keep)
doc.save(OUT)

# 2. relax the hard-coded classification word in the footers so each document
#    can carry its own marking, and drop the stale source filename
tmp = OUT + ".tmp"
# image1-4 belonged to the reference report's body, which is gone. Only image5
# (the header logo) is still referenced; dropping the rest saves ~1 MB per document.
DEAD = {"word/media/image1.png", "word/media/image2.png",
        "word/media/image3.png", "word/media/image4.png"}
with zipfile.ZipFile(OUT) as zin, zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as zout:
    for item in zin.infolist():
        if item.filename in DEAD:
            continue
        data = zin.read(item.filename)
        if item.filename == "word/_rels/document.xml.rels":
            s2 = data.decode("utf-8")
            s2 = re.sub(r'<Relationship[^>]*Target="media/image[1-4]\.png"[^>]*/>', "", s2)
            data = s2.encode("utf-8")
        if item.filename in ("word/footer2.xml", "word/footer3.xml"):
            s = data.decode("utf-8")
            s = s.replace("RESTRICTED", "CONFIDENTIAL")
            s = re.sub(r'<w:t[^>]*>\[Choco-Internal\][^<]*</w:t>', '<w:t xml:space="preserve"></w:t>', s)
            data = s.encode("utf-8")
        zout.writestr(item, data)
os.replace(tmp, OUT)

d = Document(OUT)
print("base template:", OUT)
print("  body elements:", len(d.element.body))
print("  styles available:", len([s for s in d.styles]))
s = d.sections[0]
print(f"  page {s.page_width.inches:.1f}x{s.page_height.inches:.1f}in  margins {s.left_margin.inches:.1f}in")
print("  different first page:", s.different_first_page_header_footer)
