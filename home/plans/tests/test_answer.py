"""`plans answer`: the tick and the Decisions bullet land in one write, and every bad call writes nothing."""

import os
import sys
import unittest

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_cli  # noqa: E402

from plans import answer, parse, store  # noqa: E402

QUESTIONS = "- [ ] Which colour?\n  The bar or the frame.\n- [x] Done already\n- [ ] Second?\n- [ ] Third?\n"


class AnswerTest(unittest.TestCase):
    # The helpers of CliTest without its tests, so they do not run twice.
    make_repo, write, add, plans, read, tearDown = (
        test_cli.CliTest.make_repo, test_cli.CliTest.write, test_cli.CliTest.add, test_cli.CliTest.plans,
        test_cli.CliTest.read, test_cli.CliTest.tearDown)

    def setUp(self):
        test_cli.CliTest.setUp(self)
        self.path = self.add("demo", 10, questions=QUESTIONS)

    def body(self):
        return parse.load(self.path).body

    def open_items(self):
        return [text for _, text in answer.open_questions(parse.load(self.path).sections()["Open questions"][1])]

    def test_it_ticks_the_nth_unchecked_question_and_adds_one_decisions_bullet(self):
        before = self.read(self.path)
        result = self.plans("answer", "demo", "2", "Blue")
        self.assertEqual(result.stdout, "ticked: Second?\n")
        after = self.read(self.path)
        expected = before.replace("- [ ] Second?", "- [x] Second?").replace(
            "## Decisions\n\n", f"## Decisions\n\n- {test_cli.TODAY} Q: Second? A: Blue\n\n").replace('updated: "2026-11-01"', f'updated: "{test_cli.TODAY}"')
        self.assertEqual(after, expected)
        self.assertEqual(self.open_items(), ["Which colour? The bar or the frame.", "Third?"])

    def test_n_counts_the_same_as_plans_questions(self):
        listed = [line.split("\t")[1] for line in self.plans("questions").stdout.splitlines()]
        for number, text in enumerate(listed, start=1):
            self.setUp()
            self.assertEqual(self.plans("answer", "demo", str(number), "ok").stdout, f"ticked: {text}\n")

    def test_the_first_question_with_a_continuation_line_ticks_its_first_line_only(self):
        self.plans("answer", "demo", "1", "The bar")
        self.assertIn("- [x] Which colour?\n  The bar or the frame.\n", self.body())
        self.assertIn(f"- {test_cli.TODAY} Q: Which colour? The bar or the frame. A: The bar\n", self.body())

    def test_a_second_answer_appends_below_the_first_and_renumbers(self):
        self.plans("answer", "demo", "1", "one")
        self.plans("answer", "demo", "1", "two")
        decisions = parse.load(self.path).sections()["Decisions"][1].splitlines()
        self.assertEqual([line.split(" Q: ")[1].split(" A: ") for line in decisions if line], [["Which colour? The bar or the frame.", "one"], ["Second?", "two"]])

    def test_a_bad_number_or_text_is_a_usage_error_and_writes_nothing(self):
        before = self.read(self.path)
        for number in ("0", "-1", "4", "99", "x", "1.5", ""):
            self.plans("answer", "demo", number, "text", code=2)
        for text in ("", "   ", "two\nlines"):
            self.plans("answer", "demo", "1", text, code=2)
        self.plans("answer", "nope", "1", "text", code=2)
        self.assertEqual(self.read(self.path), before)

    def test_a_doc_with_no_open_question_refuses(self):
        path = self.add("empty", 20)
        before = self.read(path)
        result = self.plans("answer", "empty", "1", "text", code=2)
        self.assertIn("0 open", result.stderr)
        self.assertEqual(self.read(path), before)

    def test_a_doc_without_a_decisions_section_refuses_and_stays_unticked(self):
        text = self.read(self.path).replace("## Decisions\n\n", "")
        with open(self.path, "w", encoding="utf-8") as handle:
            handle.write(text)
        self.plans("answer", "demo", "1", "text", code=2)
        self.assertEqual(self.read(self.path), text)

    def test_the_number_is_checked_against_the_doc_on_disk_under_the_lock(self):
        doc = parse.load(self.path)
        text = self.read(self.path).replace("- [ ] Third?\n", "").replace("- [ ] Second?\n", "")
        with open(self.path, "w", encoding="utf-8") as handle:
            handle.write(text)
        with self.assertRaises(answer.AnswerError):
            answer.apply(doc, "3", "late")
        self.assertEqual(self.read(self.path), text)

    def test_a_question_that_moved_since_the_read_is_refused_and_nothing_is_written(self):
        doc = parse.load(self.path)
        # Another writer removes the first question: the old n=2 ("Second?") would now hit "Third?".
        text = self.read(self.path).replace("- [ ] Which colour?\n  The bar or the frame.\n", "")
        with open(self.path, "w", encoding="utf-8") as handle:
            handle.write(text)
        with self.assertRaises(answer.AnswerError) as caught:
            answer.apply(doc, "2", "late")
        self.assertIn("changed", str(caught.exception))
        self.assertEqual(self.read(self.path), text)

    def test_a_doc_owned_on_another_host_is_refused_until_forced(self):
        store.update(parse.load(self.path), {"owner_session": "far-1", "owner_host": test_cli.OTHER_HOST})
        before = self.read(self.path)
        self.plans("answer", "demo", "1", "text", code=1)
        self.assertEqual(self.read(self.path), before)
        self.plans("answer", "demo", "1", "text", "--force")
        self.assertIn("- [x] Which colour?", self.body())


if __name__ == "__main__":
    unittest.main()
