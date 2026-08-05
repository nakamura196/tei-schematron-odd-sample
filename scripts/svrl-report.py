#!/usr/bin/env python3
"""SVRL レポートを「ファイル:行:桁: メッセージ」形式に整形する。

Schematron の検証結果 (SVRL) は違反箇所を XPath で示すが、エディタが必要とするのは
行番号である。ここでは検証対象の XML を expat で舐めて「要素パス → 行/桁」の対応表を
作り、SVRL の @location と突き合わせる。

Saxon-HE には saxon:line-number() が無い（拡張関数は PE 以上）ため、
純 XSLT ではこの変換ができない。標準ライブラリだけで済ませられるので Python にした。

usage: svrl-report.py <report.svrl> <source.xml> [--verbose]
exit : 違反が 1 件以上あれば 1、無ければ 0
"""
import os
import re
import sys
import xml.parsers.expat
from xml.etree import ElementTree as ET

SVRL_NS = "http://purl.oclc.org/dsdl/svrl"
# SVRL の @location は EQName 形式: /Q{uri}local[n]/Q{uri}local[n]/...
STEP_RE = re.compile(r"/Q\{([^}]*)\}([^\[/]+)\[(\d+)\]")


def build_line_map(path):
    """要素パス (uri, local, index) のタプル列 → (行, 桁) の辞書を作る。"""
    line_map = {}
    stack = []          # 現在のパス
    counters = [{}]     # 階層ごとの「同名要素が何個目か」カウンタ

    def start(name, _attrs):
        uri, _, local = name.rpartition("|") if "|" in name else ("", "", name)
        counters[-1][(uri, local)] = counters[-1].get((uri, local), 0) + 1
        stack.append((uri, local, counters[-1][(uri, local)]))
        counters.append({})
        # expat の行/桁は 0 起点の桁 + 1 起点の行
        line_map[tuple(stack)] = (parser.CurrentLineNumber, parser.CurrentColumnNumber + 1)

    def end(_name):
        counters.pop()
        stack.pop()

    parser = xml.parsers.expat.ParserCreate(namespace_separator="|")
    parser.StartElementHandler = start
    parser.EndElementHandler = end
    with open(path, "rb") as fh:
        parser.ParseFile(fh)
    return line_map


def parse_location(location):
    """@location を (uri, local, index) のタプル列に変換する。"""
    # 属性を指すロケーション (.../@type) は要素までで打ち切る
    location = re.sub(r"/@.*$", "", location)
    return tuple(
        (uri, local, int(idx)) for uri, local, idx in STEP_RE.findall(location)
    )


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    verbose = "--verbose" in sys.argv
    if len(args) != 2:
        sys.exit(__doc__)
    svrl_path, src_path = args

    line_map = build_line_map(src_path)
    root = ET.parse(svrl_path).getroot()

    findings = []
    for el in root:
        tag = el.tag.replace(f"{{{SVRL_NS}}}", "")
        # failed-assert     … <assert> の test が false（あるべき形でない）
        # successful-report … <report> の test が true（あってはならない形）
        if tag not in ("failed-assert", "successful-report"):
            continue
        text_el = el.find(f"{{{SVRL_NS}}}text")
        message = " ".join((text_el.text or "").split()) if text_el is not None else ""
        line, col = line_map.get(parse_location(el.get("location", "")), (1, 1))
        # TEI P5 由来の制約には role="nonfatal" が付くものがある
        severity = "warning" if el.get("role") == "nonfatal" else "error"
        findings.append((line, col, severity, message, el.get("patternId", ""),
                         tag, el.get("test", "")))

    # jing の出力形式に合わせて絶対パスで出す（VS Code の problemMatcher で
    # RELAX NG と Schematron を同じパターンで拾えるようにするため）
    abs_src = os.path.abspath(src_path)
    for line, col, severity, message, pattern, tag, test in sorted(findings):
        print(f"{abs_src}:{line}:{col}: {severity}: {message} [{pattern}]")
        if verbose:
            kind = "assert" if tag == "failed-assert" else "report"
            print(f'    ({kind} test="{test}")')

    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
