# Markdown the converter understands

`md_to_chococrm_docx.py` reads a specific Markdown shape. Write to this and the DOCX comes
out right; deviate and content is silently dropped or mis-styled.

## Required file shape

```markdown
---
title: "Data Classification and Handling Standard"
doc_id: CHC-SEC-STD-01
version: "1.0"
status: draft-for-approval
tags: [policy, data-classification]
---

# Data Classification and Handling Standard
# มาตรฐานการจัดชั้นความลับและการจัดการข้อมูล

**Choco Card Enterprise Co., Ltd. ("ChocoCRM")**
บริษัท ช็อคโก้ คาร์ด เอ็นเตอร์ไพรส์ จำกัด

| Document control | รายละเอียดเอกสาร |
|---|---|
| Document ID | CHC-SEC-STD-01 |
| Version | 1.0 |
| Effective date | 31 August 2026 |
| Review cycle | Annual (ทบทวนประจำปี) |
| Owner | Information Security Officer |
| Approved by | _______________________ |
| Classification | Confidential — released under NDA |

---

## 1. Purpose and scope (วัตถุประสงค์และขอบเขต)

**EN.** ...

**TH.** ...
```

**How it is parsed**

| Input | Becomes |
|---|---|
| YAML frontmatter | Fallback metadata — `doc_id`, `version`, `title` |
| First `# ` line | Cover title (EN) |
| Second `# ` line | Cover title (TH) |
| First pipe table | Document-control values for the cover |
| First `---` after that table | Start of body — everything above is cover material |

The rows the cover reads by name: `Document ID`, `Version`, `Effective date`,
`Review cycle`, `Owner`, `Classification`, `Released to`. Others are ignored on the cover
but stay available for the body.

## Body elements

| Markdown | DOCX |
|---|---|
| `## 1. Heading` | Heading 1 |
| `### 1.1 Heading` | Heading 2 |
| `#### Heading` | Heading 3 |
| `\| a \| b \|` + `\|---\|` | Table Grid, shaded repeating header row |
| `- item` | List Bullet |
| `1. item` | List Number |
| `> text` | Quote style |
| `**bold**` `*italic*` `` `code` `` | Inline bold / italic / Consolas |
| `*trailing italic line*` | 9 pt grey italic note |
| `---` | Ignored |
| `<br>` inside a table cell | Line break within the cell |

## Gotchas

- **Wrapped paragraphs are joined.** A paragraph split across source lines becomes one
  paragraph. Leave a blank line between real paragraphs.
- **Continuation lines in lists must be indented two spaces**, or they start a new paragraph.
- **The TOC ships unbuilt** — it is a Word field. Open in Word and press Ctrl+A then F9.
- **Nested lists are flattened** to a single level. Use a table for anything hierarchical.
- **Tables wider than about seven columns** overflow the portrait page. Put them in a
  landscape section, or split them.
- The converter never invents content. If a value is missing from the control table, the
  cover cell is empty — which is the correct behaviour, not a bug to work around.
