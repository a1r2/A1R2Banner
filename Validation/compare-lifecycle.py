#!/usr/bin/env python3
"""Compare identical public-API lifecycle fixtures across immutable revisions.
Usage: python3 Validation/compare-lifecycle.py OUTPUT_DIRECTORY
Run on macOS with Swift 6.2+. Output must be outside the checkout. Rendering
uses SwiftUI's real clock; requested and actual capture times are both recorded.
"""
import hashlib
import html
import io
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tarfile

root = Path(__file__).resolve().parents[1]
output = Path(sys.argv[1]).resolve()
if output == root or root in output.parents:
    raise SystemExit('Choose an output directory outside the checkout.')
output.mkdir(parents=True, exist_ok=True)
# Rendered animation clocks cannot be compared across display/system sleep.
# The OS releases this temporary assertion when this validation process exits.
power_guard = (subprocess.Popen(['caffeinate', '-d', '-i', '-w', str(os.getpid())])
               if shutil.which('caffeinate') else None)
fixture_name = 'Tests/A1R2BannerTests/PresentationLifecycleTests.swift'
fixture = (root / fixture_name).read_bytes()
fixture_hash = hashlib.sha256(fixture).hexdigest()
revisions = {'reference': 'd6807c26b335537fb2306f0d8114bbafcfad3aae',
             'published010': '29d68a5c40b424af0001537ed215c284c76ceecb',
             'published011': 'b6f5d27126a76dc48f6cba3196020f145927710b', 'candidate': None}
methods = ['testEarlyErrorSpringExit', 'testEarlyTopLeadingExit',
           'testExitAnimationSurvivesModelGrace', 'testOriginalErrorContentAtNativeAndExplicitScale',
           'testTimedErrorSpringExit', 'testTimedSpringTravelAcrossHost',
           'testTimedTopLeadingExit', 'testUnpileNewestMiddleOldest']
regressions010 = set(methods) - {'testEarlyErrorSpringExit', 'testEarlyTopLeadingExit',
                               'testOriginalErrorContentAtNativeAndExplicitScale'}

def hashes():
    return {str(p.relative_to(root)): hashlib.sha256(p.read_bytes()).hexdigest()
            for folder in ['Sources', 'Tests'] for p in sorted((root / folder).rglob('*.swift'))}

initial = hashes()
results = {'fixture_sha256': fixture_hash, 'candidate_sources': initial, 'revisions': {}}
for name, revision in revisions.items():
    if hashes() != initial:
        raise SystemExit('Sources changed: start a fresh comparison.')
    package = output / name
    if package.exists():
        raise SystemExit(f'Use a fresh output directory; {package} already exists.')
    package.mkdir()
    if revision:
        archive = subprocess.check_output(['git', '-C', str(root), 'archive', revision])
        with tarfile.open(fileobj=io.BytesIO(archive)) as archive_file:
            archive_file.extractall(package)
    else:
        shutil.copy2(root / 'Package.swift', package / 'Package.swift')
        shutil.copytree(root / 'Sources', package / 'Sources')
        (package / 'Tests/A1R2BannerTests').mkdir(parents=True)
    (package / fixture_name).write_bytes(fixture)
    environment = os.environ | {'A1R2_LIFECYCLE_OUTPUT': str(output / (name + '-frames')),
                                'NSUnbufferedIO': 'YES'}
    command = ['swift', 'test', '--package-path', str(package), '--scratch-path', str(output / (name + '-build')),
               '--filter', 'PresentationLifecycleTests']
    with (output / (name + '.log')).open('w') as log:
        run = subprocess.run(command, env=environment, stdout=log, stderr=subprocess.STDOUT, timeout=600)
    report = (output / (name + '.log')).read_text()
    statuses = dict(re.findall(r"Test Case '-\[A1R2BannerTests\.PresentationLifecycleTests (\w+)\]' (passed|failed)", report))
    failures = regressions010 if name == 'published010' else {'testUnpileNewestMiddleOldest'} if name == 'published011' else set()
    expected = {method: 'failed' if method in failures else 'passed' for method in methods}
    valid = statuses == expected and run.returncode == (1 if failures else 0) and hashes() == initial
    results['revisions'][name] = {'revision': revision, 'tests': statuses, 'expected': expected,
                                  'valid': valid, 'returncode': run.returncode, 'command': command}
    (output / 'results.json').write_text(json.dumps(results, indent=2) + '\n')
    print(f'{name}: expected matrix {"PASS" if valid else "FAIL"}', flush=True)

def frame_order(filename):
    for name in revisions:
        frame = output / (name + '-frames') / filename
        if frame.exists():
            data = json.loads(frame.read_text())
            return data['scenario'], data['time']
    return filename, 0

names = sorted({p.name for name in revisions for p in (output / (name + '-frames')).glob('*.json')}, key=frame_order)
rows = []
for filename in names:
    cells = []
    for name in revisions:
        frame = output / (name + '-frames') / filename
        if frame.exists():
            data = json.loads(frame.read_text())
            cells.append('<td><img loading="lazy" width="360" src="' + name + '-frames/' + html.escape(filename[:-5] + '.png') + '"><pre>' + html.escape(json.dumps(data, indent=2)) + '</pre></td>')
        else:
            cells.append('<td>missing sample</td>')
    rows.append('<tr><th>' + html.escape(filename) + '</th>' + ''.join(cells) + '</tr>')
(output / 'comparison.html').write_text('<!doctype html><meta charset="utf-8"><title>Lifecycle comparison</title><h1>Reference / 0.1.0 / 0.1.1 / candidate</h1><p>Actual SwiftUI runtime frames. Phase times are approximate; each JSON includes requested and actual elapsed time. See results.json for source hashes and expected results.</p><table>' + ''.join(rows) + '</table>')
if len(results['revisions']) != 4 or not all(r['valid'] for r in results['revisions'].values()):
    raise SystemExit('Unexpected comparison result. Inspect logs and frames.')
