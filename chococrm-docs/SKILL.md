---
name: chococrm-docs
description: Produce official Choco Card Enterprise (ChocoCRM) documents — policies, standards, procedures, statements, test reports, evidence packs — in the company's house DOCX format with the correct cover page, control tables, change record, table of contents, headings, headers and footers. Use whenever writing or converting a ChocoCRM document that will leave the company (customer security assessments, vendor due diligence, audit evidence, signed policies), or when asked about ChocoCRM's document style, layout, template or numbering convention.
---

# ChocoCRM official documents

Choco Card Enterprise Co., Ltd. has one house document format. Anything that leaves the
company — or gets signed — uses it. This skill carries the template, the style rules and a
Markdown→DOCX converter that reproduces the format exactly.

## Quick start

Write the document as Markdown in the house structure (below), then convert:

```bash
python3 ~/.claude/skills/chococrm-docs/scripts/md_to_chococrm_docx.py <input.md> --out <output-dir>
```

The script needs `python-docx`. It reads the base template and logo from
`~/.claude/skills/chococrm-docs/assets/` — override with `BASE` and `LOGO` if a project keeps
its own copies.

## What the format is

Every official document has the same five parts, in this order:

| # | Part | Content |
|---|---|---|
| 1 | **Cover page** | ChocoCRM logo, title (EN), title (TH), `DOC-ID · Version N.N`, company name and Bangkok address |
| 2 | **Document control** | Title · Document ID · Version · Effective date · Review cycle · Owner · Classification |
| 3 | **Review and approval** | Prepared by / Reviewed by / Approved by — each with Name, Signature, Date. **Left blank for wet signature** |
| 4 | **Document change record** | Rev No. · Date of change · Change type · Description of change · Person responsible. Own page |
| 5 | **Table of contents** | Word TOC field, levels 1–3. Own page. Body follows after a page break |

Headers and footers come from the template and must not be rebuilt by hand:
the first page carries the company address block, later pages carry the ChocoCRM logo, and
every footer carries the classification marking and `Page | N`.

## Document ID convention

`CHC-<domain>-<type>-<nn>` — for example `CHC-SEC-STD-01`, `CHC-SEC-PRC-05`, `CHC-LEG-STM-01`.

| Segment | Values |
|---|---|
| Domain | `SEC` security · `LEG` legal · `ARCH` architecture · `DEV` development · `HR` people |
| Type | `POL` policy · `STD` standard · `PRC` procedure · `STM` statement · `REG` register · `PLN` plan · `DIAG` diagram |

Project deliverables use the project convention instead — `LMS-202605-PERF-100`, `SEC-03`, `ARCH-02`.

## Writing rules

- **Bilingual EN/TH.** Titles, and every section that states an obligation, appear in both.
  Mark them `**EN.**` / `**TH.**`. Tables carry a Thai column or Thai in the same cell.
- **Numbered sections** — `## 1. Purpose and scope (วัตถุประสงค์และขอบเขต)`, then `### 1.1`.
  Section 1 is always Purpose and scope; the last section is always Related documents.
- **State limits plainly.** Where a control is policy-enforced rather than technically enforced,
  say so in the document. Where a control is not yet in place, put it in a "known gaps and
  improvement plan" table with an owner and a target date rather than implying it exists.
  ChocoCRM documents go to assessors who compare them against other answers.
- **Client-neutral.** Never name another customer. Scan before release.
- **Approver notes** — anything the author could not verify goes in a blockquote beginning
  `> **Note for the approver`, so it is visibly unresolved and gets stripped before release.

Full detail: `reference/house-style.md`. Markdown patterns the converter understands:
`reference/markdown-contract.md`.

## Rebuilding the base template

If the house format changes, point the builder at the new reference document:

```bash
python3 ~/.claude/skills/chococrm-docs/scripts/make_chococrm_docx_template.py
```

It strips the reference document's body and keeps styles, theme, numbering, headers, footers
and page setup, so style fidelity is inherited rather than re-specified.

## Before releasing anything

1. Open in Word and **update the TOC field** (Ctrl+A, F9) — it ships unbuilt by design.
2. Fill the approval block, or confirm it is meant to go out unsigned.
3. Remove every `Note for the approver` blockquote.
4. Confirm the footer classification matches the document's own Classification row.
5. Scan for other customers' names.
