#!/usr/bin/env python3
# SPDX-License-Identifier: CC-BY-NC-SA-4.0
"""Compare one measurement log of a reproduction run with the recorded log of the baseline.

The two are equal when, after masking what legitimately differs between runs (run-time keys: every long hash, chain identifier, timestamp and path;
numbers are NOT masked, so every count, PASS tally and HTTP code is compared), the multiset of lines is the same. The order is not compared (the offline package lists are hash sorted).
Every verdict word, code and exit line has to be present the same number of times. The "=== " header of a step (it names the run) is skipped.

Usage: compare.py EXPECTED.log ACTUAL.log     exit 0 equal, 1 different, 2 usage
"""
import re
import sys
from collections import Counter

MASKS = [
    (re.compile(r"/run/user/\d+/cic-demo\S*"), "<RT>"),
    (re.compile(r"/tmp/\S+"), "<TMP>"),
    (re.compile(r"sha256:[0-9a-f]{8,}"), "sha256:<H>"),
    (re.compile(r"\b[0-9a-f]{12,}\b"), "<H>"),
    (re.compile(r"\b20\d\d-\d\d-\d\dT[0-9:.]+Z?"), "<T>"),
]


def norm(line: str) -> str:
    for rx, rep in MASKS:
        line = rx.sub(rep, line)
    return line.strip()


def lines(path: str) -> Counter:
    with open(path, errors="replace") as f:
        return Counter(norm(x) for x in f if x.strip() and not x.startswith("=== "))


def main(argv):
    if len(argv) != 3:
        print(__doc__)
        return 2
    a, b = lines(argv[1]), lines(argv[2])
    only_a, only_b = a - b, b - a
    if not only_a and not only_b:
        print("EQUAL (%d distinct normalised lines)" % len(a))
        return 0
    print("DIFFERENT")
    for k, n in sorted(only_a.items())[:20]:
        print("  recorded only x%d: %s" % (n, k[:200]))
    for k, n in sorted(only_b.items())[:20]:
        print("  this run only x%d: %s" % (n, k[:200]))
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
