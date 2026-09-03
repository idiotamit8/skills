# ChocoCRM house document style — full specification

Derived from `[Choco-Internal] LMS_Performance_Test_Report_V1.0.docx`, the reference
document for the format.

## Page setup

| Property | Value |
|---|---|
| Page size | US Letter — 8.5 × 11 in (12240 × 15840 twips) |
| Margins | 1.0 in all sides |
| Header distance | 0.5 in · Footer distance 0.5 in |
| First page | Different first page header/footer enabled (`titlePg`) |
| Even/odd | Separate even-page header and footer defined |

## Typography

| Element | Font | Size | Colour |
|---|---|---|---|
| Theme major (headings) | Calibri | — | — |
| Theme minor (body) | Cambria | 11 pt | Automatic |
| Title | theme major | 26 pt | `#17365D` |
| Subtitle | theme major | 12 pt | `#4F81BD` |
| Heading 1 | theme major | 16 pt | `#000000` |
| Heading 2 | theme major | 13 pt | `#2E74B5` |
| Heading 3 | theme major | 12 pt | `#000000` |
| Heading 4 | theme major | — | `#4F81BD` |
| Caption | theme minor | 9 pt | `#4F81BD` |
| Table body (generated) | theme minor | 9–9.5 pt | Automatic |

Accent palette used by the generator:

| Token | Hex | Used for |
|---|---|---|
| Deep navy | `17365D` | Cover title |
| Accent blue | `2E74B5` | Cover Thai title, section labels, Heading 2 |
| Header shade | `1F3864` | Table header row fill (white bold text on it) |
| Alt shade | `EEF3F8` | Key column fill in two-column control tables |
| Grey | `595959` | Cover metadata, address block, italic notes |

## Headers and footers

- **First-page header** — company block in Thai:
  `CHOCO CARD ENTERPRISE CO., LTD. 2150/4 ถนนสุขุมวิท แขวงบางจาก เขตพระโขนง กรุงเทพฯ 10110
  โทร : 02-741-4597 แฟกซ์ : 02-741-4594`
- **Default and even header** — ChocoCRM logo image (`header-logo.jpeg`, wide format).
- **Footer** — document filename field, the classification marking, and `Page | N` via a
  `PAGE` field. The reference document is marked `RESTRICTED`; the base template in this skill
  is marked `CONFIDENTIAL`. Change it in `word/footer2.xml` and `word/footer3.xml` if a
  document needs a different marking, and keep it consistent with the Classification row.

## Company identity block

```
Choco Card Enterprise Co., Ltd.
2150/4 Sukhumvit Road, Bangchak, Phra Khanong,
Bangkok 10110, Thailand
Tel: 02-741-4597
```

Thai legal name: `บริษัท ช็อคโก้ คาร์ด เอ็นเตอร์ไพรส์ จำกัด`.
Trading name in documents: **ChocoCRM**. First mention is
`Choco Card Enterprise Co., Ltd. ("ChocoCRM")`.

## Cover-page sequence

1. Logo, centred, ~1.9 in wide
2. Title (EN) — 24 pt bold, deep navy, centred
3. Title (TH) — 14 pt accent blue, centred
4. `DOCUMENT-ID · Version N.N` — 11 pt grey, centred
5. Company name and address — 9.5 pt grey, centred
6. `DOCUMENT CONTROL` label, then the two-column control table
7. `REVIEW AND APPROVAL` label, then the four-column signature table
8. `DISTRIBUTION LIST` label, then Original / Copy

Section labels are 8.5 pt bold uppercase in accent blue, 10 pt space before, 2 pt after.

## Body conventions

- Sections numbered `1.`, `1.1`, `1.1.1` and titled bilingually:
  `## 3. Handling rules (กฎการจัดการข้อมูล)`
- Section 1 is always **Purpose and scope**; the final section is always
  **Related documents**. Policies and standards also carry an **Exceptions** section.
- Tables use the built-in `Table Grid` style, header row shaded `1F3864` with white bold
  text, and the header row repeats across pages.
- Long control tables use a narrow first column (≈14 % of width) for the ref or number.
- Figures carry a `Caption`-styled line beneath: `Figure N — description.`
- Wide content (architecture diagrams, wide matrices) goes in a **landscape section** rather
  than being shrunk to fit portrait.

## Register and inventory workbooks

Where the deliverable is a register rather than prose, ship an `.xlsx` with:

- a `00 Index` tab listing every other tab, its owner and its review cycle
- header row shaded `2F4858` with white bold 10 pt text, frozen at row 5
- title in `A1` (13 pt bold `#2F4858`), scope note in `A2` (9 pt italic amber `#8A5A00`)
- cells needing completion shaded `FFF3CD` and written as `«placeholder»`
