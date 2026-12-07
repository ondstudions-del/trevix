"""Descarga modelos CC0 de 3dassets.dev para TREVIX DRAGON en assets/pets/game/.
  python scripts/fetch_game_assets.py
Las poses de dragón y wyvern se combinan en un GLB con morph targets (aleteo) con scripts/bake_flap_glb.py.
"""
import json
import os
import sys
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "pets", "game")
RAW = os.path.join(os.environ.get("TEMP", "/tmp"), "pg_raw")

ASSETS = {
    # poses (se combinan en morph targets)
    "_dragon_spread": "dragons-and-wyverns-western-dragon-wings-spread-8d633362",
    "_dragon_up": "dragons-and-wyverns-western-dragon-flying-wings-up-58ba034c",
    "_dragon_down": "dragons-and-wyverns-western-dragon-flying-wings-down-c07c1bc1",
    "_wyvern_spread": "dragons-and-wyverns-wyvern-wings-spread-a6d1b274",
    "_wyvern_up": "dragons-and-wyverns-wyvern-flying-wings-up-56c1b6fc",
    "_wyvern_down": "dragons-and-wyverns-wyvern-flying-wings-down-1fe20ea3",
    # criaturas
    "eastern_dragon": "dragons-and-wyverns-eastern-dragon-flying-bc200fcb",
    "eagle": "birds-and-flying-creatures-bald-eagle-wings-spread-5055cc5f",
    "bat": "birds-and-flying-creatures-pipistrelle-flying-6c30ea1f",
    "bee": "birds-and-flying-creatures-bumblebee-002bfbf1",
    "dragonfly": "birds-and-flying-creatures-emperor-dragonfly-d777b7b5",
    # coleccionables y poderes
    "gem": "pickups-and-collectibles-gem-spinning-709da790",
    "gem_ruby": "pickups-and-collectibles-gem-spinning-ruby-2a3877d0",
    "chest": "pickups-and-collectibles-treasure-chest-4d0f6bc2",
    "pu_magnet": "pickups-and-collectibles-magnet-orb-111c9c34",
    "pu_shield": "pickups-and-collectibles-shield-bubble-2b8cd684",
    "pu_boost": "pickups-and-collectibles-invincibility-star-485cc6af",
    "pu_mult": "pickups-and-collectibles-quest-token-arcane-fa0ddbf8",
    "pu_energy": "pickups-and-collectibles-heart-pickup-eb879634",
    # árboles por estación
    "tree_spring": "turning-seasons-spring-orchard-tree-4f507ab0",
    "tree_summer": "turning-seasons-summer-orchard-tree-bb06a0f0",
    "tree_autumn": "turning-seasons-autumn-orchard-tree-d7adbbe2",
    "tree_winter": "turning-seasons-winter-orchard-tree-3910bc71",
    "fir_snow": "turning-seasons-snowy-fir-d1545982",
    "pine_tall": "stylized-trees-and-rocks-kit-pine-columnar-55ce0610",
    "pine_wide": "stylized-trees-and-rocks-kit-pine-spreading-2b39aa69",
    "oak": "stylized-trees-and-rocks-kit-oak-mature-658d06b2",
    "birch": "stylized-trees-and-rocks-kit-birch-mature-7f9524d1",
    "boulder": "stylized-trees-and-rocks-kit-boulder-large-a97dd24d",
    "snowman": "turning-seasons-snowman-ed66bce3",
    "pumpkin": "turning-seasons-pumpkin-f49cf0ec",
    "tulips": "turning-seasons-tulip-clump-e6a56b00",
    # globos aerostáticos
    "balloon_red": "hot-air-balloon-festival-balloon-envelope-inflated-5e8c3c4d",
    "balloon_blue": "hot-air-balloon-festival-balloon-envelope-inflated-blu-ee8115fe",
    "balloon_sun": "hot-air-balloon-festival-balloon-envelope-inflated-sun-017faee0",
    "balloon_basket": "hot-air-balloon-festival-balloon-basket-two-person-69246438",
}


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "trevix-game-assets/1.0"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read()


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(RAW, exist_ok=True)
    meta = {}
    for name, slug in ASSETS.items():
        info = json.loads(get(f"https://3dassets.dev/api/v1/assets/{slug}"))["data"]
        data = get(info["cdnUrl"])
        dest = os.path.join(RAW if name.startswith("_") else OUT, name.lstrip("_") + ".glb")
        with open(dest, "wb") as f:
            f.write(data)
        meta[name] = {"slug": slug, "title": info["title"], "license": info["license"]["slug"], "size": info["stats"]["sizeMeters"], "anims": info["stats"]["animations"]}
        print(f"{name:16s} {len(data)//1024:5d} KB  {info['license']['slug']}  {info['stats']['sizeMeters']}  {info['title']}")
    with open(os.path.join(OUT, "CREDITS-3dassets.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    sys.exit(main())
