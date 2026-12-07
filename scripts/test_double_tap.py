"""Comprueba que el doble toque lanza fuego y que un toque simple / arrastre no: python scripts/test_double_tap.py"""
import http.server, os, shutil, socketserver, tempfile, threading
from functools import partial
from playwright.sync_api import sync_playwright

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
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

with sync_playwright() as pw:
    b = pw.chromium.launch(channel="chrome", headless=True, args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--enable-webgl"])
    pg = b.new_page(viewport={"width": 420, "height": 860})
    errs = []
    pg.on("pageerror", lambda e: errs.append(str(e)))
    pg.add_init_script("window.TrevixGame={postMessage:function(){}};")
    pg.goto(f"http://127.0.0.1:{srv.server_address[1]}/index.html?fixq")
    pg.wait_for_function("window.TG && TG.state && TG.state.mode==='menu'", timeout=120000)
    pg.evaluate("TG.start({level:3}); TG.state.god=true;")
    pg.wait_for_timeout(500)
    shots = "TG.state.fire"

    def fire_left():
        return pg.evaluate(shots)

    f0 = fire_left()
    pg.mouse.click(200, 400)
    pg.wait_for_timeout(600)
    print("toque simple: fuego", f0, "->", fire_left())
    f0 = fire_left()
    pg.mouse.move(200, 400); pg.mouse.down(); pg.mouse.move(260, 360, steps=4); pg.mouse.up()
    pg.mouse.move(200, 400); pg.mouse.down(); pg.mouse.up()
    print("arrastre + toque: fuego", f0, "->", fire_left())
    pg.wait_for_timeout(600)
    f0 = fire_left()
    pg.mouse.click(200, 400); pg.mouse.click(205, 402)
    print("doble toque: fuego", f0, "->", fire_left())
    print("errores:", errs[:5])
    b.close()
