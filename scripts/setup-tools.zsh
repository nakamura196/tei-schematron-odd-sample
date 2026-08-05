#!/usr/bin/env zsh
# ---------------------------------------------------------------------------
# 初回セットアップ。tools/ に必要なものを取ってくる。
#
#   前提: brew install openjdk saxon jing-trang
#
#   取得するもの (いずれも tools/ 以下、.gitignore 済み):
#     tei-xsl/      TEI Stylesheets — ODD を RELAX NG / Schematron に変換する XSLT
#     schxslt2/     SchXslt2 — Schematron を XSLT 3.0 に変換するトランスパイラ
#     p5subset.xml  TEI P5 の全仕様を 1 ファイルにまとめたもの（ODD の展開に必要）
# ---------------------------------------------------------------------------
set -euo pipefail

ROOT=${0:A:h:h}
cd "$ROOT"

TEI_XSL_VERSION=7.61.0
SCHXSLT_VERSION=1.11.2

mkdir -p tools
cd tools

print "▶ TEI Stylesheets $TEI_XSL_VERSION"
if [[ ! -d tei-xsl ]]; then
  curl -fsSL -o tei-xsl.zip \
    "https://github.com/TEIC/Stylesheets/releases/download/v${TEI_XSL_VERSION}/tei-xsl-${TEI_XSL_VERSION}.zip"
  unzip -q -o tei-xsl.zip -d tei-xsl
  rm tei-xsl.zip
fi

print "▶ SchXslt2 $SCHXSLT_VERSION"
if [[ ! -d schxslt2 ]]; then
  curl -fsSL -o schxslt2.zip \
    "https://codeberg.org/SchXslt/schxslt2/releases/download/v${SCHXSLT_VERSION}/schxslt2-${SCHXSLT_VERSION}.zip"
  unzip -q -o schxslt2.zip -d schxslt2
  rm schxslt2.zip
fi

print "▶ TEI P5 subset"
# ODD の展開には P5 の全仕様が要る。ネット越しに毎回取ると遅いのでローカルに置く。
[[ -f p5subset.xml ]] || curl -fsSL -o p5subset.xml \
  "https://www.tei-c.org/Vault/P5/current/xml/tei/odd/p5subset.xml"

print
print "✅ セットアップ完了。次は ./scripts/build-schema.zsh"
