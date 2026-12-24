#!/usr/bin/env python3
"""Fail if a sync merge replaced a fork-changed file with upstream's copy (FORK RULE in AGENTS.md).

Every listed file must be reviewed: restore the fork lines, or confirm upstream superseded them.

usage: check_fork_merge.py FORK_BEFORE UPSTREAM [RESULT=HEAD]
"""
import subprocess
import sys


def git(*args):
    return subprocess.run(["git", *args], check=True, capture_output=True, text=True, encoding="utf-8").stdout


def blobs(rev):
    return {path: meta.split()[2] for meta, path in
            (e.split("\t", 1) for e in git("ls-tree", "-r", "-z", rev).split("\0") if e)}


fork, up = sys.argv[1], sys.argv[2]
base = git("merge-base", fork, up).strip()
result = sys.argv[3] if len(sys.argv) > 3 else "HEAD"
b, f, u, r = map(blobs, (base, fork, up, result))
def lines(rev, path):
    r = subprocess.run(["git", "show", f"{rev}:{path}"], capture_output=True, text=True, encoding="utf-8", errors="replace")
    return [line.strip() for line in r.stdout.splitlines()]


def dropped(path):
    """Fork-added lines (over 12 characters) that the result no longer has."""
    have, old = set(lines(result, path)), set(lines(base, path))
    return sum(1 for line in lines(fork, path) if len(line) > 12 and line not in old and line not in have)


# the fork changed it, the result is upstream's copy (or gone), and fork lines are missing
lost = {p: n for p in sorted(f) if f[p] != b.get(p) and f[p] != u.get(p) and r.get(p) == u.get(p) and (n := dropped(p))}
for p, n in lost.items():
    print(f"{p}: {n} fork line(s) gone")
print(f"{len(lost)} fork-changed file(s) to review (upstream's copy or deleted)")
sys.exit(1 if lost else 0)
