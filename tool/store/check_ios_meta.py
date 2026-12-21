#!/usr/bin/env python3
"""Checks the App Store texts of every language in fastlane/metadata/ios:
name and subtitle <= 30 characters, keywords <= 100, promotional text <= 170;
keywords separated by commas alone, at least 3 characters each, none twice and
none that the page's own name or subtitle already has (Apple counts those).
English (U.K.) is a copy of English (U.S.) with its own keywords; every other
text must be equal. Why: docs/growth/appstore-search-2026-12.md."""
import re, sys
from pathlib import Path

META = Path(__file__).resolve().parents[2] / 'fastlane' / 'metadata' / 'ios'
COPIES = {'en-GB': ('en-US', {'keywords.txt'})}


def problems(page):
    def text(name):
        return (page / name).read_text(encoding='utf-8').strip()
    name, subtitle, keywords, promo = (text(f + '.txt') for f in ('name', 'subtitle', 'keywords', 'promotional_text'))
    words = keywords.split(',')
    shown = {w.lower() for w in re.findall(r'\w+', f'{name} {subtitle}')}
    print(f'{page.name:6} subtitle {len(subtitle):2}/30  keywords {len(keywords):3}/100  promo {len(promo):3}/170')
    for what, n, most in (('name', len(name), 30), ('subtitle', len(subtitle), 30),
                          ('keywords', len(keywords), 100), ('promotional text', len(promo), 170)):
        if n > most:
            yield f'{what}: {n} characters, {most} at most'
    if re.search(r'\s', keywords):
        yield 'keywords: a space'
    for w in sorted(set(words)):
        if len(w) < 3:
            yield f'keywords: "{w}" is shorter than 3 characters'
        if words.count(w) > 1:
            yield f'keywords: "{w}" is there twice'
        if w.lower() in shown:
            yield f'keywords: "{w}" is already in the name or subtitle'
    if page.name in COPIES:
        source, own = COPIES[page.name]
        files = {f.name for d in (page, META / source) for f in d.iterdir()} - own
        for f in sorted(files):
            a, b = page / f, META / source / f
            if not (a.exists() and b.exists() and a.read_bytes() == b.read_bytes()):
                yield f'{f} differs from {source}'


bad = 0
for page in sorted(p for p in META.iterdir() if (p / 'keywords.txt').exists()):
    for problem in problems(page):
        bad += 1
        print(f'       {problem}')
# What's New and the review notes: Apple takes 4,000 characters at most.
for f in sorted(META.glob('*/release_notes.txt')) + [META / 'review_information' / 'notes.txt']:
    n = len(f.read_text(encoding='utf-8').strip())
    if n > 4000:
        bad += 1
        print(f'       {f.parent.name}/{f.name}: {n} characters, 4000 at most')
sys.exit(1 if bad else 0)
