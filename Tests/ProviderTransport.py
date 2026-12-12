"""Exercise URLSession against a local fixture without any provider account."""
import json
import subprocess
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def respond(self, payload):
        data = json.dumps(payload).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        assert self.path.endswith("/models")
        self.respond({"data": [{"id": "fixture"}]})

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        assert "tools" not in body
        assert body["messages"][-1]["role"] == "user"
        if self.path.endswith("/messages"):
            assert self.headers["x-api-key"] == "fixture" and self.headers["anthropic-version"]
            assert body["messages"][-1]["content"][0]["source"]["data"] == "AQID"
            self.respond({"content": [{"type": "text", "text": "OK"}],
                          "usage": {"input_tokens": 13, "output_tokens": 7, "cost": 0.25}})
        else:
            if self.path.startswith("/openai/"):
                assert self.headers["api-key"] == "fixture"
            else:
                assert self.headers["Authorization"] == "Bearer fixture"
            if "deployments" in self.path:
                assert self.path == "/openai/deployments/fixture/chat/completions?api-version=2024-10-21"
                assert "model" not in body
            else:
                assert self.path.endswith("/chat/completions")
                assert body["messages"][-1]["content"][1]["image_url"]["url"].endswith(",AQID")
            self.respond({"choices": [{"message": {"content": "OK"}}],
                          "usage": {"prompt_tokens": 13, "completion_tokens": 7, "cost": 0.25}})


with HTTPServer(("127.0.0.1", 0), Handler) as server:
    threading.Thread(target=server.serve_forever, daemon=True).start()
    try:
        subprocess.run([".build/provider-transport", f"http://127.0.0.1:{server.server_port}"],
                       check=True, timeout=30)
    finally:
        server.shutdown()
