"""Captura de objetos/enemigos de TREVIX DRAGON (mundo congelado)."""
import http.server, os, shutil, socketserver, sys, tempfile, threading
from functools import partial
from playwright.sync_api import sync_playwright

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
out = sys.argv[1]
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

SHOTS = {
    "enemies1": [("Pterodactylus", -3, 1, -22), ("Oviraptor", 3, 0, -26), ("Asianladybeetle", 0, 2, -18), ("RoseChafer", -4, 3, -34), ("HarlequinBeetle", 4, 3, -30)],
    "enemies2": [("GolofaBeetle", -3, 1, -22), ("AtlasBeetle", 3, 1, -24), ("RainbowScarab", 0, 3, -18), ("Plesiosaurus", 0, 0, -36)],
    "enemies3": [("TitanBeetle", -3, 1, -26), ("Manticora", 4, 2, -32), ("Carnotaurus", 0, 0, -60), ("Trex", -6, 1, -50), ("Spinosaurus", 6, 1, -44)],
    "obst1": [("cloud", -3, 1, -22), ("dark", 3, 0, -26), ("island", 0, 2, -34), ("mountain", -6, 2, -50), ("mountain", 7, 3, -60)],
    "obst2": [("arch", 0, 1, -24), ("ring", 0, 1, -14), ("storm", 3, 1, -40), ("portal", -3, 1, -32)],
    "power": [("magnet", -4, 2, -14), ("shield", -2, 2, -14), ("boost", 0, 2, -14), ("mult", 2, 2, -14), ("energy", 4, 2, -14), ("coin", 0, 0, -10), ("coin", 1, 0, -14)],
}

with sync_playwright() as pw:
    b = pw.chromium.launch(channel="chrome", headless=True, args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist", "--enable-webgl"])
    pg = b.new_page(viewport={"width": 420, "height": 860})
    logs = []
    pg.on("pageerror", lambda e: logs.append("PAGEERROR: " + str(e)))
    pg.add_init_script("window.__msgs=[];window.TrevixGame={postMessage:function(m){window.__msgs.push(m)}};")
    pg.goto(f"http://127.0.0.1:{port}/index.html")
    pg.on("console", lambda m: logs.append(m.type + ": " + m.text) if m.type == "error" else None)
    try:
        pg.wait_for_function("window.TG && TG.state.mode==='menu'", timeout=30000)
    except Exception:  # noqa: BLE001
        print("\n".join(logs))
        raise SystemExit(1)
    pg.wait_for_timeout(800)
    for name, items in SHOTS.items():
        pg.evaluate("TG.start({level:4}); TG.state.god=true; TG.state.spawnCursor=1e9; TG.state.invuln=99;")
        for (k, x, y, z) in items:
            if name.startswith("enemies"):
                pg.evaluate(f"var e=TG.debug.enemy('{k}',{x},{y},{z}); e.committed=true; e.def=Object.assign({{}},e.def,{{mode:'static'}});")
            else:
                pg.evaluate(f"TG.debug.obstacle('{k}',{x},{y},{z})")
        pg.wait_for_timeout(300)
        pg.evaluate("TG.pause()")
        pg.wait_for_timeout(400)
        pg.screenshot(path=os.path.join(out, name + ".png"))
        print(name, "ok")
    print("\n".join(logs))
    b.close()
