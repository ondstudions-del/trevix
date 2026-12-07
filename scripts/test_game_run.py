"""Partida automática de TREVIX DRAGON (piloto simple) para detectar errores: python scripts/test_game_run.py out [dist] [segundos] [god]"""
import http.server, os, shutil, socketserver, sys, tempfile, threading, time
from functools import partial
from playwright.sync_api import sync_playwright

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
out = sys.argv[1]
dist0 = float(sys.argv[2]) if len(sys.argv) > 2 else 0
secs = float(sys.argv[3]) if len(sys.argv) > 3 else 40
god = len(sys.argv) > 4 and sys.argv[4] == "god"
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

PILOT = """
(function(){
  var S=TG.state,P=TG.P,best=null,bd=1e9;
  var w=TG.world();
  for(var i=0;i<w.length;i++){var o=w[i]; if((o.type==='coin'||o.type==='power'||o.type==='gem')&&o.g.position.z<-2&&o.g.position.z>-60){var d=-o.g.position.z; if(d<bd){bd=d;best=o;}}}
  var tx=0,ty=0.6;
  if(best){tx=best.g.position.x;ty=best.g.position.y;}
  for(var j=0;j<w.length;j++){var q=w[j]; if(q.type==='enemy'&&q.g.position.z<-10&&q.g.position.z>-90) TG.fire();
    if(q.type==='coin'||q.type==='power'||q.type==='portal'||q.type==='gem')continue; var z=q.g.position.z; if(z>-30&&z<-1){ var dx=P.tx-q.g.position.x; var dy=P.ty-q.g.position.y; var R=(q.R||q.r||3)+2; if(Math.hypot(dx,dy)<R&&q.type!=='ring'){ tx=P.tx+(dx>=0?1:-1)*3; ty=P.ty+(dy>=0?1:-1)*2; } } }
  P.tx=Math.max(-6,Math.min(6,tx)); P.ty=Math.max(-2.7,Math.min(4.3,ty));
})()
"""

with sync_playwright() as pw:
    b = pw.chromium.launch(channel="chrome", headless=True, args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist", "--enable-webgl"])
    pg = b.new_page(viewport={"width": 420, "height": 860})
    logs = []
    pg.on("pageerror", lambda e: logs.append("PAGEERROR: " + str(e)))
    pg.on("console", lambda m: logs.append(m.type + ": " + m.text) if m.type == "error" else None)
    pg.add_init_script("window.__msgs=[];window.TrevixGame={postMessage:function(m){window.__msgs.push(m)}};")
    pg.goto(f"http://127.0.0.1:{port}/index.html")
    pg.wait_for_function("window.TG && TG.state && TG.state.mode==='menu'", timeout=120000)
    pg.evaluate(f"TG.start({{level:2, points:900, levelMin:0, levelNext:1500}}); TG.state.dist={dist0}; TG.state.god={'true' if god else 'false'};")
    t0 = time.time()
    shots = 0
    while time.time() - t0 < secs:
        pg.evaluate(PILOT)
        pg.wait_for_timeout(120)
        if time.time() - t0 > shots * 8 + 6:
            shots += 1
            pg.screenshot(path=os.path.join(out, f"run_{shots}.png"))
            print(pg.evaluate("JSON.stringify(TG.snapshot())"))
        if pg.evaluate("TG.state.mode") == "over":
            break
    print(pg.evaluate("JSON.stringify(TG.snapshot())"))
    print("quit ->", pg.evaluate("TG.quit()"))
    print(pg.evaluate("JSON.stringify(window.__msgs.slice(-2))"))
    print("\n".join(logs[:20]))
    b.close()
