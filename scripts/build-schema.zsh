#!/usr/bin/env zsh
# ---------------------------------------------------------------------------
# ODD から RELAX NG と Schematron を生成し、Schematron を実行可能な XSLT に
# トランスパイルする。
#
#   前提: brew install openjdk saxon jing-trang
#         tools/ 以下に tei-xsl / schxslt2 / p5subset.xml を展開済み
#         (初回は scripts/setup-tools.zsh を実行)
#
#   使い方: ./scripts/build-schema.zsh [ODDファイル]
#           省略時は odd/letters.odd
#
#   出力 (build/):
#     <name>.compiled.odd  ... P5 と合成した「展開済み ODD」
#     <name>.rng           ... RELAX NG スキーマ
#     <name>.sch           ... ISO Schematron スキーマ
#     <name>.sch.xsl       ... 上記を SchXslt2 で XSLT 化したもの
# ---------------------------------------------------------------------------
set -euo pipefail

ROOT=${0:A:h:h}
cd "$ROOT"

export PATH="/opt/homebrew/opt/openjdk/bin:$PATH"

ODD=${1:-odd/letters.odd}
NAME=${${ODD:t}:r}
XSL="$ROOT/tools/tei-xsl/xml/tei/stylesheet/odds"
P5="$ROOT/tools/p5subset.xml"
SCHXSLT="$ROOT/tools/schxslt2/schxslt2-1.11.2/transpile.xsl"
OUT="$ROOT/build"

mkdir -p "$OUT"

print "▶ 1/4 odd2odd    : $ODD → $OUT/$NAME.compiled.odd"
saxon -s:"$ODD" -xsl:"$XSL/odd2odd.xsl" -o:"$OUT/$NAME.compiled.odd" defaultSource="$P5"

print "▶ 2/4 odd2relax  : → $OUT/$NAME.rng"
saxon -s:"$OUT/$NAME.compiled.odd" -xsl:"$XSL/odd2relax.xsl" -o:"$OUT/$NAME.rng"

print "▶ 3/4 extract-isosch : → $OUT/$NAME.sch"
saxon -s:"$OUT/$NAME.compiled.odd" -xsl:"$XSL/extract-isosch.xsl" -o:"$OUT/$NAME.sch"

print "▶ 4/4 SchXslt2 transpile : → $OUT/$NAME.sch.xsl"
saxon -s:"$OUT/$NAME.sch" -xsl:"$SCHXSLT" -o:"$OUT/$NAME.sch.xsl"

print
print "✅ 生成完了:"
ls -lh "$OUT" | tail -n +2
