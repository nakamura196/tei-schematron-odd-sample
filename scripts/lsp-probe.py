#!/usr/bin/env python3
"""VS Code の XML 拡張が実際に何を検証しているかを、GUI なしで確かめる。

redhat.vscode-xml が同梱する言語サーバ (LemMinX) を直接起動し、
Language Server Protocol の textDocument/didOpen を送って診断を受け取る。

  ./scripts/lsp-probe.py probe/broken-structure.xml   → RELAX NG 違反が 1 件出る
  ./scripts/lsp-probe.py data/invalid.xml             → 0 件（Schematron は見ていない）

後者が 0 件であることが、「Schematron の <?xml-model?> は無視される」の根拠。
"""
import glob
import json
import os
import subprocess
import sys
import threading

SERVERS = glob.glob(os.path.expanduser(
    "~/.vscode/extensions/redhat.vscode-xml-*/server/lemminx-*"))
SERVERS = [s for s in SERVERS if not s.endswith(".sha256")]
if not SERVERS:
    sys.exit("LemMinX が見つかりません。code --install-extension redhat.vscode-xml")

DOC = os.path.abspath(sys.argv[1])
URI = "file://" + DOC

proc = subprocess.Popen([SERVERS[0]], stdin=subprocess.PIPE,
                        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)


def send(msg):
    body = json.dumps(msg).encode()
    proc.stdin.write(b"Content-Length: %d\r\n\r\n" % len(body) + body)
    proc.stdin.flush()


def reader():
    while True:
        line = proc.stdout.readline()
        if not line:
            return
        if line.startswith(b"Content-Length:"):
            n = int(line.split(b":")[1])
            proc.stdout.readline()  # ヘッダ終端の空行
            msg = json.loads(proc.stdout.read(n))
            if msg.get("method") != "textDocument/publishDiagnostics":
                continue
            p = msg["params"]
            if p["uri"] != URI:
                continue
            print(f"diagnostics: {len(p['diagnostics'])} 件")
            for d in p["diagnostics"]:
                r = d["range"]["start"]
                print(f"  L{r['line'] + 1}:{r['character'] + 1} "
                      f"[{d.get('source', '?')}/{d.get('code', '?')}] "
                      f"{d['message'][:110]}")
            proc.kill()
            return


threading.Thread(target=reader, daemon=True).start()

send({"jsonrpc": "2.0", "id": 1, "method": "initialize",
      "params": {"processId": None, "rootUri": None, "capabilities": {}}})
send({"jsonrpc": "2.0", "method": "initialized", "params": {}})
send({"jsonrpc": "2.0", "method": "textDocument/didOpen",
      "params": {"textDocument": {"uri": URI, "languageId": "xml", "version": 1,
                                  "text": open(DOC, encoding="utf-8").read()}}})
proc.wait(timeout=90)
