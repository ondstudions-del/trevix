"""Prueba visual de TREVIX DRAGON en Chrome headless (swiftshader).
  python scripts/test_game.py salida_dir [dist_inicial] [nivel]
"""
import http.server
import os
import shutil
import socketserver
import sys
import tempfile
import threading
from functools import partial

from playwright.sync_api import sync_playwright

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
out = sys.argv[1]
dist0 = float(sys.argv[2]) if len(sys.argv) > 2 else 0
level = int(sys.argv[3]) if len(sys.argv) > 3 else 3
os.makedirs(out, exist_ok=True)

site = os.path.join(tempfile.gettempdir(), "pg_site")
shutil.rmtree(site, ignore_errors=True)
shutil.copytree(os.path.join(ROOT, "mobile", "assets", "pet_game"), site)
shutil.copytree(os.path.join(ROOT, "assets", "pets", "game"), os.path.join(site, "models"))


class Q(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a):
        pass


srv = socketserver.ThreadingTCPServer(("127.0.0.1", 0), partial(Q, directory=site))
srv.daemon_threads = True
threading.Thread(target=srv.serve_forever, daemon=True).start()
port = srv.server_address[1]

with sync_playwright() as pw:
    b = pw.chromium.launch(channel="chrome", headless=True, args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist", "--enable-webgl"])
    pg = b.new_page(viewport={"width": 420, "height": 860})
    logs = []
    pg.on("console", lambda m: logs.append(m.type + ": " + m.text))
    pg.on("pageerror", lambda e: logs.append("PAGEERROR: " + str(e)))
    pg.add_init_script("window.__msgs=[];window.TrevixGame={postMessage:function(m){window.__msgs.push(m)}};")
    pg.goto(f"http://127.0.0.1:{port}/index.html")
    try:
        pg.wait_for_function("window.TG && TG.state.mode==='menu'", timeout=90000)
    except Exception as e:  # noqa: BLE001
        print("NO LISTO", e)
    pg.wait_for_timeout(1500)
    pg.screenshot(path=os.path.join(out, "00_menu.png"))
    pg.evaluate(f"TG.start({{level:{level}}}); TG.state.god=true; TG.state.travel={dist0 * 3.2}; TG.state.dist={dist0};")
    for i in range(1, 7):
        pg.evaluate(f"TG.state.dist; (function(){{ var x=Math.sin({i}*1.7)*4; TG.state; }})()")
        pg.wait_for_timeout(2500)
        pg.screenshot(path=os.path.join(out, f"{i:02d}_play.png"))
        print(i, pg.evaluate("JSON.stringify(TG.snapshot())"))
    print("\n".join(logs[:30]))
    b.close()
