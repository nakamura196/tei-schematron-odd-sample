#!/usr/bin/env zsh
# ---------------------------------------------------------------------------
# TEI 文書を RELAX NG と Schematron の両方で検証する。
#
#   使い方: ./scripts/validate.zsh [ファイル ...]
#           引数省略時は data/*.xml をすべて検証
#
#   RELAX NG は jing、Schematron は SchXslt2 が生成した XSLT を Saxon で実行する。
#   どちらも「絶対パス:行:桁: severity: メッセージ」形式で出力するので、
#   VS Code の problemMatcher ひとつで両方拾える。
#   1 件でも違反があれば終了コード 1（CI にそのまま載せられる）。
# ---------------------------------------------------------------------------
set -euo pipefail

ROOT=${0:A:h:h}
cd "$ROOT"

export PATH="/opt/homebrew/opt/openjdk/bin:$PATH"

SCHEMA=${SCHEMA:-letters}
RNG="$ROOT/build/$SCHEMA.rng"
SCHXSL="$ROOT/build/$SCHEMA.sch.xsl"

if [[ ! -f $RNG || ! -f $SCHXSL ]]; then
  print -u2 "スキーマが未生成です。先に ./scripts/build-schema.zsh を実行してください。"
  exit 2
fi

typeset -a FILES
FILES=( ${@:-data/*.xml(N)} )
(( ${#FILES} )) || { print -u2 "検証対象がありません。"; exit 2 }

FAILED=0
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

for f in $FILES; do
  print "── $f ──────────────────────────────────────"

  # RELAX NG: 構造（どの要素がどこに何回出てよいか）
  if jing "$RNG" "$f"; then
    print "  ✅ RELAX NG: 構造は妥当"
  else
    print "  ❌ RELAX NG 違反（上記）"
    FAILED=1
  fi

  # Schematron: 構造では表現できない規則
  SVRL="$TMP/${f:t:r}.svrl"
  saxon -s:"$f" -xsl:"$SCHXSL" -o:"$SVRL" >/dev/null
  if python3 "$ROOT/scripts/svrl-report.py" "$SVRL" "$f"; then
    print "  ✅ Schematron: 制約もすべて満たしている"
  else
    print "  ❌ Schematron 違反（上記）"
    FAILED=1
  fi
  print
done

exit $FAILED
