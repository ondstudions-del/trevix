"""Combina 3 poses estáticas (alas extendidas / arriba / abajo) en un GLB con 2 morph targets para aletear.
  python scripts/bake_flap_glb.py spread.glb up.glb down.glb salida.glb
Requiere que las poses compartan topología (mismo orden de vértices e índices), como en el pack Dragons and Wyverns.
"""
import struct
import sys

import numpy as np

sys.path.insert(0, __file__.rsplit("scripts", 1)[0] + "scripts")
from glb_tool import read_glb, write_glb  # noqa: E402

DT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
NORM = {5120: 127.0, 5121: 255.0, 5122: 32767.0, 5123: 65535.0}


def acc(js, b, i):
    a = js["accessors"][i]
    bv = js["bufferViews"][a["bufferView"]]
    dt = np.dtype(DT[a["componentType"]])
    nc = NC[a["type"]]
    off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = bv.get("byteStride") or nc * dt.itemsize
    raw = np.frombuffer(b, dtype=np.uint8, count=stride * (a["count"] - 1) + nc * dt.itemsize, offset=off)
    arr = np.lib.stride_tricks.as_strided(raw, shape=(a["count"], nc * dt.itemsize), strides=(stride, 1)).copy().view(dt).reshape(a["count"], nc)
    arr = arr.astype(np.float64)
    if a.get("normalized"):
        arr = np.maximum(arr / NORM[a["componentType"]], -1.0)
    return arr


def quat_mat(q):
    x, y, z, w = q
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ])


def node_mat(n):
    m = np.eye(4)
    if "matrix" in n:
        return np.array(n["matrix"]).reshape(4, 4).T
    r = quat_mat(n.get("rotation", [0, 0, 0, 1]))
    s = np.diag(n.get("scale", [1, 1, 1]))
    m[:3, :3] = r @ s
    m[:3, 3] = n.get("translation", [0, 0, 0])
    return m


def world_mats(js):
    out = {}

    def walk(i, parent):
        m = parent @ node_mat(js["nodes"][i])
        out[i] = m
        for c in js["nodes"][i].get("children", []):
            walk(c, m)

    for r in js["scenes"][js.get("scene", 0)]["nodes"]:
        walk(r, np.eye(4))
    return out


def meshes(path):
    js, b = read_glb(path)
    wm = world_mats(js)
    res = []
    for ni, n in enumerate(js["nodes"]):
        if "mesh" not in n:
            continue
        m = wm[ni]
        nm = np.linalg.inv(m[:3, :3]).T
        for p in js["meshes"][n["mesh"]]["primitives"]:
            pos = acc(js, b, p["attributes"]["POSITION"])
            nor = acc(js, b, p["attributes"]["NORMAL"]) if "NORMAL" in p["attributes"] else None
            idx = acc(js, b, p["indices"]).astype(np.uint32).reshape(-1)
            wp = (m[:3, :3] @ pos.T).T + m[:3, 3]
            wn = None
            if nor is not None:
                wn = (nm @ nor.T).T
                wn /= np.maximum(np.linalg.norm(wn, axis=1, keepdims=True), 1e-9)
            res.append({"pos": wp, "nor": wn, "idx": idx, "mat": p.get("material"), "name": n.get("name", "")})
    return js, res


def main(spread, up, down, out):
    js, base = meshes(spread)
    _, pu = meshes(up)
    _, pd = meshes(down)
    assert len(base) == len(pu) == len(pd), "distinto número de mallas"
    binb = bytearray()
    views, accs, nodes, mlist = [], [], [], []

    def add(arr, comp, typ, target=None, mm=False):
        data = arr.astype(np.float32 if comp == 5126 else np.uint32).tobytes()
        binb.extend(b"\0" * ((4 - len(binb) % 4) % 4))
        v = {"buffer": 0, "byteOffset": len(binb), "byteLength": len(data)}
        if target:
            v["target"] = target
        binb.extend(data)
        views.append(v)
        a = {"bufferView": len(views) - 1, "componentType": comp, "count": int(len(arr)), "type": typ}
        if mm:
            a["min"] = arr.min(axis=0).astype(float).tolist()
            a["max"] = arr.max(axis=0).astype(float).tolist()
        accs.append(a)
        return len(accs) - 1

    # Las poses pueden deduplicar vértices distinto, pero conservan el orden de triángulos: se trabaja por esquina.
    def soup(m):
        nor = m["nor"][m["idx"]] if m["nor"] is not None else None
        return {"pos": m["pos"][m["idx"]], "nor": nor, "idx": np.arange(len(m["idx"]), dtype=np.uint32), "mat": m["mat"], "name": m["name"]}

    base, pu, pd = [soup(m) for m in base], [soup(m) for m in pu], [soup(m) for m in pd]
    for i, (b0, b1, b2) in enumerate(zip(base, pu, pd)):
        assert b0["pos"].shape == b1["pos"].shape == b2["pos"].shape, f"malla {i}: triángulos distintos"
        attrs = {"POSITION": add(b0["pos"], 5126, "VEC3", 34962, True)}
        if b0["nor"] is not None:
            attrs["NORMAL"] = add(b0["nor"], 5126, "VEC3", 34962)
        targets = []
        for other in (b1, b2):
            t = {"POSITION": add(other["pos"] - b0["pos"], 5126, "VEC3", 34962, True)}
            if b0["nor"] is not None:
                t["NORMAL"] = add(other["nor"] - b0["nor"], 5126, "VEC3", 34962)
            targets.append(t)
        ind = add(b0["idx"], 5125, "SCALAR", 34963)
        prim = {"attributes": attrs, "indices": ind, "targets": targets}
        if b0["mat"] is not None:
            prim["material"] = b0["mat"]
        mlist.append({"name": b0["name"], "primitives": [prim], "weights": [0, 0], "extras": {"targetNames": ["up", "down"]}})
        nodes.append({"name": b0["name"], "mesh": i})

    outjs = {
        "asset": {"version": "2.0", "generator": "trevix bake_flap_glb"},
        "scene": 0,
        "scenes": [{"nodes": [len(nodes)]}],
        "nodes": nodes + [{"name": "root", "children": list(range(len(nodes)))}],
        "meshes": mlist,
        "materials": js.get("materials", []),
        "accessors": accs,
        "bufferViews": views,
        "buffers": [{"byteLength": len(binb)}],
    }
    write_glb(out, outjs, bytes(binb))
    allp = np.vstack([m["pos"] for m in base])
    print("ok", out, len(binb) // 1024, "KB", "bbox", allp.min(axis=0).round(2), allp.max(axis=0).round(2))


if __name__ == "__main__":
    main(*sys.argv[1:5])
