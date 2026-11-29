"""Extract/run the exact public acceptance ZIP with Python stdlib only."""
import argparse
from contextlib import redirect_stdout
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("brook_acceptance_builder", ROOT / "tools/build-agent-starter.py")
builder = importlib.util.module_from_spec(spec)
spec.loader.exec_module(builder)


def execute(reports):
    with redirect_stdout(sys.stderr):
        builder.check("acceptance")
    with tempfile.TemporaryDirectory(prefix="brook-acceptance-check-") as directory:
        with zipfile.ZipFile(ROOT / "assets/examples/agent-acceptance.zip") as archive:
            archive.extractall(directory)
        project = Path(directory) / "brooks-agent-acceptance"
        # -I -S -B: isolated stdlib execution, no site packages or bytecode output.
        entry = 'import sys,runpy;root,script,*args=sys.argv[1:];sys.path.insert(0,root);sys.argv=[script,*args];runpy.run_path(script,run_name="__main__")'
        def run(script, *arguments, good=True):
            result = subprocess.run([sys.executable, "-I", "-S", "-B", "-c", entry, str(project), str(project / script), *arguments],
                                    cwd=project, capture_output=True, text=True, timeout=20)
            if (result.returncode == 0) != good:
                raise RuntimeError(result.stdout + result.stderr)
            return result
        checks = run("run_checks.py")
        if "Ran 10 tests" not in checks.stderr or "OK" not in checks.stderr:
            raise AssertionError("The actual ten packaged tests did not finish")
        print(checks.stderr.strip(), file=sys.stderr)
        records = [json.loads(run("verify_report.py").stdout)]
        for index, report in enumerate(reports):
            path = project / f"explicit-public-{index}.json"
            path.write_text(json.dumps(report, ensure_ascii=False, allow_nan=False), encoding="utf-8")
            records.append(json.loads(run("verify_report.py", str(path)).stdout))
        corrupted = json.loads((project / "sample-report.json").read_text(encoding="utf-8"))
        corrupted["summary"][2]["correct"] = 999
        bad = project / "explicit-corrupt-public.json"
        bad.write_text(json.dumps(corrupted), encoding="utf-8")
        rejection = run("verify_report.py", str(bad), good=False)
        if "not accepted" not in rejection.stderr or rejection.stdout:
            raise AssertionError("Corrupt report must have an explicit failure and no success JSON")
        return records


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", action="store_true")
    parser.add_argument("--stdin", action="store_true", help="test-only explicit public reports from JavaScript")
    args = parser.parse_args()
    reports = json.load(sys.stdin) if args.stdin else []
    if type(reports) is not list or len(reports) > 4:
        raise ValueError("At most four explicit public test reports")
    records = execute(reports)
    if args.json:
        print(json.dumps({"records": records}, ensure_ascii=False, allow_nan=False))
    else:
        print(f"PASS exact Agent acceptance ZIP:10 real tests,{len(records)} actual CLI audits, explicit corrupt-report rejection; no model or network")
