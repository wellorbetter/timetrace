"""Run the integrated evaluator from read-only git snapshots. No application profile is used."""
import argparse
import collections
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile

HERE = Path(__file__).resolve().parent
TRACE = HERE.parents[1]


def snapshot(repo, paths, dest, tmp):
    archive = tmp / "snapshot.zip"
    subprocess.run(["git", "-C", repo, "archive", "--format=zip", "-o", archive, "HEAD", *paths],
                   check=True, capture_output=True)
    with zipfile.ZipFile(archive) as source:
        source.extractall(dest)
    return subprocess.check_output(["git", "-C", repo, "rev-parse", "--short", "HEAD"],
                                   text=True, stderr=subprocess.DEVNULL).strip()


def score(cases, rows):
    expected = {case["id"]: case["type"] for case in cases}
    if not cases or len(expected) != len(cases) or len(rows) != len(cases):
        raise ValueError("incomplete cases")
    groups = collections.defaultdict(lambda: {"pass": 0, "total": 0})
    failed = []
    for row in rows:
        if expected.pop(row["id"], None) != row["type"]:
            raise ValueError("unexpected result")
        group = groups[row["type"]]
        group["total"] += 1
        if row["result"] == "pass":
            group["pass"] += 1
        else:
            failed.append(row["id"])
    return {"groups": groups, "failed": failed, "results": rows}


def compare(baseline, current):
    if any(baseline[k] != current[k] for k in ("suite", "model")):
        raise ValueError("only compare the same model and cases")
    previous = {r["id"] for r in baseline["results"] if r["result"] != "pass"}
    failures = set(current["failed"])
    return {"regressions": sorted(failures - previous), "fixed": sorted(previous - failures)}


def main():
    arg = argparse.ArgumentParser()
    arg.add_argument("assistant", type=Path)
    if sys.version_info < (3, 9):
        arg.error("Python 3.9+ required")
    arg.add_argument("--local-model", action="store_true", help="only the synthetic local Ollama suite")
    arg.add_argument("--working-prompts", action="store_true", help="overlay known prompt files only")
    arg.add_argument("--compare", type=Path, help="prior report on the same cases and model")
    arg.add_argument("--report", type=Path, help="write a new JSON report outside the repositories")
    options = arg.parse_args()
    all_cases = json.loads((HERE / "cases.json").read_text(encoding="utf-8"))
    groups = {"route", "extract"} if options.local_model else {"recall", "extract", "protocol", "lifecycle", "agenda"}
    cases = [case for case in all_cases if case["type"] in groups]
    if {c["type"] for c in cases} != groups:
        raise ValueError("missing evaluation group")
    flutter = shutil.which("flutter")
    if not flutter:
        raise ValueError("missing Flutter")
    with tempfile.TemporaryDirectory(prefix="recall-eval-") as temp:
        root = Path(temp)
        app = root / "app"
        paired = app / "test" / "paired"
        refs = {
            "trace": snapshot(TRACE, ["app", "mobile/src/test/resources/fixture.json"], root, root),
            "assistant": snapshot(options.assistant, ["lib/agent_harness", "lib/people_recall",
                "lib/agent_policy", "lib/work_mode", "lib/services/shared_step.dart", "assets/prompts"], paired, root),
        }
        digest = hashlib.sha256()
        for src, dst in [(TRACE / "app", app), (options.assistant, paired)]:
            for resource in sorted((dst / "assets/prompts").glob("*.md")):
                if options.working_prompts:
                    shutil.copyfile(src / resource.relative_to(dst), resource)
                digest.update(resource.name.encode())
                digest.update(resource.read_bytes())
        (app / "cases.json").write_text(json.dumps(cases), encoding="utf-8")
        shutil.copyfile(HERE / "probe.dart", app / "test" / "memory_probe_test.dart")
        tests = ["test/memory_probe_test.dart"]
        if options.local_model:
            (app / "enable-local-model").touch()
        else:
            for name in ["paired_step_test.dart", "people_pair_test.dart"]:
                shutil.copyfile(HERE / name, app / "test" / name)
                tests.append("test/" + name)
        env = dict(os.environ, CI="true", FLUTTER_SUPPRESS_ANALYTICS="true",
                   LOCALAPPDATA=str(root / "synthetic"))
        for command in [["pub", "get", "--offline"], ["test", "--no-pub", "-r", "expanded", *tests]]:
            result = subprocess.run([flutter, *command], cwd=app, env=env, capture_output=True)
            if result.returncode:
                print("Flutter step failed:", command[0], "Check offline dependencies and compatible revisions.", file=sys.stderr)
                return 2
        rows = [json.loads(line) for line in (app / "results.jsonl").read_text(encoding="utf-8").splitlines()]
        report = score(cases, rows)
        report.update(revisions=refs, prompts=digest.hexdigest(),
                      suite=hashlib.sha256((app / "cases.json").read_bytes()).hexdigest(),
                      model="qwen3:0.6b" if options.local_model else "not_run")
    if options.compare:
        baseline = json.loads(options.compare.read_text(encoding="utf-8"))
        score(cases, baseline["results"])
        report.update(compare(baseline, report))
    if options.report:
        dest = options.report.resolve()
        if any(repo.resolve() in dest.parents for repo in (TRACE, options.assistant)):
            raise ValueError("report must be kept outside repositories")
        with dest.open("x", encoding="utf-8") as out:
            json.dump(report, out, indent=2)
    print(json.dumps({k: v for k, v in report.items() if k != "results"}))
    return int(bool(report["failed"]))


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, subprocess.SubprocessError, zipfile.BadZipFile):
        sys.exit("Evaluation unavailable. Check git snapshots, fixtures and a new report location.")
