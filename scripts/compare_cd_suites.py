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
for name in sorted(failed):
    print('Reproduced upstream failure' if name in known else 'NEW FAILURE', name)
if result.returncode:
    summary = re.search(r'\+(\d+) -(\d+): Some tests failed', result.stdout)
    if not summary or int(summary[2]) != len(failed) or int(summary[1]) < 262:
        sys.exit('Incomplete comparison run')
    if failed - known:
        sys.exit('Unexpected failure in comparison suite')
print(f'{len(failed)} previously failing tests remain. See upstream-failures.txt.')
