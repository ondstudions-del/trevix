"""Utilidades GLB: info y reducción de texturas (para el minijuego TREVIX DRAGON).

  python scripts/glb_tool.py info archivo.glb
  python scripts/glb_tool.py shrink entrada.glb salida.glb [max_px=512] [calidad=82]
"""
from __future__ import annotations

import io
import json
import struct
import sys

from PIL import Image


def read_glb(path: str):
    data = open(path, "rb").read()
    magic, ver, length = struct.unpack_from("<4sII", data, 0)
    assert magic == b"glTF", "no es GLB"
    off = 12
    js = None
    binc = b""
    while off < length:
        clen, ctype = struct.unpack_from("<II", data, off)
        chunk = data[off + 8 : off + 8 + clen]
        if ctype == 0x4E4F534A:
            js = json.loads(chunk.decode("utf-8"))
        elif ctype == 0x004E4942:
            binc = chunk
        off += 8 + clen
    return js, binc


def write_glb(path: str, js: dict, binc: bytes):
    jb = json.dumps(js, separators=(",", ":")).encode("utf-8")
    jb += b" " * ((4 - len(jb) % 4) % 4)
    binc += b"\0" * ((4 - len(binc) % 4) % 4)
    total = 12 + 8 + len(jb) + 8 + len(binc)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, total))
        f.write(struct.pack("<II", len(jb), 0x4E4F534A))
        f.write(jb)
        f.write(struct.pack("<II", len(binc), 0x004E4942))
        f.write(binc)


def info(path: str):
    js, binc = read_glb(path)
    print("bin bytes:", len(binc))
    print("nodes:", len(js.get("nodes", [])), "meshes:", len(js.get("meshes", [])), "skins:", len(js.get("skins", [])))
    print("animations:", [a.get("name") for a in js.get("animations", [])])
    for i, img in enumerate(js.get("images", [])):
        bv = js["bufferViews"][img["bufferView"]]
        raw = binc[bv.get("byteOffset", 0) : bv.get("byteOffset", 0) + bv["byteLength"]]
        im = Image.open(io.BytesIO(raw))
        print(f"image {i}: {im.size} {im.format} {len(raw)//1024} KB mime={img.get('mimeType')}")
    # bounding box del primer POSITION accessor de cada mesh
    for m in js.get("meshes", []):
        for p in m["primitives"]:
            a = js["accessors"][p["attributes"]["POSITION"]]
            print("mesh", m.get("name"), "min", a.get("min"), "max", a.get("max"))


def shrink(src: str, dst: str, max_px: int = 512, quality: int = 82):
    js, binc = read_glb(src)
    views = js["bufferViews"]
    img_views = {img["bufferView"]: i for i, img in enumerate(js.get("images", []))}
    new_bin = bytearray()
    new_views = []
    for vi, bv in enumerate(views):
        off = bv.get("byteOffset", 0)
        raw = binc[off : off + bv["byteLength"]]
        if vi in img_views:
            im = Image.open(io.BytesIO(raw))
            im.thumbnail((max_px, max_px), Image.LANCZOS)
            buf = io.BytesIO()
            has_alpha = im.mode in ("RGBA", "LA") and im.getchannel("A").getextrema()[0] < 250
            if has_alpha:
                im.convert("RGBA").save(buf, "PNG", optimize=True)
                mime = "image/png"
            else:
                im.convert("RGB").save(buf, "JPEG", quality=quality, optimize=True)
                mime = "image/jpeg"
            raw = buf.getvalue()
            js["images"][img_views[vi]]["mimeType"] = mime
        pad = (4 - len(new_bin) % 4) % 4
        new_bin += b"\0" * pad
        nv = dict(bv)
        nv["byteOffset"] = len(new_bin)
        nv["byteLength"] = len(raw)
        new_bin += raw
        new_views.append(nv)
    js["bufferViews"] = new_views
    js["buffers"] = [{"byteLength": len(new_bin)}]
    write_glb(dst, js, bytes(new_bin))
    print(f"{src} -> {dst}: {len(binc)//1024} KB -> {len(new_bin)//1024} KB")


if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "info":
        info(sys.argv[2])
    elif cmd == "shrink":
        shrink(sys.argv[2], sys.argv[3], int(sys.argv[4]) if len(sys.argv) > 4 else 512, int(sys.argv[5]) if len(sys.argv) > 5 else 82)
