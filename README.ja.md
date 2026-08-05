# Schematron in ODD — 動作サンプル

[English README](README.md)


TEI の ODD に Schematron を埋め込み、RELAX NG と Schematron の両方を生成して検証する
最小構成。oXygen を使わず macOS + VS Code + コマンドラインだけで完結する。

TEI 2026 ワークショップ "Schematron in ODD"（Syd Bauman）の予習用。

## 使い方

```zsh
brew install openjdk saxon jing-trang   # 初回のみ
./scripts/setup-tools.zsh               # 初回のみ（DL 16MB、展開後 tools/ は約 158MB）
./scripts/build-schema.zsh              # ODD → RNG + SCH + SCH.XSL
./scripts/validate.zsh                  # data/*.xml を検証
```

`validate.zsh` は違反があれば終了コード 1 を返す。

VS Code では `Cmd+Shift+B` でスキーマ生成、`Terminal > Run Task` から検証タスクを実行できる。
検証結果は Problems パネルに出る（`.vscode/tasks.json` の problemMatcher）。

## 構成

```
odd/letters.odd            スキーマの正本。Schematron 制約 5 件を含む
data/valid.xml             すべての規則を満たす
data/invalid.xml           RELAX NG は通るが Schematron で 5 か所違反する
probe/broken-structure.xml 構造を壊したファイル（LSP 診断の確認用）
scripts/setup-tools.zsh    TEI Stylesheets / SchXslt2 / p5subset.xml を取得
scripts/build-schema.zsh   odd2odd → odd2relax / extract-isosch → SchXslt2
scripts/validate.zsh       jing (RELAX NG) + Saxon (Schematron)
scripts/svrl-report.py     SVRL → ファイル:行:桁 形式（jing と同じ形）
scripts/lsp-probe.py       LemMinX に直接 LSP を喋って診断を確認
build/                     生成物（.gitignore）
tools/                     ダウンロードしたツール（.gitignore）
```

`probe/` は `validate.zsh` の対象外（`data/*.xml` のみ検証する）。

## VS Code 拡張が何を検証しているかの確認

```zsh
./scripts/lsp-probe.py probe/broken-structure.xml   # → RELAX NG 違反 1 件
./scripts/lsp-probe.py data/invalid.xml             # → 0 件（Schematron は見ていない）
```

## サンプルに入れてある制約

| ident | 種類 | 内容 |
|---|---|---|
| `persName-needs-ref` | assert | 本文中の `<persName>` には `@ref` が必要 |
| `persName-ref-resolves` | assert + let | `@ref="#foo"` の参照先が同一文書内に存在すること |
| `pb-not-first-in-div` | report | `<pb>` を `<div>` の先頭に置かない |
| `isbn-format` | assert + 正規表現 | `<idno type="ISBN">` は 13 桁 ISBN の書式 |
| `date-range-order` | assert | `@from` は `@to` より後でないこと |

生成される `letters.sch` には全部で 36 パターンが入る。上記 5 件以外の 31 件は
TEI P5 自身が Guidelines 内に持っている制約。

## 注意点

- `<constraint>` の直下に `<sch:assert>` を書くと**黙って捨てられる**。
  必ず `<sch:rule context="...">` で囲む（警告は stderr に出るだけで終了コードは 0）。
  これは TEI の仕様。P5 の `<constraintSpec>` 自身が `context-required` という Schematron
  制約を持ち、「assert/report は @context を持つ rule の子孫であること」と定めている。
  ただし `<constraint>` の内容モデルは `(text | anyElement)*` なので RELAX NG では弾かれない。
- jing 内蔵の Schematron サポートは使えない。同梱の Saxon 9.3.0.4 と
  `ISOSchemaReaderImpl` の組み合わせが壊れており、`queryBinding` を書かない
  最小の Schematron でも `Unknown XPath version 0` で落ちる。
  jing は RELAX NG 専用と割り切る。
- Saxon-HE には `saxon:line-number()` などの拡張関数がないため、
  SVRL から行番号を出す処理は Python（expat）で行っている。
- `<particDesc>` は corpus モジュール。`namesdates` だけでは `<listPerson>` の置き場所がない。
