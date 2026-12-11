#!/usr/bin/env python3
"""Markdown lint for staged files (size and frontmatter), with an opt-in blocking mode.

Called from git/hooks/pre-commit (report and log) and git/hooks/commit-msg (`--commit-msg FILE`:
block, or log a Doc-Lint-Override; `--log-skip`: log a commit that skipped the hooks). Without a configured block start date nothing ever blocks;
internal errors never block either. The only deliberate block is exit code EXIT_BLOCKED.
`--all` (used by bin/*/doc-lint) lints every Markdown file in the working tree instead:
it prints every finding to stdout, writes no log, never blocks, reports internal errors, and exits 1
on a .doc-lint.toml error (e.g. a removed key).
Spec: docs/specification.md#doc-lint
"""

from __future__ import annotations

import importlib.util
import math
import os
import re
import subprocess
import sys
from dataclasses import dataclass
from datetime import date, datetime
from pathlib import Path

MAX_SHOWN = 10
SKIP_CHECK = "skip-policy-check"  # log check name of a commit that skipped the hooks
OVERRIDE_RE = re.compile(r"^Doc-Lint-Override:[ \t]*(\S.*)$", re.MULTILINE)

# --- Block schedule (the only place these constants live; see docs/specification.md#doc-lint) ---
# block line(t) = 1 + (START_RATIO - 1) * exp(-t / TAU_DAYS) for t < PERIOD_DAYS, then 1.0.
# t is the number of days since the block start date. A file blocks when its size ratio
# r = max(lines / 200, tokens / limit) exceeds the line.
BLOCK_START_RATIO = 3.0
BLOCK_TAU_DAYS = 28
BLOCK_PERIOD_DAYS = 90
NEAR_FRACTION = 0.75  # warn "close to the block line" from this share of the line
EXIT_BLOCKED = 10  # exit code of `--commit-msg` when the commit must be stopped
# Frontmatter statuses (measure-doc-size.description_status) that block: no usable description.
BLOCKING_FRONTMATTER = {"no-frontmatter", "no-description", "empty-description"}


def block_line(t_days: int) -> float:
    if t_days >= BLOCK_PERIOD_DAYS:
        return 1.0
    return 1.0 + (BLOCK_START_RATIO - 1.0) * math.exp(-t_days / BLOCK_TAU_DAYS)


# --- Settings: block start date (global, not per repository) ---


@dataclass
class Schedule:
    start: date | None  # None: blocking not configured (warn only)
    today: date
    error: str | None = None

    @property
    def t(self) -> int:
        return (self.today - self.start).days if self.start else 0

    @property
    def active(self) -> bool:
        return self.start is not None and self.today >= self.start

    @property
    def line(self) -> float | None:
        return block_line(self.t) if self.active else None


def settings_path() -> Path:
    """Global settings file. DOC_LINT_CONFIG wins (used alone, for tests); else the machine-local
    ~/.config/doc-lint/config.toml if present; else the shared default tracked in dotfiles
    (git/doc-lint.toml), so a `git pull` of dotfiles reaches every machine."""
    env = os.environ.get("DOC_LINT_CONFIG")
    if env:
        return Path(env)
    local = Path.home() / ".config/doc-lint/config.toml"
    if local.is_file():
        return local
    return Path(__file__).resolve().parent.parent / "git/doc-lint.toml"


def parse_date(value: object) -> date | None:
    if isinstance(value, datetime):
        return value.date()
    if isinstance(value, date):
        return value
    if isinstance(value, str):
        try:
            return date.fromisoformat(value.strip()[:10])
        except ValueError:
            return None
    return None


def load_schedule() -> Schedule:
    """block_start: env DOC_LINT_BLOCK_START, else `block_start` in settings_path() (TOML).

    DOC_LINT_NOW (ISO date) replaces today's date (for tests). Unset or invalid: warn only.
    """
    today = parse_date(os.environ.get("DOC_LINT_NOW")) or date.today()
    raw: object = os.environ.get("DOC_LINT_BLOCK_START") or None
    source = "DOC_LINT_BLOCK_START"
    if raw is None:
        f = settings_path()
        if f.is_file():
            try:
                import tomllib

                raw = tomllib.loads(f.read_text(encoding="utf-8")).get("block_start")
                source = f"block_start in {f}"
            except Exception:  # noqa: BLE001 - a broken settings file must never break a commit
                return Schedule(None, today, f"cannot read {f} (blocking disabled)")
    if raw is None:
        return Schedule(None, today)
    start = parse_date(raw)
    if start is None:
        return Schedule(None, today, f"invalid {source}: {raw!r} (blocking disabled)")
    return Schedule(start, today)


# --- Git / files ---


def load_lib():
    path = Path(__file__).resolve().parent / "measure-doc-size.py"
    spec = importlib.util.spec_from_file_location("measure_doc_size", path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def git(*args: str, cwd: str | None = None) -> bytes:
    return subprocess.run(["git", *args], cwd=cwd, capture_output=True, check=True).stdout


def repo_name(top: str) -> str:
    common = Path(git("rev-parse", "--path-format=absolute", "--git-common-dir", cwd=top).decode().strip())
    return common.parent.name if common.name == ".git" else common.name


def merge_in_progress(top: str) -> bool:
    return subprocess.run(
        ["git", "rev-parse", "-q", "--verify", "MERGE_HEAD"], cwd=top, capture_output=True
    ).returncode == 0


def staged_markdown(top: str) -> list[str]:
    out = git("diff", "--cached", "--name-only", "--diff-filter=ACMR", "-z", cwd=top)
    names = [n.decode("utf-8", "replace") for n in out.split(b"\0") if n]
    return [n for n in names if n.lower().endswith(".md") and "\n" not in n]


def read_blobs(top: str, names: list[str], limit: int):
    """Yield (name, text or None when larger than limit) from the index, one git process."""
    proc = subprocess.Popen(
        ["git", "cat-file", "--batch"], cwd=top,
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
    )
    try:
        for name in names:
            proc.stdin.write(f":{name}\n".encode())
            proc.stdin.flush()
            header = proc.stdout.readline().split()
            if len(header) != 3 or header[1] != b"blob":
                continue
            size = int(header[2])
            data = proc.stdout.read(size)
            proc.stdout.read(1)  # trailing newline
            yield name, (None if size > limit else data.decode("utf-8", "replace"))
    finally:
        proc.stdin.close()
        proc.wait()


def shown(rel: str) -> str:
    """Never print or log paths below private/ (may carry personal titles)."""
    return "private/<redacted>" if rel.startswith("private/") else rel


def log_path() -> Path:
    env = os.environ.get("DOC_LINT_LOG")
    return Path(env) if env else Path.home() / ".local/state/doc-lint/deviations.log"


def append_log(rows: list[list[str]]) -> None:
    if not rows:
        return
    try:
        p = log_path()
        p.parent.mkdir(parents=True, exist_ok=True)
        with p.open("a", encoding="utf-8") as f:
            for row in rows:
                f.write("\t".join(c.replace("\t", " ").replace("\n", " ") for c in row) + "\n")
    except OSError:
        pass


def worktree_markdown(top: str) -> list[str]:
    out = git("ls-files", "--cached", "--others", "--exclude-standard", "-z", cwd=top)
    names = [n.decode("utf-8", "replace") for n in out.split(b"\0") if n]
    return sorted({n for n in names if n.lower().endswith(".md") and "\n" not in n and (Path(top) / n).is_file()})


def oversize_result(lib, name: str) -> dict:
    """A file above MAX_BLOB_BYTES is not analysed: a size-bytes warning, never a block."""
    return {
        "path": name, "findings": [("size-bytes", f">{lib.MAX_BLOB_BYTES}", str(lib.MAX_BLOB_BYTES))],
        "info": [], "grace": None, "size_checked": False, "frontmatter": "exempt",
    }


def lint_worktree(top: str) -> tuple[list[dict], dict]:
    lib = load_lib()
    cfg = lib.load_config(Path(top))
    results = []
    hits: dict[str, int] = {e["path"]: 0 for e in cfg["exclude"]}
    for name in worktree_markdown(top):
        if not lib.builtin_in_scope(name, cfg):
            continue
        ex = lib.find_exclude(name, cfg)
        if ex:
            hits[ex["path"]] += 1
            continue
        path = Path(top) / name
        if path.stat().st_size > lib.MAX_BLOB_BYTES:
            results.append(oversize_result(lib, name))
        else:
            results.append(lib.evaluate(name, path.read_text(encoding="utf-8", errors="replace"), cfg))
    cfg["exclude_hits"] = hits  # files excluded per [[exclude]] path (counts only: private/ names stay hidden)
    return results, cfg


def lint(top: str) -> tuple[list[dict], dict]:
    lib = load_lib()
    cfg = lib.load_config(Path(top))
    names = [n for n in staged_markdown(top) if lib.in_scope(n, cfg)]
    results = []
    for name, text in read_blobs(top, names, lib.MAX_BLOB_BYTES):
        if text is None:
            results.append(oversize_result(lib, name))
        else:
            results.append(lib.evaluate(name, text, cfg))
    return results, cfg


# --- Classification: block / near-block / grace ---


def classify(results: list[dict], sched: Schedule, lib) -> None:
    """Add size ratio, block reasons and display notes to every result (in place)."""
    line = sched.line
    for r in results:
        r["blocks"] = []
        r["notes"] = []
        r["near"] = False
        r["ratio"] = None
        grace = r.get("grace")
        if r.get("size_checked") and "lines" in r:
            ratio = max(r["lines"] / r["lines_limit"], r["tokens"] / r["tokens_limit"])
            r["ratio"] = ratio
            if line is not None:
                if grace:
                    # A grace entry's caps are absolute: over a cap blocks regardless of the schedule.
                    if ratio > 1.0:
                        r["blocks"].append("size")
                elif ratio > line:
                    r["blocks"].append("size")
                elif ratio >= NEAR_FRACTION * line:
                    r["near"] = True
        if line is not None and r.get("frontmatter") in BLOCKING_FRONTMATTER:
            r["blocks"].append("frontmatter")
        if grace and r.get("size_checked"):
            std_tokens = lib.MAX_TOKENS[r["kind"]]
            note = (f"grace: lines {r['lines']}/{r['lines_limit']}, tokens {r['tokens']}/{r['tokens_limit']}"
                    f" (reason: {grace['reason']})")
            if r["lines"] <= lib.MAX_LINES and r["tokens"] <= std_tokens:
                note += "; fits the standard limits, remove the grace entry"
            r["notes"].append(note)


def format_parts(r: dict, sched: Schedule) -> list[str]:
    parts = []
    for c, v, lim in r["findings"]:
        part = f"{c} {v}" + (f">{lim}" if lim != "-" else "")
        if c == "frontmatter" and "frontmatter" in r["blocks"]:
            part += " [BLOCK]"
        parts.append(part)
    if r["ratio"] is not None and sched.line is not None and ("size" in r["blocks"] or r["near"]):
        # Grace files are measured against their own caps (ratio 1.0 = at the cap).
        bound = "grace cap 1.00x" if r.get("grace") else f"block line {sched.line:.2f}x"
        if "size" in r["blocks"]:
            parts.append(f"size {r['ratio']:.2f}x > {bound} [BLOCK]")
        else:
            parts.append(f"size {r['ratio']:.2f}x is at least {round(NEAR_FRACTION * 100)}% of the {bound} (near block)")
    parts += r["notes"]
    parts += [f"{c} {v}>{lim} (info)" for c, v, lim in r["info"]]
    return parts


def has_warning(r: dict) -> bool:
    return bool(r["findings"] or r["near"] or r["notes"] or r["blocks"])


def schedule_line(sched: Schedule) -> str:
    if sched.line is None:
        if sched.start:
            return f"blocking starts {sched.start.isoformat()}"
        return "blocking off (no block start date configured)"
    assert sched.start is not None
    return f"blocking on since {sched.start.isoformat()} (day {sched.t}, size block line {sched.line:.2f}x)"


def report(results: list[dict], sched: Schedule, limit: int | None = MAX_SHOWN, stream=None,
           hint: bool = True, only_blocking: bool = False) -> None:
    rows = [r for r in results if (r["blocks"] if only_blocking else (has_warning(r) or r["info"]))]
    if not rows:
        return
    rows.sort(key=lambda r: (not r["blocks"], not r["findings"]))
    warned = [r for r in rows if has_warning(r)]
    blockers = [r for r in rows if r["blocks"]]
    lines = [f"  {shown(r['path'])}: " + "; ".join(format_parts(r, sched)) for r in rows]
    if only_blocking:
        head = f"doc-lint: commit blocked ({len(blockers)} file(s); {schedule_line(sched)})"
    elif sched.line is not None:
        head = f"doc-lint: {len(warned)} file(s), {len(blockers)} blocking ({schedule_line(sched)})"
    elif warned:
        head = f"doc-lint (warn only): {len(warned)} file(s)"
    else:
        head = "doc-lint (info only):"
    out = [head, *(lines if limit is None else lines[:limit])]
    if limit is not None and len(lines) > limit:
        out.append(f"  ... and {len(lines) - limit} more")
    if hint:
        if blockers:
            out.append("  to bypass: add 'Doc-Lint-Override: <reason>' to the commit message (the reason is logged)")
        else:
            out.append("  override reason: add 'Doc-Lint-Override: <reason>' to the commit message")
    print("\n".join(out), file=stream or sys.stderr)


def report_config(cfg: dict, sched: Schedule, stream) -> None:
    for e in [*(([sched.error]) if sched.error else []), *(f".doc-lint.toml: {e}" for e in cfg["errors"])]:
        print(f"doc-lint: {e}", file=stream)


def skip_log_rows(name: str) -> int:
    """Number of commits recorded in the deviation log as skipped by hooks.skip-policy-check."""
    try:
        with log_path().open(encoding="utf-8") as f:
            return sum(1 for line in f if (c := line.rstrip("\n").split("\t"))[1:2] == [name] and c[3:4] == [SKIP_CHECK])
    except OSError:
        return 0


def report_all_footer(results: list[dict], cfg: dict, sched: Schedule, top: str) -> None:
    lib = load_lib()
    graced = [r for r in results if r.get("grace") and r.get("size_checked")]
    print(f"doc-lint: {schedule_line(sched)}")
    if graced:
        print(f"doc-lint: grace: {len(graced)} file(s) remaining (a cap is absolute; remove the entry once the file fits)")
    unused = [g["path"] for g in cfg["grace"]
              if not any(lib.glob_match(g["path"], r["path"]) for r in results)]
    for p in unused:
        print(f"doc-lint: grace entry matches no Markdown file in scope: {p}")
    # [[exclude]] drops files from every check, so it is listed with its reason and count every time.
    hits = cfg.get("exclude_hits", {})
    total = sum(hits.values())
    print(f"doc-lint: exclude: {len(cfg['exclude'])} entry(ies), {total} file(s) excluded from every check")
    for e in cfg["exclude"]:
        n = hits.get(e["path"], 0)
        print(f"doc-lint:   {e['path']} ({n} file(s)): {e['reason']}")
        if n == 0:
            print(f"doc-lint: exclude entry matches no Markdown file in scope: {e['path']}")
    if lib.skip_policy_check(Path(top)):
        n = skip_log_rows(repo_name(top))
        print("doc-lint: hooks.skip-policy-check is ON in this repository: commits are NOT checked "
              f"(skipped commits logged: {n}). Only for repositories managed by others")


# --- Entry points ---


def rows_for_log(results: list[dict], top: str, reason: str) -> list[list[str]]:
    now = datetime.now().astimezone().isoformat(timespec="seconds")
    name = repo_name(top)
    return [
        [now, name, shown(r["path"]), c, v, lim, *([reason] if reason else [])]
        for r in results for c, v, lim in r["findings"]
    ]


def run(argv: list[str]) -> int:
    top = git("rev-parse", "--show-toplevel").decode().strip()
    sched = load_schedule()
    if argv[:1] == ["--log-skip"]:
        # Called by the hooks (commit-msg) when hooks.skip-policy-check is on: leave a trace of the skipped commit.
        n = len(staged_markdown(top))
        append_log([[datetime.now().astimezone().isoformat(timespec="seconds"), repo_name(top), "-", SKIP_CHECK, str(n), "-"]])
        return 0
    if argv[:1] == ["--all"]:
        results, cfg = lint_worktree(top)
        classify(results, sched, load_lib())
        report_config(cfg, sched, sys.stdout)
        report(results, sched, limit=None, stream=sys.stdout, hint=False)
        report_all_footer(results, cfg, sched, top)
        return 1 if cfg["errors"] else 0  # a config error (e.g. a removed key) fails the manual run
    results, cfg = lint(top)
    classify(results, sched, load_lib())
    if argv[:1] == ["--commit-msg"]:
        m = OVERRIDE_RE.search(Path(argv[1]).read_text(encoding="utf-8", errors="replace"))
        if m:
            append_log(rows_for_log(results, top, m.group(1).strip()))
            return 0
        if any(r["blocks"] for r in results) and not merge_in_progress(top):
            report(results, sched, only_blocking=True)
            return EXIT_BLOCKED
        return 0
    append_log(rows_for_log(results, top, ""))
    report_config(cfg, sched, sys.stderr)
    report(results, sched)
    return 0


def main() -> int:
    try:
        return run(sys.argv[1:])
    except Exception:
        if sys.argv[1:2] == ["--all"]:
            raise  # noqa: BLE001 - blocking is opt-in and never caused by an internal error
        return 0


if __name__ == "__main__":
    sys.exit(main())
