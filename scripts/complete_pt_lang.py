#!/usr/bin/env python3
"""Build app/Lang/pt/*.php using mobile l10n + Bing EN→pt-BR for gaps. Caches translations."""
from __future__ import annotations

import json
import os
import re
import glob
import sys
import time

import translators as ts

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MOBILE_L10N = os.path.join(ROOT, "mobile", "lib", "l10n")
EN_DIR = os.path.join(ROOT, "app", "Lang", "en")
PT_DIR = os.path.join(ROOT, "app", "Lang", "pt")
CACHE_PATH = os.path.join(ROOT, "scripts", "pt_bing_cache.json")

KEY_VAL_RE = re.compile(
    r"'((?:\\'|[^'])*)'\s*=>\s*(?:\n\s*)?'((?:\\'|[^'])*)'",
    re.MULTILINE,
)
DART_PAIR_RE = re.compile(r"'((?:\\'|[^'])*)'\s*:\s*'((?:\\'|[^'])*)'")
PLACEHOLDER_RE = re.compile(r"\{[^}]+\}")


def unescape(s: str) -> str:
    return s.replace("\\'", "'")


def escape_php(s: str) -> str:
    return s.replace("\\", "\\\\").replace("'", "\\'")


def load_mobile_pt() -> dict[str, str]:
    pt: dict[str, str] = {}
    for path in sorted(glob.glob(os.path.join(MOBILE_L10N, "pt_p*.dart"))):
        text = open(path, encoding="utf-8").read()
        for m in DART_PAIR_RE.finditer(text):
            pt[unescape(m.group(1))] = unescape(m.group(2))
    return pt


def load_cache() -> dict[str, str]:
    if os.path.isfile(CACHE_PATH):
        return json.load(open(CACHE_PATH, encoding="utf-8"))
    return {}


def save_cache(cache: dict[str, str]) -> None:
    json.dump(cache, open(CACHE_PATH, "w", encoding="utf-8"), ensure_ascii=False, indent=0)


def protect_placeholders(text: str) -> tuple[str, list[str]]:
    tokens: list[str] = []

    def repl(m: re.Match[str]) -> str:
        tokens.append(m.group(0))
        return f"__PH{len(tokens) - 1}__"

    return PLACEHOLDER_RE.sub(repl, text), tokens


def restore_placeholders(text: str, tokens: list[str]) -> str:
    for i, tok in enumerate(tokens):
        text = text.replace(f"__PH{i}__", tok)
    return text


def bing_en_to_pt(en_text: str, cache: dict[str, str]) -> str:
    if en_text in cache:
        return cache[en_text]
    if not en_text.strip():
        cache[en_text] = en_text
        return en_text
    protected, tokens = protect_placeholders(en_text)
    for attempt in range(5):
        try:
            time.sleep(0.35)
            out = ts.translate_text(
                protected,
                translator="bing",
                from_language="en",
                to_language="pt",
            )
            if isinstance(out, list):
                out = out[0]
            out = restore_placeholders(str(out), tokens)
            cache[en_text] = out
            return out
        except Exception as e:
            print(f"  translate retry {attempt + 1}: {e}", file=sys.stderr)
            time.sleep(2 + attempt)
    raise RuntimeError(f"Failed to translate: {en_text[:80]!r}")


def header_comment(en_path: str) -> str:
    en_text = open(en_path, encoding="utf-8").read()
    m = re.search(r"/\*(.*?)\*/", en_text, re.DOTALL)
    if m:
        comment = m.group(1).strip()
        comment = re.sub(
            r"Traducciones al inglés[^:]*:",
            "Traduções para português (Brasil):",
            comment,
        )
        if "português" not in comment.lower():
            comment = (
                "Traduções para português (Brasil). "
                "Chave: o texto em espanhol tal como aparece em t()."
            )
        return f"/* {comment} */"
    return "/* Traduções para português (Brasil). Chave: o texto em espanhol tal como aparece em t(). */"


def main() -> int:
    mobile_pt = load_mobile_pt()
    cache = load_cache()
    os.makedirs(PT_DIR, exist_ok=True)

    total = 0
    from_mobile = 0
    from_cache = 0
    from_bing = 0

    for en_path in sorted(glob.glob(os.path.join(EN_DIR, "*.php"))):
        basename = os.path.basename(en_path)
        pairs = [(unescape(k), unescape(v)) for k, v in KEY_VAL_RE.findall(open(en_path, encoding="utf-8").read())]
        lines = ["<?php", "declare(strict_types=1);", "", header_comment(en_path), "return ["]
        print(f"Processing {basename} ({len(pairs)} keys)...", flush=True)

        for key, en_val in pairs:
            total += 1
            if key in mobile_pt:
                val = mobile_pt[key]
                from_mobile += 1
            elif en_val in cache:
                val = cache[en_val]
                from_cache += 1
            else:
                val = bing_en_to_pt(en_val, cache)
                from_bing += 1
                if from_bing % 25 == 0:
                    save_cache(cache)
                    print(f"  ... bing {from_bing}, cache size {len(cache)}", flush=True)

            lines.append(f"    '{escape_php(key)}' => '{escape_php(val)}',")

        lines.append("];")
        lines.append("")
        out = os.path.join(PT_DIR, basename)
        open(out, "w", encoding="utf-8", newline="\n").write("\n".join(lines))

    save_cache(cache)
    miss_file = os.path.join(PT_DIR, "_MISSING_KEYS.txt")
    if os.path.isfile(miss_file):
        os.remove(miss_file)

    print(f"Done. Keys: {total}")
    print(f"  mobile: {from_mobile}, cache: {from_cache}, bing: {from_bing}")
    return 0


if __name__ == "__main__":
    sys.exit(main())