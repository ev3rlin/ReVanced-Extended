import unittest

from release_history import render_history, update_history
from release_notes import prepare


class ReleaseHistoryTest(unittest.TestCase):
    def test_newest_release_comes_first_and_history_is_limited(self):
        history = [
            {"version": str(version), "changelog": f"Changes {version}"}
            for version in range(50, 0, -1)
        ]
        result = update_history(history, "51", "New changes\n")
        self.assertEqual(len(result), 50)
        self.assertEqual(result[0], {"version": "51", "changelog": "New changes\n"})
        self.assertEqual(result[-1]["version"], "2")
        self.assertEqual(
            render_history(result[:2]),
            "## Build No. 51\n\nNew changes\n\n## Build No. 50\n\nChanges 50\n",
        )

    def test_repeated_version_is_replaced_without_duplication(self):
        history = [{"version": "1", "changelog": "Old"}]
        self.assertEqual(
            update_history(history, "1", "New"),
            [{"version": "1", "changelog": "New"}],
        )

    def test_invalid_history_is_rejected(self):
        for history in (
            {},
            [{"version": "1"}],
            [{"version": "1", "changelog": "A"}, {"version": "1", "changelog": "B"}],
        ):
            with self.subTest(history=history), self.assertRaises(ValueError):
                update_history(history, "2", "New")

    def test_invalid_version_is_rejected(self):
        with self.assertRaises(ValueError):
            update_history([], "not-a-number", "New")

    def test_published_note_remains_in_history_but_not_next_release(self):
        notes = "## 2026-12-07\n- Migration to Morphe\n"
        first_note, published = prepare(notes, "1")
        history = update_history([], "1", "### Changelog:\n" + first_note)

        next_note, _ = prepare(published, "2")
        next_changelog = "### Changelog:\n- New patches\n" + next_note
        history = update_history(history, "2", next_changelog)

        self.assertNotIn("Migration to Morphe", next_changelog)
        self.assertIn("## Build No. 1\n\n### Changelog:\n- Migration to Morphe", render_history(history))


if __name__ == "__main__":
    unittest.main()
