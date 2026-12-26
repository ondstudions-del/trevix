#!/usr/bin/env python3
"""Faster pt lang build: dedupe EN strings, parallel Bing, preserve cache."""
from __future__ import annotations

import json
import os
import re
import glob
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed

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
WORKERS = 8


def unescape(s: str) -> str:
    return s.replace("\\'", "'")


def escape_php(s: str) -> str:
    return s.replace("\\", "\\\\").replace("'", "\\'")


def load_mobile_pt() -> dict[str, str]:
    pt: dict[str, str] = {}
    for path in sorted(glob.glob(os.path.join(MOBILE_L10N, "pt_p*.dart"))):
        for m in DART_PAIR_RE.finditer(open(path, encoding="utf-8").read()):
            pt[unescape(m.group(1))] = unescape(m.group(2))
    return pt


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


def translate_one(en_text: str) -> tuple[str, str]:
    if not en_text.strip():
        return en_text, en_text
    protected, tokens = protect_placeholders(en_text)
    for attempt in range(4):
        try:
            time.sleep(0.15 * (attempt + 1))
            out = ts.translate_text(
                protected,
                translator="bing",
                from_language="en",
                to_language="pt",
            )
            if isinstance(out, list):
                out = out[0]
            return en_text, restore_placeholders(str(out), tokens)
        except Exception:
            time.sleep(1.5 + attempt)
    raise RuntimeError(en_text[:60])


def header_comment(en_path: str) -> str:
    en_text = open(en_path, encoding="utf-8").read()
    m = re.search(r"/\*(.*?)\*/", en_text, re.DOTALL)
    if m:
        comment = re.sub(
            r"Traducciones al inglés[^:]*:",
            "Traduções para português (Brasil):",
            m.group(1).strip(),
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
    cache: dict[str, str] = {}
    if os.path.isfile(CACHE_PATH):
        cache = json.load(open(CACHE_PATH, encoding="utf-8"))

    all_pairs: list[tuple[str, str, str]] = []  # basename, key, en_val
    need_translate: set[str] = set()

    for en_path in sorted(glob.glob(os.path.join(EN_DIR, "*.php"))):
        basename = os.path.basename(en_path)
        for k, v in KEY_VAL_RE.findall(open(en_path, encoding="utf-8").read()):
            key, en_val = unescape(k), unescape(v)
            all_pairs.append((basename, key, en_val))
            if key not in mobile_pt and en_val not in cache:
                need_translate.add(en_val)

    print(f"Need Bing: {len(need_translate)} unique strings ({WORKERS} workers)", flush=True)

    done = 0
    with ThreadPoolExecutor(max_workers=WORKERS) as ex:
        futures = {ex.submit(translate_one, t): t for t in sorted(need_translate)}
        for fut in as_completed(futures):
            en_text, pt_text = fut.result()
            cache[en_text] = pt_text
            done += 1
            if done % 100 == 0:
                json.dump(cache, open(CACHE_PATH, "w", encoding="utf-8"), ensure_ascii=False)
                print(f"  translated {done}/{len(need_translate)}", flush=True)

    json.dump(cache, open(CACHE_PATH, "w", encoding="utf-8"), ensure_ascii=False, indent=0)

    os.makedirs(PT_DIR, exist_ok=True)
    by_file: dict[str, list[tuple[str, str]]] = {}
    for basename, key, en_val in all_pairs:
        by_file.setdefault(basename, []).append((key, en_val))

    for basename in sorted(by_file.keys()):
        en_path = os.path.join(EN_DIR, basename)
        lines = ["<?php", "declare(strict_types=1);", "", header_comment(en_path), "return ["]
        for key, en_val in by_file[basename]:
            if key in mobile_pt:
                val = mobile_pt[key]
            else:
                val = cache.get(en_val, en_val)
            lines.append(f"    '{escape_php(key)}' => '{escape_php(val)}',")
        lines.append("];")
        lines.append("")
        open(os.path.join(PT_DIR, basename), "w", encoding="utf-8", newline="\n").write("\n".join(lines))
        print(f"Wrote {basename}", flush=True)

    miss = os.path.join(PT_DIR, "_MISSING_KEYS.txt")
    if os.path.isfile(miss):
        os.remove(miss)

    print("Done.", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())