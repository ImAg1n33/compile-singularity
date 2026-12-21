#!/usr/bin/env python3
"""Minimal COOP/COEP HTTP server for local Godot 4.2 Web (SharedArrayBuffer) testing.

Usage:
    python tools/serve_web.py [--dir build/web] [--port 8060]
"""

from __future__ import annotations

import argparse
import functools
import http.server
import pathlib
import socketserver


class CoopCoepHandler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".js": "application/javascript",
        ".pck": "application/octet-stream",
    }

    def end_headers(self) -> None:
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


def main() -> None:
    repo_root = pathlib.Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description="Serve Godot Web export with COOP/COEP headers.")
    parser.add_argument("--dir", default=str(repo_root / "build" / "web"), help="Directory to serve.")
    parser.add_argument("--host", default="127.0.0.1", help="Bind host.")
    parser.add_argument("--port", type=int, default=8060, help="Bind port.")
    args = parser.parse_args()

    serve_dir = pathlib.Path(args.dir).resolve()
    handler = functools.partial(CoopCoepHandler, directory=str(serve_dir))
    socketserver.TCPServer.allow_reuse_address = True
    with socketserver.TCPServer((args.host, args.port), handler) as httpd:
        print(f"Serving {serve_dir} at http://{args.host}:{args.port}/index.html (COOP/COEP enabled)", flush=True)
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
