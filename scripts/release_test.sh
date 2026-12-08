#!/usr/bin/env bash

set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORKFLOW="$ROOT/.github/workflows/build.yml"
TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/release-tests.XXXXXXXX")
trap 'rm -rf -- "$TEST_DIR"' EXIT

fail() {
	echo "FAIL: $*" >&2
	exit 1
}

assert_files_equal() {
	if ! cmp -s "$1" "$2"; then
		diff -u "$1" "$2" >&2 || :
		fail "$3"
	fi
}

expect_failure() {
	if "$@" >"$TEST_DIR/stdout" 2>"$TEST_DIR/stderr"; then
		fail "Command unexpectedly succeeded: $*"
	fi
}

test_module_version() (
	source "$ROOT/utils.sh"
	local dir="$TEST_DIR/module-version"
	mkdir -p "$dir"
	NEXT_VER_CODE=101
	ENABLE_MODULE_UPDATE=true
	RELEASE_NAME='Custom release [dev]'
	module_prop test 'YouTube' '21.35.448 (patches 1.2)' desc url "$dir"
	grep -Fxq 'version=v21.35.448 (patches 1.2) (Custom release [dev])' "$dir/module.prop" || fail "release name missing from module version"
	grep -Fxq 'versionCode=101' "$dir/module.prop" || fail "module version code changed"
	grep -Fxq 'updateJson=url' "$dir/module.prop" || fail "module update URL changed"

	echo "PASS: module version with release name"
)

test_notes() {
	local dir="$TEST_DIR/notes"
	mkdir -p "$dir"
	cat >"$dir/input" <<'EOF'
## Build No. 100 (2026-12-06)
- Edited old note.

## 2026-12-07
- First new line.

- Second new line.

## 2026-12-08
- Another new entry.

## 2026-12-08
- A second entry on the same date.
EOF
	bash "$ROOT/scripts/release_notes.sh" "$dir/input" 101 "$dir/output" "$dir/published"
	printf '%s\n' '- First new line.' '- Second new line.' '- Another new entry.' \
		'- A second entry on the same date.' >"$dir/expected"
	assert_files_equal "$dir/expected" "$dir/output" "new notes must be compact"
	[ "$(grep -c '^## Build No. 101 (2026-12-08)$' "$dir/published")" = 2 ] || fail "same-date sections"
	grep -q '^## Build No. 100 (2026-12-06)$' "$dir/published" || fail "old section changed"
	bash "$ROOT/scripts/release_notes.sh" "$dir/published" 102 "$dir/again" "$dir/again-published"
	[ ! -s "$dir/again" ] || fail "published notes repeated"
	assert_files_equal "$dir/published" "$dir/again-published" "published notes changed"

	printf '## 2026-12-07\r\n- "Morphe"\\test\r\n\r\n## 2026-12-08\r\n- Last line' >"$dir/input"
	bash "$ROOT/scripts/release_notes.sh" "$dir/input" 101 "$dir/output" "$dir/published"
	printf '## Build No. 101 (2026-12-07)\r\n- "Morphe"\\test\r\n\r\n## Build No. 101 (2026-12-08)\r\n- Last line' >"$dir/expected"
	assert_files_equal "$dir/expected" "$dir/published" "original line endings and missing final newline"

	for invalid in 'Text without header' '##2026-12-07' '## 2026-02-30' '## 2026-12-07 old-tag'; do
		printf '%s\nText\n' "$invalid" >"$dir/input"
		expect_failure bash "$ROOT/scripts/release_notes.sh" "$dir/input" 101 "$dir/output" "$dir/published"
	done
	printf '## 2026-12-07\n' >"$dir/input"
	expect_failure bash "$ROOT/scripts/release_notes.sh" "$dir/input" 101 "$dir/output" "$dir/published"
	expect_failure bash "$ROOT/scripts/release_notes.sh" "$dir/input" bad "$dir/output" "$dir/published"
	printf '\n' >"$dir/input"
	bash "$ROOT/scripts/release_notes.sh" "$dir/input" 101 "$dir/output" "$dir/published"
	[ ! -s "$dir/output" ] || fail "empty notes"
	echo "PASS: release notes, dates, and formatting"
}

test_history() {
	local dir="$TEST_DIR/history"
	mkdir -p "$dir"
	jq -n '[range(50; 0; -1) | {version: tostring, changelog: ("Changes " + tostring)}]' >"$dir/history"
	printf 'New changes\n' >"$dir/current"
	bash "$ROOT/scripts/release_history.sh" "$dir/history" 51 "$dir/current" "$dir/output" "$dir/next"
	jq -e 'length == 50 and .[0].version == "51" and .[49].version == "2"' "$dir/next" >/dev/null
	printf '## Build No. 51\n\nNew changes\n\n## Build No. 50\n\nChanges 50\n' >"$dir/expected"
	head -n 7 "$dir/output" | sed 's/\r$//' >"$dir/head"
	assert_files_equal "$dir/expected" "$dir/head" "history order and format"
	bash "$ROOT/scripts/release_history.sh" "$dir/next" 51 "$dir/current" "$dir/output" "$dir/again"
	jq -e 'length == 50 and ([.[] | select(.version == "51")] | length) == 1' "$dir/again" >/dev/null
	for invalid in '{}' '[{"version":"1"}]' '[{"version":"1","changelog":"A"},{"version":"1","changelog":"B"}]'; do
		printf '%s\n' "$invalid" >"$dir/history"
		expect_failure bash "$ROOT/scripts/release_history.sh" "$dir/history" 2 "$dir/current" "$dir/output" "$dir/next"
	done
	expect_failure bash "$ROOT/scripts/release_history.sh" "$dir/again" bad "$dir/current" "$dir/output" "$dir/next"

	printf '## 2026-12-07\n- Migration to Morphe\n' >"$dir/notes"
	bash "$ROOT/scripts/release_notes.sh" "$dir/notes" 1 "$dir/note1" "$dir/published"
	printf '[]\n' >"$dir/history"
	bash "$ROOT/scripts/release_history.sh" "$dir/history" 1 "$dir/note1" "$dir/output" "$dir/next"
	bash "$ROOT/scripts/release_notes.sh" "$dir/published" 2 "$dir/note2" "$dir/published2"
	[ ! -s "$dir/note2" ] || fail "old note included in next release"
	printf '%s\n' '- New patches' >"$dir/current"
	bash "$ROOT/scripts/release_history.sh" "$dir/next" 2 "$dir/current" "$dir/output" "$dir/again"
	grep -q 'Migration to Morphe' "$dir/output" || fail "old note missing from history"
	echo "PASS: history order, retention, duplicates, and invalid input"
}

run_order() {
	local dir="$TEST_DIR/order"
	(
		cd "$dir"
		TEMP_DIR="$dir/temp"
		export TEMP_DIR
		log() { echo -e "$1  " >>build.md; }
		source "$dir/block"
	)
}

test_order() {
	local dir="$TEST_DIR/order"
	mkdir -p "$dir/temp"
	awk '
		/^# Filter changelog to show only changes compared to previous build$/ {capture=1; next}
		capture && /^# \[--- ---\]$/ {exit}
		capture {print}
	' "$ROOT/build.sh" >"$dir/block"
	[ -s "$dir/block" ] || fail "could not extract build changelog block"
	printf 'YouTube: 2\nPatches: first\n[Patches Changelog](https://example.com/first)\nCLI: new\nMusic: 3\nPatches: second\n[Patches Changelog](https://example.com/second)\n' >"$dir/build.md"
	printf 'YouTube: 1\nCLI: old\n' >"$dir/temp/old_build_state.md"
	printf '%s\n' '- First note' '- Second note' >"$dir/notes"
	export RELEASE_NOTES_FILE="$dir/notes"
	run_order
	printf '### Changelog:  \nCLI: new  \nYouTube: 2  \nPatches: first  \nMusic: 3  \nPatches: second  \n[Patches Changelog](https://example.com/first)  \n[Patches Changelog](https://example.com/second)  \n\n- First note\n- Second note\n\n' >"$dir/expected"
	assert_files_equal "$dir/expected" "$dir/build.md" "order with multiple patch sources"
	unset RELEASE_NOTES_FILE
	printf 'YouTube: 2\nCLI: unchanged\n' >"$dir/build.md"
	printf 'YouTube: 1\nCLI: unchanged\n' >"$dir/temp/old_build_state.md"
	run_order
	printf '### Changelog:  \nYouTube: 2  \n' >"$dir/expected"
	assert_files_equal "$dir/expected" "$dir/build.md" "unchanged CLI"
	rm "$dir/temp/old_build_state.md"
	printf 'YouTube: 2\nPatches: first\n[Patches Changelog](https://example.com/first)\nCLI: new\n' >"$dir/build.md"
	run_order
	printf 'CLI: new\nYouTube: 2\nPatches: first\n[Patches Changelog](https://example.com/first)\n' >"$dir/expected"
	assert_files_equal "$dir/expected" "$dir/build.md" "first build order"
	printf 'CLI: unchanged\n' >"$dir/build.md"
	printf 'CLI: unchanged\n' >"$dir/temp/old_build_state.md"
	export RELEASE_NOTES_FILE="$dir/notes"
	run_order
	printf '### Changelog:  \n\n- First note\n- Second note\n\n' >"$dir/expected"
	assert_files_equal "$dir/expected" "$dir/build.md" "notes without automatic changes"
	unset RELEASE_NOTES_FILE
	echo "PASS: changelog ordering and notes"
}

workflow_step() {
	local name=$1 dir=$2
	awk -v name="$name" '
		$0 == "      - name: " name {step=1; next}
		step && $0 == "        run: |" {script=1; next}
		script && /^          / {
			line=substr($0, 11)
			gsub(/\$\{\{ steps.release_info.outputs.NEXT_VER_CODE \}\}/, "101", line)
			gsub(/\$\{\{ steps.release_info.outputs.NAME \}\}/, "Build No. 101", line)
			print line
			next
		}
		script && /^[[:space:]]*$/ {print ""; next}
		script {exit}
	' "$WORKFLOW" >"$dir/step.sh"
	[ -s "$dir/step.sh" ] || fail "missing workflow step: $name"
	(cd "$dir/work" && RUNNER_TEMP="$dir/runner" GITHUB_OUTPUT="$dir/output" GITHUB_ENV="$dir/env" bash -e -o pipefail "$dir/step.sh")
}

test_prepare_notes_output() {
	local dir="$TEST_DIR/prepare-notes"
	mkdir -p "$dir/work/scripts" "$dir/runner"
	cp "$ROOT/scripts/release_notes.sh" "$dir/work/scripts/release_notes.sh"
	printf '## 2026-12-07\n- New note\n' >"$dir/work/release-notes.md"
	workflow_step "Prepare release notes" "$dir"
	grep -qx 'has_notes=true' "$dir/output" || fail "new notes output not set"
	grep -q '^RELEASE_NOTES_FILE=' "$dir/env" || fail "new notes file not exported"
	: >"$dir/output"
	: >"$dir/env"
	printf '## Build No. 100 (2026-12-07)\n- Old note\n' >"$dir/work/release-notes.md"
	workflow_step "Prepare release notes" "$dir"
	[ ! -s "$dir/output" ] && [ ! -s "$dir/env" ] || fail "old notes activated"
	echo "PASS: workflow output reflects whether new notes exist"
}

test_telegram() {
	local dir="$TEST_DIR/telegram"
	mkdir -p "$dir/work/build" "$dir/runner"
	printf '### Changelog:\nCLI: new\n\n- Migration to Morphe\n- New CLI\n' >"$dir/work/build.tmp"
	printf 'History must not be sent\n' >"$dir/work/build.md"
	: >"$dir/work/build/module.zip"
	curl() {
		local arg
		for arg in "$@"; do
			case "$arg" in text=*) printf '%s' "${arg#text=}" >"$MOCK_TG_OUTPUT" ;; esac
		done
	}
	export -f curl
	export MOCK_TG_OUTPUT="$dir/message" TG_TOKEN=mock
	export GITHUB_SERVER_URL="https://github.com" GITHUB_REPOSITORY="example/project"
	workflow_step "Report to Telegram" "$dir" >"$dir/log"
	grep -q 'CLI: new' "$dir/message" || fail "current changelog missing from Telegram"
	grep -q 'Migration to Morphe' "$dir/message" || fail "new note missing from Telegram"
	if grep -q 'History must not be sent' "$dir/message"; then fail "history sent to Telegram"; fi
	unset -f curl
	unset MOCK_TG_OUTPUT TG_TOKEN GITHUB_SERVER_URL GITHUB_REPOSITORY
	echo "PASS: Telegram uses current release, not module history"
}

setup_workflow() {
	local dir=$1 with_update=${2:-true}
	mkdir -p "$dir/runner"
	git init -q --bare "$dir/origin.git"
	git init -q -b main "$dir/work"
	git -C "$dir/work" config core.autocrlf false
	git -C "$dir/work" config user.name Test
	git -C "$dir/work" config user.email test@example.invalid
	git -C "$dir/work" remote add origin "$dir/origin.git"
	printf '## 2026-12-07\n- Migration to Morphe.\n' >"$dir/work/release-notes.md"
	git -C "$dir/work" add release-notes.md
	git -C "$dir/work" commit -q -m initial
	git -C "$dir/work" push -q -u origin main
	if [ "$with_update" = true ]; then
		git -C "$dir/work" switch -q --orphan update
		printf 'Previous build\n' >"$dir/work/build.md"
		git -C "$dir/work" add build.md
		git -C "$dir/work" commit -q -m update
		git -C "$dir/work" push -q -u origin update
		git -C "$dir/work" switch -q main
	fi
	git -C "$dir/work" fetch -q origin
	cp "$dir/work/release-notes.md" "$dir/runner/release-notes-original.md"
	bash "$ROOT/scripts/release_notes.sh" "$dir/work/release-notes.md" 101 \
		"$dir/runner/release-notes-new.md" "$dir/runner/release-notes-published.md"
	if [ "$with_update" = true ]; then
		git -C "$dir/work" rev-parse origin/update >"$dir/runner/release-history-base"
	else
		echo missing >"$dir/runner/release-history-base"
	fi
}

publish_update() {
	local dir=$1
	printf 'Build 101\n' >"$dir/runner/module-changelog.md"
	printf '[]\n' >"$dir/runner/release-history-next.json"
	printf 'Build state\n' >"$dir/work/build-state.tmp"
	mkdir -p "$dir/work/build"
	workflow_step "Update changelog and update json" "$dir"
}

commit_update() {
	local dir=$1 pattern
	local -a paths
	pattern=$(sed -n 's/^          file_pattern: //p' "$WORKFLOW")
	read -r -a paths <<<"$pattern"
	[ -n "$(git -C "$dir/work" status -s -- "${paths[@]}")" ] || fail "commit action did not detect changes"
	git -C "$dir/work" add "${paths[@]}"
	git -C "$dir/work" commit -q -m "Bump version 101"
	git -C "$dir/work" push -q origin HEAD:refs/heads/update
}

edit_main() {
	local dir=$1
	git clone -q -b main "$dir/origin.git" "$dir/other"
	printf '\nNew edit\n' >>"$dir/other/release-notes.md"
	git -C "$dir/other" add release-notes.md
	git -C "$dir/other" -c user.name=Test -c user.email=test@example.invalid commit -q -m edit
	git -C "$dir/other" push -q origin HEAD:refs/heads/main
}

test_workflow() {
	local dir
	awk '
		/^      - name: Update changelog and update json$/ {prepare=NR}
		/^      - uses: stefanzweifel\/git-auto-commit-action@v7$/ {commit=NR}
		/^      - name: Finalize release notes$/ {notes=NR}
		/^      - name: Report to Telegram$/ {telegram=NR}
		END {exit !(prepare && prepare < commit && commit < notes && notes < telegram)}
	' "$WORKFLOW" || fail "release steps are in the wrong order"
	dir="$TEST_DIR/success"
	setup_workflow "$dir"
	workflow_step "Check release notes before publication" "$dir"
	[ "$(git -C "$dir/work" rev-parse origin/update)" = "$(cat "$dir/runner/release-history-base")" ] || fail "update changed before publication"
	[ "$(git --git-dir="$dir/origin.git" for-each-ref --format='%(refname)' refs/heads | wc -l)" -eq 2 ] || fail "unexpected branch before publication"
	publish_update "$dir"
	expect_failure workflow_step "Finalize release notes" "$dir"
	git -C "$dir/work" show origin/main:release-notes.md | grep -q '^## 2026-12-07$' || fail "notes finalized before update"
	commit_update "$dir"
	workflow_step "Finalize release notes" "$dir"
	[ "$(git -C "$dir/work" rev-parse origin/update^)" = "$(cat "$dir/runner/release-history-base")" ] || fail "extra commit on update"
	[ "$(git -C "$dir/work" log -1 --format=%s origin/update)" = 'Bump version 101' ] || fail "wrong update commit"
	[ "$(git --git-dir="$dir/origin.git" for-each-ref --format='%(refname)' refs/heads | wc -l)" -eq 2 ] || fail "unexpected branch after publication"
	if ! git -C "$dir/work" log -1 --format=%s origin/main |
		grep -Fxq 'Publish release notes for Build No. 101 [skip CI]'; then
		fail "release notes commit message did not use the release name"
	fi
	git -C "$dir/work" show origin/main:release-notes.md | grep -q '^## Build No. 101 (2026-12-07)$' || fail "published header missing"

	dir="$TEST_DIR/no-notes"
	setup_workflow "$dir"
	publish_update "$dir"
	commit_update "$dir"
	git -C "$dir/work" show origin/update:build.md | grep -q '^Build 101$' || fail "build update not committed without notes"

	dir="$TEST_DIR/legacy-markers"
	setup_workflow "$dir"
	git -C "$dir/work" switch -q update
	printf '{}\n' >"$dir/work/release-notes.pending.json"
	git -C "$dir/work" add release-notes.pending.json
	git -C "$dir/work" commit -q -m 'old marker'
	git -C "$dir/work" push -q origin HEAD:refs/heads/update HEAD:refs/heads/release-notes-guard
	git -C "$dir/work" rev-parse HEAD >"$dir/runner/release-history-base"
	git -C "$dir/work" switch -q main
	workflow_step "Check release notes before publication" "$dir"
	publish_update "$dir"
	commit_update "$dir"
	workflow_step "Finalize release notes" "$dir"
	git -C "$dir/work" cat-file -e origin/update:release-notes.pending.json || fail "old marker was unexpectedly removed"

	dir="$TEST_DIR/first-update"
	setup_workflow "$dir" false
	workflow_step "Check release notes before publication" "$dir"
	publish_update "$dir"
	commit_update "$dir"
	workflow_step "Finalize release notes" "$dir"
	[ "$(git -C "$dir/work" rev-list --count origin/update)" = 1 ] || fail "extra commit on first update"

	dir="$TEST_DIR/concurrent"
	setup_workflow "$dir"
	workflow_step "Check release notes before publication" "$dir"
	edit_main "$dir"
	publish_update "$dir"
	commit_update "$dir"
	expect_failure workflow_step "Finalize release notes" "$dir"
	git -C "$dir/work" show origin/main:release-notes.md | grep -q 'New edit' || fail "concurrent edit lost"

	dir="$TEST_DIR/early-edit"
	setup_workflow "$dir"
	edit_main "$dir"
	expect_failure workflow_step "Check release notes before publication" "$dir"

	dir="$TEST_DIR/changed-update"
	setup_workflow "$dir"
	workflow_step "Check release notes before publication" "$dir"
	publish_update "$dir"
	commit_update "$dir"
	git clone -q -b update "$dir/origin.git" "$dir/other"
	printf 'Concurrent build\n' >"$dir/other/build.md"
	git -C "$dir/other" add build.md
	git -C "$dir/other" -c user.name=Test -c user.email=test@example.invalid commit -q -m 'concurrent update'
	git -C "$dir/other" push -q origin HEAD:refs/heads/update
	workflow_step "Finalize release notes" "$dir"
	git -C "$dir/work" show origin/update:build.md | grep -q '^Concurrent build$' || fail "concurrent update lost"
	git -C "$dir/work" show origin/main:release-notes.md | grep -q '^## Build No. 101 (2026-12-07)$' || fail "notes not finalized after concurrent update"
	echo "PASS: publication and concurrent edits"
}

test_module_version
test_notes
test_history
test_order
test_prepare_notes_output
test_telegram
test_workflow
