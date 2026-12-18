#!/usr/bin/env python3
"""Our place in App Store search, per store and search term.

  tool/store/ios_rank.py de:zigbee "gb:zigbee bulb"          print the places
  tool/store/ios_rank.py --again docs/growth/ios-rank-2026-12-15.csv > new.csv
                                                             measure the same
                                                             list again; what
                                                             changed goes to
                                                             the terminal

It uses Apple's public iTunes Search API, which allows about 20 calls a minute:
the 574 pairs of the December list take about half an hour. The API gives the
first 200 apps at most ("-" means not among them), and its order isn't exactly
what a phone shows: compare it with itself, before and after a change.
"""
import csv, json, sys, time, urllib.error, urllib.parse, urllib.request

APP = 6829857829
PAUSE = 3.2


def place(store, term):
    q = urllib.parse.urlencode({'term': term, 'entity': 'software', 'country': store, 'limit': 200})
    req = urllib.request.Request('https://itunes.apple.com/search?' + q, headers={'User-Agent': 'Mozilla/5.0'})
    for attempt in range(4):
        time.sleep(PAUSE if attempt == 0 else 30 * attempt)
        try:
            with urllib.request.urlopen(req, timeout=40) as r:
                ids = [x['trackId'] for x in json.load(r)['results']]
            return (str(ids.index(APP) + 1) if APP in ids else '-'), len(ids)
        except (urllib.error.URLError, TimeoutError, ValueError) as e:
            print(f'{store} {term}: {e}, trying again', file=sys.stderr)
    return '?', 0


def main(argv):
    before = {}
    if argv[:1] == ['--again'] and len(argv) == 2:
        with open(argv[1], encoding='utf-8', newline='') as f:
            for row in csv.DictReader(f):
                before[row['store'], row['term']] = row['place']
        pairs = list(before)
    elif argv and not argv[0].startswith('-') and all(':' in a for a in argv):
        pairs = [tuple(a.split(':', 1)) for a in argv]
    else:
        sys.exit(__doc__)
    day = time.strftime('%Y-%m-%d')
    out = csv.writer(sys.stdout, lineterminator='\n')
    out.writerow(['date', 'store', 'term', 'place', 'results'])
    for store, term in pairs:
        pos, n = place(store, term)
        out.writerow([day, store, term, pos, n])
        sys.stdout.flush()
        was = before.get((store, term))
        if was is not None and was != pos:
            print(f'{store} "{term}": {was} -> {pos} of {n}', file=sys.stderr)


if __name__ == '__main__':
    main(sys.argv[1:])
