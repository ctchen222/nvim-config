"""Format only what changed versus git HEAD, with the scpbackend tools.

stdin: buffer text. argv[1]: file path. stdout: formatted text.
A non-zero exit makes conform apply nothing.

Tools: autopep8 --select=E11 (indentation errors) -> isort --profile black -> black.
Lines unchanged since HEAD keep their committed formatting, so legacy files that were
never formatted stay as they are. An edit that changes only formatting (same AST up to
the order of consecutive imports, same comments) is restored to the HEAD text, so
reordered imports in a legacy file go back to their committed order. Files without a
HEAD version are formatted whole.
"""

import ast
import difflib
import io
import os
import subprocess
import sys
import tokenize


def run(cmd, text, cwd):
    proc = subprocess.run(cmd, input=text, capture_output=True, text=True, cwd=cwd)
    if proc.returncode != 0:
        sys.stderr.write(proc.stderr or f"{cmd[0]} failed\n")
        sys.exit(1)
    return proc.stdout


def head_version(path):
    folder = os.path.dirname(os.path.abspath(path))
    top = subprocess.run(
        ["git", "-C", folder, "rev-parse", "--show-toplevel"],
        capture_output=True, text=True,
    )
    if top.returncode != 0:
        return None, folder
    root = top.stdout.strip()
    rel = os.path.relpath(os.path.abspath(path), root)
    show = subprocess.run(
        ["git", "-C", root, "show", f"HEAD:{rel}"], capture_output=True, text=True
    )
    if show.returncode != 0:
        return None, root
    return show.stdout.replace("\r\n", "\n"), root


def changed_ranges(base, text):
    """1-based inclusive line ranges of `text` that differ from `base`."""
    new = text.splitlines()
    ranges = []
    matcher = difflib.SequenceMatcher(None, base.splitlines(), new, autojunk=False)
    for tag, _, _, j1, j2 in matcher.get_opcodes():
        if tag == "equal" or not new:
            continue
        if j1 == j2:  # pure deletion: the neighbours may need reformatting
            start, end = max(1, j1), min(len(new), j1 + 1)
        else:
            start, end = j1 + 1, j2
        if ranges and start <= ranges[-1][1] + 1:
            ranges[-1] = (ranges[-1][0], max(ranges[-1][1], end))
        else:
            ranges.append((start, end))
    return ranges


def shape(text):
    """What a formatter may not change: the AST plus every comment's text."""
    comments = [
        tok.string.strip()
        for tok in tokenize.generate_tokens(io.StringIO(text).readline)
        if tok.type == tokenize.COMMENT
    ]
    tree = ast.parse(text)
    for stmts, start, end in import_runs(tree):  # import order is isort's job
        for node in stmts[start:end]:
            if isinstance(node, ast.ImportFrom):
                node.names.sort(key=lambda a: (a.name, a.asname or ""))
        stmts[start:end] = sorted(stmts[start:end], key=ast.dump)
    return ast.dump(tree), comments


def import_runs(tree):
    """(stmts, start, end) for each run of 2+ consecutive imports in any statement list."""
    runs = []
    for node in ast.walk(tree):
        for field in ("body", "orelse", "finalbody"):
            stmts = getattr(node, field, None)
            if not isinstance(stmts, list):
                continue
            start = None
            for k, stmt in enumerate(stmts + [None]):
                is_import = isinstance(stmt, (ast.Import, ast.ImportFrom))
                if is_import and start is None:
                    start = k
                elif not is_import and start is not None:
                    if k - start > 1:
                        runs.append((stmts, start, k))
                    start = None
    return runs


def import_regions(text):
    """1-based inclusive line spans of each run of consecutive imports."""
    return [
        (stmts[start].lineno, stmts[end - 1].end_lineno)
        for stmts, start, end in import_runs(ast.parse(text))
    ]


def keep_committed_formatting(base, text):
    """Swap hunks back to their HEAD text when that leaves the code and comments
    identical, so formatting-only edits (including import reordering) restore the
    committed lines exactly. Hunks inside one import run are tried together, since
    moving an import shows up as a deletion plus an insertion."""
    try:
        target = shape(text)
        regions = import_regions(text)
    except (SyntaxError, tokenize.TokenError):
        return text
    base_lines = base.splitlines(keepends=True)
    lines = text.splitlines(keepends=True)
    matcher = difflib.SequenceMatcher(None, base_lines, lines, autojunk=False)
    hunks = [op[1:] for op in matcher.get_opcodes() if op[0] != "equal"]

    def region_of(j1, j2):
        lo, hi = (j1, j1 + 1) if j1 == j2 else (j1 + 1, j2)
        return next((r for r in regions if lo <= r[1] and hi >= r[0]), None)

    groups = []  # [i1, i2, j1, j2] spans, hunks merged when they share an import run
    last_region = None
    for i1, i2, j1, j2 in hunks:
        region = region_of(j1, j2)
        if groups and region is not None and region == last_region:
            groups[-1][1], groups[-1][3] = i2, j2
        else:
            groups.append([i1, i2, j1, j2])
        last_region = region

    for i1, i2, j1, j2 in reversed(groups):
        candidate = lines[:j1] + base_lines[i1:i2] + lines[j2:]
        try:
            if shape("".join(candidate)) == target:
                lines = candidate
        except (SyntaxError, tokenize.TokenError):
            pass
    return "".join(lines)


def parses(text, path):
    try:
        compile(text, path, "exec", dont_inherit=True)
    except SyntaxError:
        return False
    return True


def isort_clean(text, path, cwd):
    proc = subprocess.run(
        ["isort", "--profile", "black", "--check-only", "--filename", path, "-"],
        input=text, capture_output=True, text=True, cwd=cwd,
    )
    return proc.returncode == 0


def main():
    path = sys.argv[1]
    text = sys.stdin.read()
    base, cwd = head_version(path)
    isort = ["isort", "--profile", "black", "--filename", path, "-"]
    black = ["black", "--quiet", "--stdin-filename", path]

    if base is None:
        text = run(["autopep8", "--select=E11", "-"], text, cwd)
        text = run(isort, text, cwd)
        sys.stdout.write(run(black + ["-"], text, cwd))
        return

    # autopep8 only repairs indentation syntax errors; one call per edited range is slow,
    # so skip it when the buffer already parses
    if not parses(text, path):
        for start, end in changed_ranges(base, text):
            text = run(
                ["autopep8", "--select=E11", "--line-range", str(start), str(end), "-"],
                text, cwd,
            )
    if isort_clean(base, path, cwd):
        text = run(isort, text, cwd)
    ranges = changed_ranges(base, text)
    if ranges:
        text = run(black + [f"--line-ranges={s}-{e}" for s, e in ranges] + ["-"], text, cwd)
    sys.stdout.write(keep_committed_formatting(base, text))


main()
