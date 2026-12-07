"""Vista previa de un GLB desde varios ángulos (model-viewer + Chrome): python scripts/preview_glb.py archivo.glb salida.png"""
import http.server
import io
import os
import socketserver
import sys
import threading
from functools import partial

from PIL import Image
from playwright.sync_api import sync_playwright

src = os.path.abspath(sys.argv[1])
out = sys.argv[2]
folder, name = os.path.split(src)


class Q(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def end_headers(self):
        self.send_header("Access-Control-Allow-Origin", "*")
        super().end_headers()


srv = socketserver.ThreadingTCPServer(("127.0.0.1", 0), partial(Q, directory=folder))
srv.daemon_threads = True
threading.Thread(target=srv.serve_forever, daemon=True).start()
port = srv.server_address[1]
HTML = """<html><body style="margin:0;background:#334"><script type="module" src="https://ajax.googleapis.com/ajax/libs/model-viewer/4.0.0/model-viewer.min.js"></script>
<model-viewer id="m" src="http://127.0.0.1:%d/%s" camera-orbit="%s" field-of-view="30deg" environment-image="neutral" style="width:400px;height:400px"></model-viewer></body></html>"""
views = [("0deg 80deg auto", "frente"), ("180deg 80deg auto", "atras"), ("90deg 80deg auto", "lado"), ("30deg 20deg auto", "arriba")]
imgs = []
with sync_playwright() as pw:
    b = pw.chromium.launch(channel="chrome", headless=True, args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist", "--enable-webgl"])
    pg = b.new_page(viewport={"width": 400, "height": 400})
    for orbit, _ in views:
        url = f"http://127.0.0.1:{port}/__p.html"
        pg.route(url, lambda r, req, h=HTML % (port, name, orbit): r.fulfill(body=h, content_type="text/html"))
        pg.goto(url, wait_until="domcontentloaded")
        pg.wait_for_function("document.getElementById('m') && document.getElementById('m').loaded", timeout=60000)
        pg.wait_for_timeout(600)
        imgs.append(Image.open(io.BytesIO(pg.screenshot())))
        pg.unroute(url)
    b.close()
sheet = Image.new("RGB", (800, 800))
for i, im in enumerate(imgs):
    sheet.paste(im, ((i % 2) * 400, (i // 2) * 400))
sheet.save(out)
