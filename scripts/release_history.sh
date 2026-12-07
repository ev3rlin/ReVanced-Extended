#!/usr/bin/env bash

set -euo pipefail

if [ "$#" -ne 5 ]; then
	echo "Usage: release_history.sh HISTORY VERSION CHANGELOG OUTPUT NEXT_HISTORY" >&2
	exit 1
fi

history=$1
version=$2
changelog=$3
output=$4
next_history=$5

if [[ ! $version =~ ^[0-9]+$ ]]; then
	echo "Invalid release version: $version" >&2
	exit 1
fi

jq -s --arg version "$version" --rawfile changelog "$changelog" '
	if length != 1 or (.[0] | type) != "array" then
		error("Release history must be a single array")
	else .[0] end
	| if all(.[];
		type == "object" and
		(.version | type == "string" and test("^[0-9]+$")) and
		(.changelog | type == "string")
	) and (map(.version) | length == (unique | length)) then .
	else error("Invalid or duplicate release history entry") end
	| ([{version: $version, changelog: $changelog}] +
		[.[] | select(.version != $version)])[:50]
' "$history" >"$next_history"

jq -r '
	map("## Build No. \(.version)\n\n" +
		(.changelog | sub("^\\s+"; "") | sub("\\s+$"; "")))
	| join("\n\n") | sub("\\s+$"; "")
' "$next_history" >"$output"
