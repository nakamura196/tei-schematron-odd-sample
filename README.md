# Schematron in ODD — a working sample

A minimal, self-contained setup for embedding Schematron rules in a TEI ODD,
generating both RELAX NG and Schematron from it, and validating TEI documents
against both — entirely from the command line and VS Code, without oXygen.

Built while preparing for the TEI 2026 workshop *Schematron in ODD* (Syd Bauman).

[日本語版 README](README.ja.md)

## Why

RELAX NG is more capable than it is often given credit for: it handles
co-occurrence constraints, and the DTD Compatibility ID/IDREF datatypes give you
basic referential checking (jing enforces these by default). What it cannot do is
compare two values, verify that a pointer resolves to an element *of a particular
kind*, or vary a rule by ancestor context. Those are Schematron's job.

TEI lets you keep both in one place: write the Schematron inside the ODD, then
generate the RELAX NG schema and the Schematron schema from that single source.

## Quick start

```zsh
brew install openjdk saxon jing-trang   # once
./scripts/setup-tools.zsh               # once (16 MB download, ~158 MB unpacked)
./scripts/build-schema.zsh              # ODD → RNG + SCH + SCH.XSL
./scripts/validate.zsh                  # validate data/*.xml against both
```

`validate.zsh` exits 1 if anything fails, so it drops straight into CI.

Expected output:

```text
── data/invalid.xml ──
  ✅ RELAX NG: 構造は妥当
  data/invalid.xml:23:11: error: ISBN の書式が不正です: 「4-12-345678-X」 …
  data/invalid.xml:30:9:  error: 日付の前後が逆です: @from=1911-12-31 / @to=1911-01-01
  data/invalid.xml:45:9:  error: <pb> が <div> の先頭にあります …
  data/invalid.xml:50:15: error: 本文中の <persName> には @ref … 対象:「正岡子規」
  data/invalid.xml:53:12: error: @ref の参照先が見つかりません: #soseki
  ❌ Schematron 違反（上記）

── data/valid.xml ──
  ✅ RELAX NG: 構造は妥当
  ✅ Schematron: 制約もすべて満たしている
```

`data/invalid.xml` is **valid RELAX NG** and violates five Schematron rules. That
gap is the whole point of the sample. (Messages are in Japanese because the ODD
is; the rules themselves are language-neutral.)

## The pipeline

```
letters.odd ──odd2odd.xsl──▶ compiled.odd ──odd2relax.xsl─────▶ letters.rng ──jing──▶ structure
                                  │
                                  └────────extract-isosch.xsl─▶ letters.sch
                                                                    │
                                                    SchXslt2 transpile.xsl
                                                                    │
                                                                    ▼
                                                             letters.sch.xsl ──Saxon──▶ SVRL
```

The customization ODD only says "use the `core` module", so it must first be
merged with the full TEI P5 source (`p5subset.xml`) to produce an expanded ODD.
Everything else derives from that.

## Layout

```
odd/letters.odd            the single source of truth (5 Schematron constraints)
data/valid.xml             satisfies every rule
data/invalid.xml           RELAX NG valid, 5 Schematron violations
probe/broken-structure.xml structurally broken (for checking editor diagnostics)
scripts/setup-tools.zsh    fetch TEI Stylesheets / SchXslt2 / p5subset.xml
scripts/build-schema.zsh   odd2odd → odd2relax / extract-isosch → SchXslt2
scripts/validate.zsh       jing (RELAX NG) + Saxon (Schematron)
scripts/svrl-report.py     SVRL → file:line:col (same shape as jing's output)
scripts/lsp-probe.py       speak LSP to LemMinX directly to see what it validates
build/                     generated (gitignored)
tools/                     downloaded (gitignored)
```

`probe/` is outside `validate.zsh`'s scope, which only looks at `data/*.xml`.

## The constraints in the sample

| ident | kind | rule |
|---|---|---|
| `persName-needs-ref` | assert | `<persName>` in the body must carry `@ref` |
| `persName-ref-resolves` | assert + let | `@ref="#foo"` must resolve to a `<person>` in the same document |
| `pb-not-first-in-div` | report | `<pb>` must not be the first child of a `<div>` |
| `isbn-format` | assert + regex | `<idno type="ISBN">` must match a 13-digit ISBN |
| `date-range-order` | assert | `@from` must not be later than `@to` |

The generated `letters.sch` contains **36 patterns**. Only 5 are the ones above —
the other 31 come from TEI P5 itself (`@when` cannot combine with other
`att.datable.w3c` attributes, `@spanTo` must point forward, and so on). If you
validate with RELAX NG alone, none of those are ever checked.

## VS Code

`redhat.vscode-xml` (LemMinX) validates RELAX NG and resolves `<?xml-model?>`,
including relative hrefs — so structural errors show up as squiggles with no
extra configuration. RELAX NG support is officially marked experimental, but it
worked without trouble on the TEI schema.

It does **not** do Schematron ([issue #451][451], open since 2021). Schematron
therefore runs as a VS Code task, with a `problemMatcher` that feeds results into
the Problems panel. Both jing and `svrl-report.py` emit
`/abs/path:line:col: severity: message`, so one regexp catches both.

You can confirm what the extension actually validates without opening the editor:

```zsh
./scripts/lsp-probe.py probe/broken-structure.xml   # → 1 RELAX NG diagnostic
./scripts/lsp-probe.py data/invalid.xml             # → 0 (Schematron is not run)
```

[451]: https://github.com/redhat-developer/vscode-xml/issues/451

## Gotchas found while building this

**A bare `<sch:assert>` inside `<constraint>` is silently dropped.** You must wrap
it in `<sch:rule context="…">` and supply the `@context` yourself; `<sch:pattern>`
is optional and gets generated for you. The transform prints a warning to stderr
and still exits 0, so it is easy to miss:

```text
WARNING: Ignoring invalid sch:assert found directly within &lt;constraint&gt;.
```

This is TEI's rule, not a Stylesheets quirk: P5's own `<constraintSpec>` carries a
`context-required` Schematron constraint saying that `<sch:assert>`/`<sch:report>`
must descend from an `<sch:rule>` with a `@context`. Because `<constraint>` has a
content model of `(text | anyElement)*`, RELAX NG validation of the ODD says
nothing — and LemMinX does not run the Schematron embedded in `tei_odds.rng`.

**jing's built-in Schematron support does not work.** It bundles an ISO Schematron
reader (`ISOSchemaReaderImpl` shows up in the stack trace), but passing a `.sch`
throws `IllegalArgumentException: Unknown XPath version 0`. This is not about
`queryBinding` — a minimal schema with no `queryBinding` fails identically. The
bundled Saxon is 9.3.0.4. Use jing for RELAX NG only.

**Saxon-HE has no extension functions.** `saxon:line-number()` requires Saxon-PE or
higher, so mapping SVRL locations to line numbers is done in Python (expat) rather
than XSLT.

**`<particDesc>` lives in the `corpus` module**, while `<listPerson>` and `<person>`
are in `namesdates`. Pulling in `namesdates` alone leaves the person list with
nowhere to go.

**`queryBinding` defaults differ.** TEI Stylesheets substitutes `xslt2` when
`<constraintDecl>` does not specify one, but ISO Schematron's own default is
`xslt` (XPath 1.0). Declare it explicitly if the `.sch` may be consumed elsewhere.

## Verified with

| | |
|---|---|
| macOS | Darwin 25.5.0 (Apple Silicon) |
| OpenJDK | 25.0.2 (Homebrew) |
| Saxon-HE | 12.9 (Homebrew `saxon`) |
| jing | 20241231 (Homebrew `jing-trang`) |
| TEI Stylesheets | 7.61.0 |
| SchXslt2 | 1.11.2 |
| VS Code | 1.129.1 |
| redhat.vscode-xml | 0.29.3 (LemMinX 0.31.2) |

## License

CC0 1.0 Universal. The sample TEI documents are synthetic.
