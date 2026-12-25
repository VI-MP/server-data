#!/usr/bin/env python3
"""Report executable coverage; a catalog row or manual guide is not an adapter.

This deliberately checks *declared adapter coverage*, not real game evidence.
Use --require-complete before changing the draft PR to ready. A separate live
run with the appropriate actor/observer evidence is still required.
"""
import argparse
import json
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / 'resources/vimp-qa-inspector/html'
AUTO = {'local', 'headless', 'lab'}


def audit(catalog, coverage):
    ids = [case['id'] for case in catalog]
    if len(ids) != len(set(ids)) or set(ids) != set(coverage):
        raise ValueError('Catalog/coverage IDs differ or repeat')
    groups = {}
    results = {}
    for case in catalog:
        modes = coverage[case['id']]
        if not isinstance(modes, list):
            raise ValueError('Invalid route list for ' + case['id'])
        executable = []
        for mode in modes:
            if (not isinstance(mode, dict) or mode.get('mode') not in AUTO | {'guided'}
                    or type(mode.get('partial')) is not bool or not isinstance(mode.get('runner'), str)
                    or not mode['runner'].strip()):
                raise ValueError('Invalid route for ' + case['id'])
            if mode['mode'] in AUTO:
                executable.append(mode)
        status = ('complete_declared' if any(not m['partial'] for m in executable)
                  else 'partial' if executable else 'missing')
        results[case['id']] = status
        groups.setdefault(case['group'], Counter())[status] += 1
    counts = {key: sum(x == key for x in results.values()) for key in ('complete_declared', 'partial', 'missing')}
    return {'catalogued': len(ids), 'counts': counts,
            'by_group': {k: dict(v) for k, v in groups.items()},
            'missing': [i for i, s in results.items() if s == 'missing'],
            'partial': [i for i, s in results.items() if s == 'partial'],
            'evidence': 'Declared adapter inventory only. Real-game execution/visual/network certification is separate.'}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--require-complete', action='store_true', help='Fail until all cases have a complete declared execution adapter.')
    args = p.parse_args()
    with (ROOT / 'catalog.json').open(encoding='utf-8') as f:
        catalog = json.load(f)
    with (ROOT / 'coverage.json').open(encoding='utf-8') as f:
        coverage = json.load(f)
    result = audit(catalog, coverage)
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return 2 if args.require_complete and (result['counts']['missing'] or result['counts']['partial']) else 0


if __name__ == '__main__':
    raise SystemExit(main())
