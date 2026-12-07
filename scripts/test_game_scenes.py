"""Capturas de TREVIX DRAGON por escena (estación, hora, objetos): python scripts/test_game_scenes.py carpeta_salida"""
import http.server, os, shutil, socketserver, sys, tempfile, threading
from functools import partial
from playwright.sync_api import sync_playwright

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
out = sys.argv[1]
only = sys.argv[2:]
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

# nombre: (estación, hora, [objetos], espera ms)
SCENES = {
    "a_spring_day": (0, 0.15, ["o:cloud:-4:1:-30", "o:island:4:2:-46", "o:balloon:-1:3:-70", "o:mountain:-8:3:-90", "o:coin:0:0:-14", "o:coin:0:0:-18", "o:gem:1:1:-22"], 500),
    "b_summer_sunset": (1, 0.47, ["e:eagle:-3:6:-80", "e:bee:2:1:-60", "e:Pterodactylus:4:6:-120", "o:ring:0:1:-26", "o:arch:0:1:-50"], 700),
    "c_autumn_dusk": (2, 0.55, ["e:wyvern_fly:0:2:-90", "o:storm:0:8.5:-40", "o:chest:2:0:-30", "o:magnet:-3:1:-20", "o:shield:-1:1:-20", "o:boost:1:1:-20", "o:mult:3:1:-20"], 1500),
    "d_winter_night": (3, 0.75, ["e:Trex:5:0:-60", "e:bat:-2:1:-70", "e:bat:0:1.5:-72", "e:bat:2:1:-70", "o:island:-4:0:-40", "o:energy:0:2:-18"], 1500),
}

with sync_playwright() as pw:
    b = pw.chromium.launch(channel="chrome", headless=True, args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist", "--enable-webgl"])
    pg = b.new_page(viewport={"width": 420, "height": 860})
    logs = []
    pg.on("pageerror", lambda e: logs.append("PAGEERROR: " + str(e)))
    pg.on("console", lambda m: logs.append(m.type + ": " + m.text) if m.type in ("error", "warning") else None)
    pg.add_init_script("window.__msgs=[];window.TrevixGame={postMessage:function(m){window.__msgs.push(m)}};")
    pg.goto(f"http://127.0.0.1:{port}/index.html")
    try:
        pg.wait_for_function("window.TG && TG.state && TG.state.mode==='menu'", timeout=120000)
    except Exception:  # noqa: BLE001
        print("\n".join(logs))
        raise SystemExit(1)
    if not only or "menu" in only:
        pg.wait_for_timeout(1500)
        pg.screenshot(path=os.path.join(out, "menu.png"))
        print("menu ok")
    for name, (season, tod, items, wait) in SCENES.items():
        if only and name not in only:
            continue
        pg.evaluate(f"TG.start({{level:3, points:2200, levelMin:1500, levelNext:5000}}); TG.state.god=true; TG.state.spawnCursor=1e9; TG.state.puTimer=1e9; TG.state.portalTimer=1e9; TG.setSeason({season}); TG.setTime({tod});")
        pg.wait_for_timeout(300)
        for it in items:
            k, key, x, y, z = it.split(":")
            if k == "e":
                pg.evaluate(f"TG.debug.enemy('{key}',{x},{y},{z})")
            else:
                pg.evaluate(f"TG.debug.obstacle('{key}',{x},{y},{z})")
        pg.wait_for_timeout(wait)
        pg.evaluate("TG.pause()")
        pg.wait_for_timeout(300)
        pg.screenshot(path=os.path.join(out, name + ".png"))
        print(name, pg.evaluate("JSON.stringify(TG.snapshot())"))
    print("\n".join(logs[:30]))
    b.close()
