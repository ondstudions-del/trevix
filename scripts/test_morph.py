"""Renderiza un GLB con morph targets (pose base / arriba / abajo) con three.js: python scripts/test_morph.py modelo.glb salida.png"""
import http.server, io, os, shutil, socketserver, sys, tempfile, threading
from functools import partial
from PIL import Image
from playwright.sync_api import sync_playwright

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src, out = sys.argv[1], sys.argv[2]
site = os.path.join(tempfile.gettempdir(), "morph_site")
shutil.rmtree(site, ignore_errors=True)
os.makedirs(site)
for f in ("three.min.js", "GLTFLoader.js"):
    shutil.copy(os.path.join(ROOT, "mobile", "assets", "pet_game", f), site)
shutil.copy(src, os.path.join(site, "m.glb"))
with open(os.path.join(site, "index.html"), "w") as f:
    f.write("""<html><body style="margin:0;background:#556"><script src="three.min.js"></script><script src="GLTFLoader.js"></script><script>
var r=new THREE.WebGLRenderer({antialias:true});r.setSize(400,400);r.outputEncoding=THREE.sRGBEncoding;document.body.appendChild(r.domElement);
var s=new THREE.Scene();s.add(new THREE.HemisphereLight(0xffffff,0x445566,1.2));var d=new THREE.DirectionalLight(0xffffff,1);d.position.set(3,6,4);s.add(d);
var c=new THREE.PerspectiveCamera(40,1,0.1,200);var meshes=[];
new THREE.GLTFLoader().load('m.glb',function(g){var b=new THREE.Box3().setFromObject(g.scene);var sz=b.getSize(new THREE.Vector3()).length();var ct=b.getCenter(new THREE.Vector3());
g.scene.traverse(function(o){if(o.morphTargetInfluences)meshes.push(o)});s.add(g.scene);window.view=function(w,az,el){meshes.forEach(function(m){m.morphTargetInfluences[0]=w[0];m.morphTargetInfluences[1]=w[1]});
c.position.set(ct.x+Math.sin(az)*Math.cos(el)*sz,ct.y+Math.sin(el)*sz,ct.z+Math.cos(az)*Math.cos(el)*sz);c.lookAt(ct);r.render(s,c)};window.ready=1;});
</script></body></html>""")


class Q(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a):
        pass


srv = socketserver.ThreadingTCPServer(("127.0.0.1", 0), partial(Q, directory=site))
srv.daemon_threads = True
threading.Thread(target=srv.serve_forever, daemon=True).start()
views = [([0, 0], 3.14, 0.35), ([1, 0], 3.14, 0.35), ([0, 1], 3.14, 0.35), ([0, 0], 0.0, 0.2), ([1, 0], 1.57, 0.1), ([0, 1], 1.57, 0.1)]
with sync_playwright() as pw:
    b = pw.chromium.launch(channel="chrome", headless=True, args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--enable-webgl"])
    pg = b.new_page(viewport={"width": 400, "height": 400})
    pg.goto(f"http://127.0.0.1:{srv.server_address[1]}/index.html")
    pg.wait_for_function("window.ready", timeout=60000)
    imgs = []
    for w, az, el in views:
        pg.evaluate(f"view({w},{az},{el})")
        imgs.append(Image.open(io.BytesIO(pg.screenshot())))
    b.close()
sheet = Image.new("RGB", (1200, 800))
for i, im in enumerate(imgs):
    sheet.paste(im, ((i % 3) * 400, (i // 3) * 400))
sheet.save(out)
