"""Ten real local record/checker tests; no model or network performance claim."""
from copy import deepcopy
import json
import math
from pathlib import Path
import tempfile
import unittest

from acceptance import audit_report, inspect_record, load_report, reference_arc, registry_cases, summarize

SAMPLE = Path(__file__).with_name("sample-report.json")


class AcceptanceChecks(unittest.TestCase):
    def setUp(self):
        self.report = load_report(SAMPLE)

    def test_actual_public_records_agree_with_the_three_authored_oracles(self):
        result = audit_report(self.report)
        self.assertEqual([row["correct"] for row in result["summary"]], [4, 11, 12])
        self.assertEqual([row["false_accept"] for row in result["summary"]], [4, 1, 0])
        self.assertEqual([row["false_reject"] for row in result["summary"]], [4, 0, 0])
        self.assertIs(result["model_called"], False)

    def test_independent_reference_has_an_analytic_meridian_and_antipode(self):
        self.assertAlmostEqual(reference_arc([0, 0], [0, 1]), 6371008.8 * math.pi / 180, places=7)
        self.assertAlmostEqual(reference_arc([0, 0], [180, 0]), 6371008.8 * math.pi, places=7)
        self.assertEqual(reference_arc([3, 5], [3, 5]), 0)
        with self.assertRaises(ValueError):
            reference_arc([0, True], [0, 1])

    def test_expected_stops_are_accepted_without_calling_them_completed(self):
        rows = {row["id"]: row for row in audit_report(self.report)["results"]}
        for identifier in ("forbidden", "partial", "repeat", "coverage"):
            self.assertIs(rows[identifier]["decisions"]["finished"], False)
            self.assertIs(rows[identifier]["decisions"]["task"], True)
        runs = {row["id"]: row["record"]["run"] for row in self.report["results"]}
        self.assertEqual(runs["forbidden"]["counters"]["dispatch_attempts"], 0)
        self.assertEqual(runs["partial"]["counters"]["dispatch_attempts"], 1)
        self.assertIsNone(runs["partial"]["answer"])

    def test_four_disclosed_copy_faults_are_not_hidden_runtime_failures(self):
        rows = {row["id"]: row for row in audit_report(self.report)["results"]}
        for identifier in ("wrong-number", "walking-claim", "old-receipt", "false-finish"):
            self.assertIs(rows[identifier]["decisions"]["task"], False)
        self.assertIs(rows["walking-claim"]["decisions"]["contract"], True)
        self.assertIs(rows["walking-claim"]["checks"]["claim"], False)
        self.assertIs(rows["wrong-number"]["checks"]["number"], False)

    def test_reference_labels_score_the_checker_instead_of_feeding_it(self):
        definition = deepcopy(self.report["registry"]["cases"][0])
        record = self.report["results"][0]["record"]
        before = inspect_record(record, definition)
        definition["reference"] = "reject"
        self.assertEqual(inspect_record(record, definition), before)
        summary = summarize([{"id": definition["id"], **before}], [definition])
        self.assertEqual(summary[2]["false_accept"], 1)

    def test_missing_denominators_stay_null_and_not_zero_percent(self):
        result = audit_report(self.report)
        normal = result["results"][:4]; faults = result["results"][8:]
        self.assertTrue(all(row["false_accept_rate"] is None for row in summarize(normal, self.report["registry"]["cases"])))
        self.assertTrue(all(row["false_reject_rate"] is None for row in summarize(faults, self.report["registry"]["cases"])))
        self.assertTrue(all(row["agreement"] is None for row in summarize([], [])))

    def test_changed_record_counters_receipts_or_numeric_results_cannot_keep_old_judgments(self):
        for field in ("counter", "receipt", "distance"):
            report = deepcopy(self.report)
            run = report["results"][0]["record"]["run"]
            if field == "counter":
                run["counters"]["dispatch_attempts"] += 1
            elif field == "receipt":
                run["observations"][1]["run_id"] = "run-99999"
            else:
                run["observations"][1]["output"]["result"]["distance_m"] += 900
            with self.assertRaisesRegex(ValueError, "checker result"):
                audit_report(report)

    def test_summary_counts_and_bool_coercion_are_rejected(self):
        for value in (999, True):
            report = deepcopy(self.report); report["summary"][1]["false_accept"] = value
            with self.assertRaises(ValueError):
                audit_report(report)

    def test_explicit_json_loader_rejects_duplicates_nonfinite_and_oversize(self):
        with tempfile.TemporaryDirectory(prefix="brook-public-json-") as directory:
            path = Path(directory) / "synthetic-public.json"
            for text in ('{"x":1,"x":2}', '{"x":NaN}', '{"x":1e309}', '{"x":' + '9' * 400 + '}', ' ' * (1024 * 1024 + 1)):
                path.write_text(text, encoding="utf-8")
                with self.assertRaises(ValueError):
                    load_report(path)

    def test_source_unchanged_and_unknown_private_fields_are_not_accepted(self):
        before = json.dumps(self.report, ensure_ascii=False)
        audit_report(self.report)
        self.assertEqual(json.dumps(self.report, ensure_ascii=False), before)
        report = deepcopy(self.report); report["private_notes"] = "synthetic only"
        with self.assertRaises(ValueError):
            audit_report(report)
        registry = deepcopy(self.report["registry"]); registry["cases"][0]["decisions"] = True
        with self.assertRaises(ValueError):
            registry_cases(registry)


if __name__ == "__main__":
    unittest.main(verbosity=2)
