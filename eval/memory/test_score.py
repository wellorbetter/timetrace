import unittest

from run import compare, score


class EvaluationTest(unittest.TestCase):
    def test_missing_duplicate_or_wrong_group_rejected(self):
        cases = [{"id": "a", "type": "probe"}, {"id": "b", "type": "probe"}]
        good = dict(cases[0], result="pass")
        for rows in ([good], [good, good], [good, {"id": "b", "type": "wrong"}]):
            with self.assertRaises(ValueError):
                score(cases, rows)

    def test_disclosure_fails_even_if_the_expected_term_is_present(self):
        cases = [{"id": "a", "type": "probe"}]
        record = score(cases, [dict(cases[0], result="forbidden")])
        self.assertEqual(record["failed"], ["a"])
        self.assertEqual(record["groups"]["probe"]["pass"], 0)

    def test_comparison(self):
        base = {"suite": "example", "model": "mock",
                "results": [{"id": "a", "result": "missing"}, {"id": "b", "result": "pass"}]}
        current = {"suite": "example", "model": "mock", "failed": ["b"]}
        self.assertEqual(compare(base, current), {"fixed": ["a"], "regressions": ["b"]})
        with self.assertRaises(ValueError):
            compare(base, dict(current, model="other"))


if __name__ == "__main__":
    unittest.main()
