import unittest

from release_notes import prepare


class ReleaseNotesTest(unittest.TestCase):
    def test_multiple_dates_are_published_under_the_same_build(self):
        notes = """## Build No. 100 (2026-12-06)
- Edited old note.

## 2026-12-07
- First new line.

- Second new line.

## 2026-12-08
- Another new entry.

## 2026-12-08
- A second entry on the same date.
"""
        text, updated = prepare(notes, "101")
        self.assertEqual(
            text,
            "- First new line.\n- Second new line.\n"
            "- Another new entry.\n- A second entry on the same date.\n",
        )
        self.assertIn("## Build No. 100 (2026-12-06)\n- Edited old note.", updated)
        self.assertIn("## Build No. 101 (2026-12-07)\n- First new line.", updated)
        self.assertEqual(updated.count("## Build No. 101 (2026-12-08)"), 2)
        self.assertEqual(prepare(updated, "102"), ("", updated))

    def test_empty_notes_have_no_changes(self):
        self.assertEqual(prepare("\n", "1"), ("", "\n"))

    def test_invalid_notes_are_rejected(self):
        for notes in (
            "Text without header\n",
            "##2026-12-07\nText\n",
            "## 2026-02-30\nText\n",
            "## 2026-12-07\n",
            "## 2026-12-07 old-tag\nText\n",
        ):
            with self.subTest(notes=notes), self.assertRaises(ValueError):
                prepare(notes, "101")

    def test_invalid_version_is_rejected(self):
        with self.assertRaises(ValueError):
            prepare("", "not-a-number")


if __name__ == "__main__":
    unittest.main()
