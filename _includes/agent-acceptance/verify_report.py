"""Explicit local public report audit; no network, dependencies or model service."""
import argparse
import json
from pathlib import Path
import sys

from acceptance import audit_report, load_report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", nargs="?", type=Path, default=Path(__file__).with_name("sample-report.json"), help="public workshop JSON; defaults only to the bundled public sample")
    args = parser.parse_args()
    try:
        result = audit_report(load_report(args.report))
    except (ValueError, KeyError, TypeError, OSError) as error:
        print(f"Report was not accepted: {error}", file=sys.stderr)
        return 1
    print(json.dumps(result, ensure_ascii=False, allow_nan=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
