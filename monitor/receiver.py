import json
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class Receiver(BaseHTTPRequestHandler):
    def do_POST(self):
        try:
            size = int(self.headers["Content-Length"])
            if not 0 < size <= 100_000:
                raise ValueError("Invalid payload length")
            message = json.loads(self.rfile.read(size))
            for alert in message["alerts"]:
                stamp = datetime.now(timezone.utc).isoformat()
                print(stamp, alert["labels"]["alertname"], alert["status"], flush=True)
        except (ValueError, KeyError, TypeError):
            self.send_error(400)
            return
        self.send_response(200)
        self.end_headers()


ThreadingHTTPServer(("127.0.0.1", 19195), Receiver).serve_forever()
