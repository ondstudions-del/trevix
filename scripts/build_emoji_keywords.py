"""Genera mobile/assets/emoji/keywords.json para el buscador del teclado de emojis.

Toma los nombres y palabras clave de CLDR (es, en, pt) para cada emoji del catálogo TREVIX.
Uso: python scripts/build_emoji_keywords.py <carpeta con annotations-{es,en,pt}.json y annotationsDerived-*.json>
(cldr-json: cldr-annotations-full y cldr-annotations-derived-full).
"""
import json
import sys
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / 'mobile' / 'assets' / 'emoji' / 'catalog.json'
OUT = ROOT / 'mobile' / 'assets' / 'emoji' / 'keywords.json'

# Palabras de chat que CLDR no trae.
EXTRA = {
    '😂': 'jaja jajaja jsjs xd risa llorar de risa',
    '🤣': 'jaja jajaja jsjs xd risa carcajada',
    '😆': 'xd jaja',
    '😍': 'enamorado me encanta amor',
    '🥰': 'enamorado amor cariño',
    '😘': 'beso besito muack',
    '❤️': 'amor te amo te quiero corazon',
    '💜': 'amor morado trevix',
    '🙏': 'gracias por favor amen bendiciones',
    '👍': 'ok listo dale bien',
    '😭': 'llorar triste llanto',
    '🔥': 'fuego genial brutal',
    '💯': 'cien perfecto',
    '🥳': 'fiesta cumple cumpleaños celebrar',
    '🎂': 'cumple cumpleaños',
    '😴': 'sueño dormir',
    '🤔': 'pensar pensando hmm',
    '😎': 'genial cool',
    '🤡': 'payaso',
    '💀': 'muerto de risa',
}


def norm(s: str) -> str:
    s = unicodedata.normalize('NFD', s.lower())
    return ''.join(c for c in s if unicodedata.category(c) != 'Mn')


def key(emoji: str) -> str:
    return '-'.join(f'{ord(c):x}' for c in emoji if ord(c) != 0xFE0F)


def main(src: Path) -> None:
    words: dict[str, list[str]] = {}
    for lang in ('es', 'en', 'pt'):
        for kind in ('annotations', 'annotationsDerived'):
            data = json.loads((src / f'{kind}-{lang}.json').read_text(encoding='utf8'))[kind]['annotations']
            for emoji, entry in data.items():
                bag = words.setdefault(key(emoji), [])
                for w in [*entry.get('tts', []), *entry.get('default', [])]:
                    bag.append(norm(w).replace(':', ' '))
    for emoji, extra in EXTRA.items():
        words.setdefault(key(emoji), []).insert(0, norm(extra))

    catalog = json.loads(CATALOG.read_text(encoding='utf8'))
    out: dict[str, str] = {}
    for cat in catalog['categories']:
        if cat['id'] == 'tones':
            continue
        for emoji in catalog['data'][cat['id']]['e']:
            k = key(emoji)
            bag = words.get(k)
            if not bag:
                continue
            seen: list[str] = []
            for w in bag:
                if w and w not in seen:
                    seen.append(w)
            out[k] = ' '.join(seen)
    OUT.write_text(json.dumps(out, ensure_ascii=False, separators=(',', ':')), encoding='utf8')
    print(f'{len(out)} emojis con palabras clave -> {OUT} ({OUT.stat().st_size // 1024} KB)')


if __name__ == '__main__':
    main(Path(sys.argv[1]))
