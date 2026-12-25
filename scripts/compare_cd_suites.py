"""Compare expanded Flutter output against the unmodified v5.6.0 rerun."""
from pathlib import Path
import re
import subprocess
import sys

root = Path('specs/windows-cd')
known = set((root / 'upstream-failures.txt').read_text().splitlines())
suites = (root / 'upstream-suites.txt').read_text().splitlines()
result = subprocess.run(['flutter', 'test', '--reporter', 'expanded', *suites],
                        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
print(result.stdout)
failed = set(re.findall(r'/test/([^\n]+) \[E\]$', result.stdout, re.M))
# These four pre-existing Material reference mismatches touch Home. Require
# the same measured layout as the clean tag if a reference still fails.
for label, digest in {
    'a phone': '072243d61799706031543eb40474fc469b789f37',
    'a landscape phone': 'a4d9df9bd358ebef477eaa6c4e1728914ad2ebb0',
    'a portrait tablet': 'b723e6560f2265d1d7d18d4dc6076994d68e7568',
    'a narrow desktop window': '848eeb4df89609c7dfb247f1c33114ad5f42ea7f',
}.items():
    name = f'home_search_narrow_layout_test.dart: Search results on {label} Material paint the base layout'
    if name in failed and f"Actual: '{digest}'" not in result.stdout:
        sys.exit(f'Unexpected Home layout: {label}')
for name in sorted(failed):
    print('Reproduced upstream failure' if name in known else 'NEW FAILURE', name)
if result.returncode:
    summary = re.search(r'\+(\d+) -(\d+): Some tests failed', result.stdout)
    if not summary or int(summary[2]) != len(failed) or int(summary[1]) < 262:
        sys.exit('Incomplete comparison run')
    if failed - known:
        sys.exit('Unexpected failure in comparison suite')
print(f'{len(failed)} previously failing tests remain. See upstream-failures.txt.')
