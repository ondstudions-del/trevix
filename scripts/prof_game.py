"""Mide el coste de TREVIX DRAGON (draw calls, triángulos, tiempos de reconstrucción de terreno): python scripts/prof_game.py"""
import http.server, json, os, shutil, socketserver, tempfile, threading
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
port = srv.server_address[1]

with sync_playwright() as pw:
    b = pw.chromium.launch(channel="chrome", headless=True, args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist", "--enable-webgl"])
    pg = b.new_page(viewport={"width": 420, "height": 860})
    logs = []
    pg.on("pageerror", lambda e: logs.append("PAGEERROR: " + str(e)))
    pg.add_init_script("window.__msgs=[];window.TrevixGame={postMessage:function(m){window.__msgs.push(m)}};")
    pg.goto(f"http://127.0.0.1:{port}/index.html?fixq")
    pg.wait_for_function("window.TG && TG.state && TG.state.mode==='menu'", timeout=120000)
    pg.evaluate("TG.start({level:2}); TG.state.god=true;")
    pg.wait_for_timeout(3000)
    p = pg.evaluate("TG.perf()")
    models = p.pop("models")
    print("render", p)
    print("modelos (tris):", sorted(models.items(), key=lambda kv: -kv[1])[:20])
    pg.evaluate("window.__ft=[];(function f(t){if(window.__lt)__ft.push(t-__lt);__lt=t;requestAnimationFrame(f)})(performance.now());"
                "window.__lt=0;setInterval(function(){TG.P.tx=Math.sin(performance.now()/900)*5;TG.P.ty=Math.cos(performance.now()/1300)*2;},50);")
    pg.wait_for_timeout(int(os.environ.get("SECS", "20")) * 1000)
    ft = sorted(pg.evaluate("__ft"))
    print("frames", len(ft), "p50", round(ft[len(ft) // 2], 1), "p95", round(ft[int(len(ft) * .95)], 1), "max", round(ft[-1], 1))
    print("tras correr", {k: v for k, v in pg.evaluate("TG.perf()").items() if k != "models"}, pg.evaluate("JSON.stringify(TG.snapshot())"))
    t = pg.evaluate("(function(){var t=performance.now();for(var i=0;i<4;i++)TG.setSeason(i%4);return (performance.now()-t)/24;})()")
    print("buildChunk ms (media):", round(t, 2))
    print("\n".join(logs[:20]))
    b.close()
