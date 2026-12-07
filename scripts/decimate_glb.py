"""Reduce la malla de un GLB estático (posición/normal/uv) conservando las UV y las texturas.

  python scripts/decimate_glb.py entrada.glb salida.glb [triangulos=18000]
Requiere: pip install pymeshlab numpy pillow
"""
from __future__ import annotations

import sys

import numpy as np
import pymeshlab

sys.path.insert(0, __file__.rsplit("scripts", 1)[0] + "scripts")
from glb_tool import read_glb, write_glb  # noqa: E402

COMP = {5126: np.float32, 5125: np.uint32, 5123: np.uint16}
NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}


def accessor(js, binc, idx):
    a = js["accessors"][idx]
    bv = js["bufferViews"][a["bufferView"]]
    off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    nc = NCOMP[a["type"]]
    dt = np.dtype(COMP[a["componentType"]])
    stride = bv.get("byteStride") or nc * dt.itemsize
    if stride == nc * dt.itemsize:
        arr = np.frombuffer(binc, dtype=dt, count=a["count"] * nc, offset=off).reshape(a["count"], nc)
    else:
        raw = np.frombuffer(binc, dtype=np.uint8, count=stride * (a["count"] - 1) + nc * dt.itemsize, offset=off)
        arr = np.lib.stride_tricks.as_strided(raw, shape=(a["count"], nc * dt.itemsize), strides=(stride, 1)).copy().view(dt).reshape(a["count"], nc)
    return arr if nc > 1 else arr.reshape(-1)


def main(src: str, dst: str, target: int):
    js, binc = read_glb(src)
    prim = js["meshes"][0]["primitives"][0]
    pos = accessor(js, binc, prim["attributes"]["POSITION"]).astype(np.float64)
    uv = accessor(js, binc, prim["attributes"]["TEXCOORD_0"]).astype(np.float64)
    idx = accessor(js, binc, prim["indices"]).astype(np.int32).reshape(-1, 3)
    print("entrada:", len(pos), "vértices", len(idx), "triángulos")

    # Soldar vértices por posición (las costuras UV duplican vértices) y conservar UV por esquina (wedge).
    q = np.round(pos / 1e-6).astype(np.int64)
    _, first, inv = np.unique(q, axis=0, return_index=True, return_inverse=True)
    inv = inv.reshape(-1)
    wpos = pos[first]
    widx = inv[idx].astype(np.int32)
    wedge = uv[idx.reshape(-1)]
    print("soldados:", len(wpos), "vértices")

    # OBJ + MTL con textura ficticia: MeshLab necesita el id de textura por cara.
    import os
    import tempfile

    from PIL import Image

    tdir = tempfile.mkdtemp(prefix="dec_")
    Image.new("RGB", (4, 4), (200, 120, 60)).save(os.path.join(tdir, "t.png"))
    with open(os.path.join(tdir, "in.mtl"), "w") as f:
        f.write("newmtl m\nmap_Kd t.png\n")
    with open(os.path.join(tdir, "in.obj"), "w") as f:
        f.write("mtllib in.mtl\nusemtl m\n")
        f.write("".join("v %.7f %.7f %.7f\n" % tuple(p) for p in wpos))
        f.write("".join("vt %.7f %.7f\n" % tuple(t) for t in wedge))
        f.write("".join("f %d/%d %d/%d %d/%d\n" % (a + 1, 3 * i + 1, b + 1, 3 * i + 2, c + 1, 3 * i + 3) for i, (a, b, c) in enumerate(widx)))
    ms = pymeshlab.MeshSet()
    ms.load_new_mesh(os.path.join(tdir, "in.obj"))
    print("cargado:", ms.current_mesh().vertex_number(), ms.current_mesh().face_number())
    ms.meshing_decimation_quadric_edge_collapse_with_texture(
        targetfacenum=target,
        qualitythr=0.3,
        extratcoordw=0.5,
        preserveboundary=False,
        optimalplacement=True,
    )
    ms.compute_normal_per_vertex()
    # Exportar a OBJ para recuperar wedge UV exactos y reindexar.
    import os
    import tempfile

    tmp = os.path.join(tempfile.gettempdir(), "dragon_dec.obj")
    ms.save_current_mesh(tmp, save_vertex_normal=True, save_wedge_texcoord=True, save_vertex_color=False)
    P, T, N, F = [], [], [], []
    for line in open(tmp, encoding="utf-8"):
        if line.startswith("v "):
            P.append([float(x) for x in line.split()[1:4]])
        elif line.startswith("vt "):
            T.append([float(x) for x in line.split()[1:3]])
        elif line.startswith("vn "):
            N.append([float(x) for x in line.split()[1:4]])
        elif line.startswith("f "):
            F.append([tuple(int(i) - 1 if i else -1 for i in (tok.split("/") + ["", ""])[:3]) for tok in line.split()[1:]])
    uniq = {}
    vp, vt, vn, ii = [], [], [], []
    for face in F:
        for (p, t, n) in face[:3]:
            key = (p, t, n)
            if key not in uniq:
                uniq[key] = len(vp)
                vp.append(P[p])
                vt.append(T[t] if t >= 0 else [0, 0])
                vn.append(N[n] if n >= 0 else [0, 1, 0])
            ii.append(uniq[key])
    vp = np.array(vp, dtype=np.float32)
    vt = np.array(vt, dtype=np.float32)
    vn = np.array(vn, dtype=np.float32)
    # OBJ invierte V respecto a glTF cuando MeshLab exporta: conservar la convención de entrada (glTF: v hacia abajo).
    ii = np.array(ii, dtype=np.uint32)
    print("salida:", len(vp), "vértices", len(ii) // 3, "triángulos")

    # Reconstruir binario: imágenes originales + nueva geometría.
    new_bin = bytearray()
    views, accs = [], []

    def add_view(data: bytes, target=None):
        pad = (4 - len(new_bin) % 4) % 4
        new_bin.extend(b"\0" * pad)
        v = {"buffer": 0, "byteOffset": len(new_bin), "byteLength": len(data)}
        if target:
            v["target"] = target
        new_bin.extend(data)
        views.append(v)
        return len(views) - 1

    for img in js.get("images", []):
        bv = js["bufferViews"][img["bufferView"]]
        raw = binc[bv.get("byteOffset", 0) : bv.get("byteOffset", 0) + bv["byteLength"]]
        img["bufferView"] = add_view(raw)
    for arr, comp, typ, tgt, mm in [
        (vp, 5126, "VEC3", 34962, True),
        (vn, 5126, "VEC3", 34962, False),
        (vt, 5126, "VEC2", 34962, False),
        (ii, 5125, "SCALAR", 34963, False),
    ]:
        bvi = add_view(arr.tobytes(), tgt)
        acc = {"bufferView": bvi, "componentType": comp, "count": int(len(arr)), "type": typ}
        if mm:
            acc["min"] = vp.min(axis=0).tolist()
            acc["max"] = vp.max(axis=0).tolist()
        accs.append(acc)
    js["bufferViews"] = views
    js["accessors"] = accs
    js["buffers"] = [{"byteLength": len(new_bin)}]
    prim["attributes"] = {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}
    prim["indices"] = 3
    write_glb(dst, js, bytes(new_bin))
    print("guardado", dst, len(new_bin) // 1024, "KB")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 18000)
