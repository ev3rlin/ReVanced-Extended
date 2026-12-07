<div align="center">
  <img src="assets/logo.png" width="200" alt="ReVanced Extended Logo by @ev3rlin">

  # ReVanced Extended Magisk Module (mod by [@ev3rlin](https://github.com/ev3rlin))

  [![Telegram](https://img.shields.io/badge/Telegram-2CA5E0?style=for-the-badge&logo=telegram&logoColor=white)](https://t.me/ev3rlin_rvx)

  [![License](https://img.shields.io/github/license/ev3rlin/ReVanced-Extended)](https://github.com/ev3rlin/ReVanced-Extended?tab=GPL-3.0-1-ov-file#readme)
  [![CI](https://github.com/ev3rlin/ReVanced-Extended/actions/workflows/ci.yml/badge.svg?event=schedule)](https://github.com/ev3rlin/ReVanced-Extended/actions/workflows/ci.yml)

  [![Release date](https://img.shields.io/github/release-date/ev3rlin/ReVanced-Extended)](https://github.com/ev3rlin/ReVanced-Extended/releases)
  [![Release version](https://img.shields.io/github/v/release/ev3rlin/ReVanced-Extended?display_name=release)](https://github.com/ev3rlin/ReVanced-Extended/releases/latest)
</div>

---

## 📌 Patches List

| Patch / Application | YouTube RVX | YouTube Music RVX |
|----------------------|-------------|-------------------|
| Included patches | • Visual preferences icons for YouTube<br>• Return YouTube Username | • Visual preferences icons for YouTube Music<br>• Return YouTube Username<br>• Disable music video in album |
| Excluded patches | • Custom header for YouTube | • Custom header for YouTube Music |
| App name | YouTube RVX | YT Music RVX |
| App icon | [Vanced Black](https://github.com/anddea/revanced-patches/wiki/Icons) | [Vanced Black](https://github.com/anddea/revanced-patches/wiki/Icons) |
| Light Theme Background Color | #FFF9F9F9 | - |


## 🚀 Features

  * Updated automatically with the latest supported versions of apps and [anddea patches (stable version)](https://github.com/anddea/revanced-patches)
  * Optimize APKs and modules for size
  * Fully open-source and free to use
  * Modules:
    - recompile invalidated odex for faster usage
    - receive updates from Magisk app
    - do not break safetynet or trigger root detections
    - handle installation of the correct version of the stock app and all that
    - support Magisk and KernelSU

## 📝 Notes

  * <ins>Root</ins> versions: use [zygisk-detach](https://github.com/j-hc/zygisk-detach) to detach YouTube and YT Music from Play Store if you are using magisk modules
  * <ins>Non-root</ins> versions: require [MicroG-RE](https://github.com/MorpheApp/MicroG-RE) to work

### One-time release notes

Add dated entries to `release-notes.md` on `main` before a release:

```markdown
## 2026-12-07
- This project has migrated to Morphe.

## 2026-12-08
- Another announcement.
```

Each header must use a valid `YYYY-MM-DD` date and a space after `##`. All
unpublished dated sections are included in the next `main` release. Once
published, their headers are changed to `## Build No. 101 (2026-12-07)` using
the release number and the original date. Those sections are not published
again, even if edited. To announce another change, add a new dated section.
Blank lines in notes are omitted from the published changelog.

Root modules show the last 50 releases, starting with the first release after
this feature is enabled. Telegram receives only the current release. The dates
are kept in `release-notes.md`, not added to the release changelog. Other
branches do not use these notes.

Before publishing notes, the workflow saves `release-notes.pending.json` in the
`update` branch. It removes this guard only after the release is published and
the updated notes are pushed to `main`. If a run fails while the guard exists,
later builds stop rather than resend notes or overwrite concurrent edits.
To recover, inspect the guard's `version`, `original`, and `published` fields
and check whether that GitHub release was published. If it was, reconcile
`release-notes.md` on `main` with `published` without losing subsequent edits,
and verify the release, module changelog, and Telegram notification. If it was
not, leave the notes unpublished. Only after resolving the situation, remove
`release-notes.pending.json` from `update` and restart the build if needed.

Run the release tests with `bash scripts/release_test.sh` (requires `jq` and
Git).

## 🙏 Credits

  [j-hc](https://github.com/j-hc) for [zygisk-detach](https://github.com/j-hc/zygisk-detach) and the [ReVanced apps builder](https://github.com/j-hc/revanced-magisk-module) and some more technical stuff

  [Morphe](https://github.com/MorpheApp) for [MicroG-RE](https://github.com/MorpheApp/MicroG-RE)

  [anddea](https://github.com/anddea) for [revanced-extended patches](https://github.com/anddea/revanced-patches)
