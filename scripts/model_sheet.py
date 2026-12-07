"""Hoja de contacto de varios GLB (vista frontal 3/4) con three.js: python scripts/model_sheet.py salida.png a.glb b.glb ..."""
import http.server, io, os, shutil, socketserver, sys, tempfile, threading
from functools import partial
from PIL import Image, ImageDraw
from playwright.sync_api import sync_playwright

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
out, files = sys.argv[1], sys.argv[2:]
site = os.path.join(tempfile.gettempdir(), "sheet_site")
shutil.rmtree(site, ignore_errors=True)
os.makedirs(site)
for f in ("three.min.js", "GLTFLoader.js"):
    shutil.copy(os.path.join(ROOT, "mobile", "assets", "pet_game", f), site)
for i, f in enumerate(files):
    shutil.copy(f, os.path.join(site, f"m{i}.glb"))
with open(os.path.join(site, "index.html"), "w") as f:
    f.write("""<html><body style="margin:0"><script src="three.min.js"></script><script src="GLTFLoader.js"></script><script>
var r=new THREE.WebGLRenderer({antialias:true});r.setSize(260,260);r.outputEncoding=THREE.sRGBEncoding;r.setClearColor(0x8899bb);document.body.appendChild(r.domElement);
var c=new THREE.PerspectiveCamera(40,1,0.01,500);
window.show=function(i){return new Promise(function(res){new THREE.GLTFLoader().load('m'+i+'.glb',function(g){var s=new THREE.Scene();s.add(new THREE.HemisphereLight(0xffffff,0x445566,1.2));var d=new THREE.DirectionalLight(0xffffff,1);d.position.set(3,6,4);s.add(d);
s.add(g.scene);var b=new THREE.Box3().setFromObject(g.scene);var sz=b.getSize(new THREE.Vector3());var ct=b.getCenter(new THREE.Vector3());var L=sz.length();
c.position.set(ct.x+L*0.55,ct.y+L*0.35,ct.z+L*0.85);c.lookAt(ct);r.render(s,c);res(sz.x.toFixed(2)+'x'+sz.y.toFixed(2)+'x'+sz.z.toFixed(2)+' a:'+g.animations.map(function(a){return a.name}).join(','));},undefined,function(e){res('ERR '+e)})})};window.ready=1;
</script></body></html>""")


class Q(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a):
        pass


srv = socketserver.ThreadingTCPServer(("127.0.0.1", 0), partial(Q, directory=site))
srv.daemon_threads = True
threading.Thread(target=srv.serve_forever, daemon=True).start()
cols = 6
sheet = Image.new("RGB", (cols * 260, ((len(files) + cols - 1) // cols) * 280), (30, 30, 40))
with sync_playwright() as pw:
    b = pw.chromium.launch(channel="chrome", headless=True, args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--enable-webgl"])
    pg = b.new_page(viewport={"width": 260, "height": 260})
    pg.goto(f"http://127.0.0.1:{srv.server_address[1]}/index.html")
    pg.wait_for_function("window.ready", timeout=60000)
    for i, f in enumerate(files):
        info = pg.evaluate(f"show({i})")
        im = Image.open(io.BytesIO(pg.screenshot()))
        x, y = (i % cols) * 260, (i // cols) * 280
        sheet.paste(im, (x, y))
        ImageDraw.Draw(sheet).text((x + 4, y + 262), os.path.basename(f)[:-4] + " " + info, fill=(255, 255, 255))
        print(os.path.basename(f), info)
    b.close()
sheet.save(out)
