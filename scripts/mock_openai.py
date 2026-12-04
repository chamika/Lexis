#!/usr/bin/env python3
"""Tiny OpenAI- and Anthropic-compatible server for testing Lexis without a real API key.

Serves both /v1/chat/completions (OpenAI shape) and /v1/messages (Anthropic Messages shape).

Proofread requests get deterministic fixes (teh->the, has->have, ...). Rewrite requests return a
tagged string so the two passes are visible. Every request is logged as one JSON line to stdout.
Usage: python3 scripts/mock_openai.py [port]   (default 8765)
"""
import json, re, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

FIXES = {"teh": "the", "has": "have", "speling": "spelling", "eror": "error", "recieve": "receive"}

def text_of(user: str) -> str:
    m = re.search(r"<text>\n(.*)\n</text>", user, re.S)
    return m.group(1) if m else user

class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))))
        anthropic = self.path.rstrip("/").endswith("/messages")
        system = body.get("system", "") if anthropic else body["messages"][0]["content"]
        user = body["messages"][-1]["content"]
        text = text_of(user)
        if "proofreader" in system:
            kind = "proofread"
            out = re.sub(r"\b(\w+)\b", lambda m: FIXES.get(m.group(1), m.group(1)), text)
        elif "Humanizer" in system:
            kind = "humanize"
            out = "Humanized: " + text
        else:
            kind = "rewrite"
            extra = re.search(r"follow these\):\n(.*)$", system, re.S)
            out = f"Rewritten ({extra.group(1).strip() if extra else 'no instructions'}): " + text
        print(json.dumps({"api": "anthropic" if anthropic else "openai", "kind": kind, "model": body.get("model"),
                          "system_chars": len(system),
                          "has_humanizer": "Humanizer: remove AI writing patterns" in system,
                          "auth": self.headers.get("x-api-key" if anthropic else "Authorization"),
                          "input": text, "output": out}), flush=True)
        if anthropic:
            resp = json.dumps({"id": "msg_mock", "type": "message", "role": "assistant", "model": body.get("model"),
                               "content": [{"type": "text", "text": out}], "stop_reason": "end_turn"})
        else:
            resp = json.dumps({"id": "mock", "object": "chat.completion",
                               "choices": [{"index": 0, "message": {"role": "assistant", "content": out}, "finish_reason": "stop"}]})
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(resp.encode())

    def log_message(self, *args):
        pass

if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8765
    print(f"mock API on http://127.0.0.1:{port}/v1 (chat/completions and messages)", flush=True)
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()
