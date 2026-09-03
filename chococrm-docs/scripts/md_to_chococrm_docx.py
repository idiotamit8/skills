#!/usr/bin/env python3
"""Convert a ChocoCRM Markdown policy/procedure document into the house
official-document DOCX format.

House structure (from the reference document):
  cover page  ->  control table  ->  review & approval  ->  distribution list
  page break  ->  document change record
  page break  ->  table of contents (field, refreshed on open in Word)
  page break  ->  numbered body

Usage:  md_to_chococrm_docx.py <input.md> [<input.md> ...] --out <dir>
"""
import argparse, copy, os, re, sys
from docx import Document
from docx.shared import Pt, Inches, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_BREAK
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.oxml.ns import qn
from docx.oxml import OxmlElement

# Assets ship with the skill, so the converter works from any project. A project that
# keeps its own copies can override with the CHOCOCRM_DOCX_BASE / CHOCOCRM_DOCX_LOGO
# environment variables, or by dropping them in _templates/chococrm-docx/.
_HERE = os.path.dirname(os.path.abspath(__file__))
_SKILL_ASSETS = os.path.join(os.path.dirname(_HERE), "assets")
_LOCAL = "_templates/chococrm-docx"

def _pick(env, filename):
    for cand in (os.environ.get(env), os.path.join(_LOCAL, filename),
                 os.path.join(_SKILL_ASSETS, filename)):
        if cand and os.path.exists(cand):
            return cand
    return os.path.join(_SKILL_ASSETS, filename)

BASE = _pick("CHOCOCRM_DOCX_BASE", "ChocoCRM-Official-Base.docx")
LOGO = _pick("CHOCOCRM_DOCX_LOGO", "cover-logo.png")

COMPANY   = "Choco Card Enterprise Co., Ltd."
ADDRESS   = ["2150/4 Sukhumvit Road, Bangchak, Phra Khanong,", "Bangkok 10110, Thailand",
             "Tel: 02-741-4597"]
ACCENT    = RGBColor(0x2E, 0x74, 0xB5)
DEEP      = RGBColor(0x17, 0x36, 0x5D)
GREY      = RGBColor(0x59, 0x59, 0x59)
HDR_SHADE = "1F3864"
ALT_SHADE = "EEF3F8"


# ─────────────────────────────── low-level helpers ───────────────────────────
def shade(cell, hexcolor):
    el = OxmlElement("w:shd")
    el.set(qn("w:val"), "clear"); el.set(qn("w:fill"), hexcolor)
    cell._tc.get_or_add_tcPr().append(el)


def set_repeat_header(row):
    trPr = row._tr.get_or_add_trPr()
    el = OxmlElement("w:tblHeader"); el.set(qn("w:val"), "true")
    trPr.append(el)


def field(paragraph, instr):
    """Insert a Word field code (TOC, PAGE, ...) that Word evaluates on open."""
    r = paragraph.add_run()
    fc = OxmlElement("w:fldChar"); fc.set(qn("w:fldCharType"), "begin")
    it = OxmlElement("w:instrText"); it.set(qn("xml:space"), "preserve"); it.text = instr
    sp = OxmlElement("w:fldChar"); sp.set(qn("w:fldCharType"), "separate")
    tx = OxmlElement("w:t"); tx.text = "Right-click and select Update Field to build."
    ed = OxmlElement("w:fldChar"); ed.set(qn("w:fldCharType"), "end")
    for e in (fc, it, sp, tx, ed):
        r._r.append(e)


def page_break(doc):
    doc.add_paragraph().add_run().add_break(WD_BREAK.PAGE)


INLINE = re.compile(r"(\*\*.+?\*\*|`[^`]+`|\*[^*\n]+\*)")

def rich(paragraph, text, base_bold=False, size=None, color=None):
    """Render **bold**, *italic* and `code` inside a paragraph."""
    text = text.replace(" ", " ")
    for part in INLINE.split(text):
        if not part:
            continue
        run = paragraph.add_run()
        if part.startswith("**") and part.endswith("**") and len(part) > 4:
            run.text = part[2:-2]; run.bold = True
        elif part.startswith("`") and part.endswith("`") and len(part) > 2:
            run.text = part[1:-1]; run.font.name = "Consolas"
            run.font.size = Pt(9.5) if size is None else size
        elif part.startswith("*") and part.endswith("*") and len(part) > 2:
            run.text = part[1:-1]; run.italic = True
        else:
            run.text = part
        if base_bold:
            run.bold = True
        if size is not None and run.font.size is None:
            run.font.size = size
        if color is not None:
            run.font.color.rgb = color
    return paragraph


# ─────────────────────────────── markdown parsing ────────────────────────────
def parse(md_path):
    raw = open(md_path, encoding="utf-8").read()
    meta = {}
    if raw.startswith("---"):
        end = raw.index("\n---", 3)
        for line in raw[3:end].splitlines():
            if ":" in line:
                k, v = line.split(":", 1)
                meta[k.strip()] = v.strip().strip('"')
        raw = raw[end + 4:]

    lines = raw.splitlines()
    titles = [l[2:].strip() for l in lines if l.startswith("# ")]
    title_en = titles[0] if titles else meta.get("title", os.path.basename(md_path))
    title_th = titles[1] if len(titles) > 1 else ""

    # document-control table at the head of the file
    ctrl, i = {}, 0
    for i, l in enumerate(lines):
        if l.startswith("|") and "---" in l:
            j = i + 1
            while j < len(lines) and lines[j].startswith("|"):
                cells = [c.strip() for c in lines[j].strip("|").split("|")]
                if len(cells) >= 2 and cells[0]:
                    ctrl[re.sub(r"\*", "", cells[0])] = re.sub(r"\*", "", cells[1])
                j += 1
            break

    # body starts after the first standalone horizontal rule following the table
    body_start = 0
    for k, l in enumerate(lines):
        if l.strip() == "---" and k > i:
            body_start = k + 1
            break
    return meta, title_en, title_th, ctrl, lines[body_start:]


def split_row(line):
    return [c.strip() for c in line.strip().strip("|").split("|")]


# ─────────────────────────────── document building ───────────────────────────
def label(doc, text, size=8.5):
    p = doc.add_paragraph()
    p.paragraph_format.space_before = Pt(10)
    p.paragraph_format.space_after = Pt(2)
    r = p.add_run(text.upper())
    r.bold = True; r.font.size = Pt(size); r.font.color.rgb = ACCENT
    return p


def kv_table(doc, rows, widths=(2.2, 4.3)):
    t = doc.add_table(rows=0, cols=2)
    t.style = "Table Grid"; t.alignment = WD_TABLE_ALIGNMENT.CENTER
    for k, v in rows:
        cells = t.add_row().cells
        cells[0].width = Inches(widths[0]); cells[1].width = Inches(widths[1])
        shade(cells[0], ALT_SHADE)
        p = cells[0].paragraphs[0]; r = p.add_run(k); r.bold = True; r.font.size = Pt(9.5)
        rich(cells[1].paragraphs[0], v, size=Pt(9.5))
    return t


def grid_table(doc, header, rows, widths=None):
    t = doc.add_table(rows=1, cols=len(header))
    t.style = "Table Grid"; t.alignment = WD_TABLE_ALIGNMENT.CENTER
    hdr = t.rows[0]
    set_repeat_header(hdr)
    for i, h in enumerate(header):
        shade(hdr.cells[i], HDR_SHADE)
        p = hdr.cells[i].paragraphs[0]
        r = p.add_run(re.sub(r"\*", "", h)); r.bold = True
        r.font.size = Pt(9); r.font.color.rgb = RGBColor(0xFF, 0xFF, 0xFF)
    for row in rows:
        cells = t.add_row().cells
        for i, val in enumerate(row[:len(header)]):
            rich(cells[i].paragraphs[0], val.replace("<br>", "\n"), size=Pt(9))
    if widths:
        for i, w in enumerate(widths):
            for row in t.rows:
                row.cells[i].width = Inches(w)
    return t


def build_cover(doc, title_en, title_th, ctrl, meta):
    if os.path.exists(LOGO):
        p = doc.add_paragraph(); p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_before = Pt(36)
        p.add_run().add_picture(LOGO, width=Inches(1.9))

    p = doc.add_paragraph(); p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_before = Pt(24); p.paragraph_format.space_after = Pt(4)
    r = p.add_run(title_en); r.bold = True; r.font.size = Pt(24); r.font.color.rgb = DEEP

    if title_th:
        p = doc.add_paragraph(); p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_after = Pt(16)
        r = p.add_run(title_th); r.font.size = Pt(14); r.font.color.rgb = ACCENT

    ref = f"{ctrl.get('Document ID', meta.get('doc_id',''))}   ·   Version {ctrl.get('Version', meta.get('version','1.0'))}"
    p = doc.add_paragraph(); p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_after = Pt(20)
    r = p.add_run(ref); r.font.size = Pt(11); r.font.color.rgb = GREY

    for line in [COMPANY] + ADDRESS:
        p = doc.add_paragraph(); p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_after = Pt(0)
        r = p.add_run(line); r.font.size = Pt(9.5); r.font.color.rgb = GREY

    label(doc, "Document control")
    rows = [
        ("TITLE OF DOCUMENT", title_en),
        ("DOCUMENT ID",       ctrl.get("Document ID", meta.get("doc_id", ""))),
        ("VERSION",           ctrl.get("Version", meta.get("version", "1.0"))),
        ("EFFECTIVE DATE",    ctrl.get("Effective date", "")),
        ("REVIEW CYCLE",      ctrl.get("Review cycle", "Annual")),
        ("DOCUMENT OWNER",    ctrl.get("Owner", "")),
        ("CLASSIFICATION",    ctrl.get("Classification", "Confidential")),
    ]
    # Governance rows only appear when the source document declares them, but when it
    # does they belong on the cover — they say which document prevails on a conflict.
    for key, heading in (("Governing document", "GOVERNING DOCUMENT"),
                         ("Portfolio", "PORTFOLIO POSITION"),
                         ("Supersedes", "SUPERSEDES")):
        if ctrl.get(key):
            rows.append((heading, ctrl[key]))
    kv_table(doc, rows)

    label(doc, "Review and approval")
    t = doc.add_table(rows=1, cols=4); t.style = "Table Grid"
    for i, h in enumerate(["", "Name", "Signature", "Date"]):
        shade(t.rows[0].cells[i], HDR_SHADE)
        r = t.rows[0].cells[i].paragraphs[0].add_run(h)
        r.bold = True; r.font.size = Pt(9); r.font.color.rgb = RGBColor(0xFF, 0xFF, 0xFF)
    for role in ["Prepared by", "Reviewed by", "Approved by"]:
        cells = t.add_row().cells
        shade(cells[0], ALT_SHADE)
        r = cells[0].paragraphs[0].add_run(role); r.bold = True; r.font.size = Pt(9)
        for c in cells[1:]:
            c.paragraphs[0].add_run(" ").font.size = Pt(9)
        cells[0].width = Inches(1.3)
    for row in t.rows:
        row.cells[1].width = Inches(2.0); row.cells[2].width = Inches(1.9); row.cells[3].width = Inches(1.3)

    label(doc, "Distribution list")
    kv_table(doc, [("Original", COMPANY),
                   ("Copy", ctrl.get("Released to", "Recipient named at release"))],
             widths=(1.6, 4.9))


def build_change_record(doc, ctrl, meta):
    label(doc, "Document change record", size=9.5)
    grid_table(doc,
        ["Rev No.", "Date of change", "Change type", "Description of change", "Person responsible"],
        [[ctrl.get("Version", meta.get("version", "1.0")),
          ctrl.get("Effective date", ""),
          "Create",
          "Initial creation.",
          ""]],
        widths=(0.75, 1.15, 1.0, 2.75, 1.35))


def build_toc(doc):
    p = doc.add_paragraph()
    r = p.add_run("Table of Contents"); r.bold = True
    r.font.size = Pt(16); r.font.color.rgb = DEEP
    p.paragraph_format.space_after = Pt(10)
    field(doc.add_paragraph(), r' TOC \o "1-3" \h \z \u ')


def build_body(doc, lines):
    i, n = 0, len(lines)
    while i < n:
        line = lines[i].rstrip()
        s = line.strip()

        if not s or s == "---":
            i += 1; continue

        # tables
        if s.startswith("|") and i + 1 < n and set(lines[i+1].strip()) <= set("|-: "):
            header = split_row(lines[i]); i += 2
            rows = []
            while i < n and lines[i].strip().startswith("|"):
                rows.append(split_row(lines[i])); i += 1
            ncol = len(header)
            avail = 6.5
            widths = [avail / ncol] * ncol
            if ncol >= 4:
                widths = [avail * 0.14] + [avail * (0.86 / (ncol - 1))] * (ncol - 1)
            grid_table(doc, header, rows, widths)
            doc.add_paragraph().paragraph_format.space_after = Pt(4)
            continue

        # headings
        if s.startswith("#### "):
            p = doc.add_paragraph(style="Heading 3"); rich(p, s[5:]); i += 1; continue
        if s.startswith("### "):
            p = doc.add_paragraph(style="Heading 2"); rich(p, s[4:]); i += 1; continue
        if s.startswith("## "):
            p = doc.add_paragraph(style="Heading 1"); rich(p, s[3:]); i += 1; continue
        if s.startswith("# "):
            i += 1; continue

        # block quote
        if s.startswith("> "):
            buf = []
            while i < n and lines[i].strip().startswith(">"):
                buf.append(lines[i].strip().lstrip(">").strip()); i += 1
            p = doc.add_paragraph(style="Quote")
            rich(p, " ".join(x for x in buf if x))
            continue

        # bullets / numbers
        m_ul = re.match(r"^[-*] +(.*)$", s)
        m_ol = re.match(r"^(\d+)\. +(.*)$", s)
        if m_ul or m_ol:
            style = "List Number" if m_ol else "List Bullet"
            while i < n:
                t = lines[i].strip()
                mu = re.match(r"^[-*] +(.*)$", t); mo = re.match(r"^(\d+)\. +(.*)$", t)
                if not (mu or mo):
                    break
                text = mo.group(2) if mo else mu.group(1)
                j = i + 1
                while j < n and lines[j].startswith("  ") and lines[j].strip() \
                        and not re.match(r"^[-*\d]", lines[j].strip()):
                    text += " " + lines[j].strip(); j += 1
                try:
                    p = doc.add_paragraph(style=style)
                except KeyError:
                    p = doc.add_paragraph()
                rich(p, text)
                i = j
            continue

        # ordinary paragraph — join wrapped lines
        buf = [s]; i += 1
        while i < n:
            t = lines[i].strip()
            if not t or t.startswith(("#", "|", ">", "-", "*")) or re.match(r"^\d+\. ", t) or t == "---":
                break
            buf.append(t); i += 1
        text = " ".join(buf)
        if text.startswith("*") and text.endswith("*") and "**" not in text:
            p = doc.add_paragraph(); r = p.add_run(text.strip("*"))
            r.italic = True; r.font.size = Pt(9); r.font.color.rgb = GREY
        else:
            rich(doc.add_paragraph(), text)


def convert(md_path, out_dir):
    meta, title_en, title_th, ctrl, body = parse(md_path)
    doc = Document(BASE)
    doc.sections[0].different_first_page_header_footer = True

    build_cover(doc, title_en, title_th, ctrl, meta)
    page_break(doc)
    build_change_record(doc, ctrl, meta)
    page_break(doc)
    build_toc(doc)
    page_break(doc)
    build_body(doc, body)

    name = os.path.splitext(os.path.basename(md_path))[0] + ".docx"
    out = os.path.join(out_dir, name)
    os.makedirs(out_dir, exist_ok=True)
    doc.save(out)
    return out


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("inputs", nargs="+")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    for f in a.inputs:
        try:
            print("  ok  ", convert(f, a.out))
        except Exception as e:
            print("  FAIL", f, "->", type(e).__name__, e)
