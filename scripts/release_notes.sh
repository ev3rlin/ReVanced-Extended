#!/usr/bin/env bash

set -euo pipefail

if [ "$#" -ne 5 ]; then
	echo "Usage: release_notes.sh NOTES VERSION OUTPUT UPDATED GUARD" >&2
	exit 1
fi

notes=$1
version=$2
output=$3
updated=$4
guard=$5

if [[ ! $version =~ ^[0-9]+$ ]]; then
	echo "Invalid release version: $version" >&2
	exit 1
fi

: >"$output"
: >"$updated"
draft_date=""
has_header=false
has_text=false

while true; do
	line=""
	if IFS= read -r line; then
		ending=$'\n'
	elif [ -n "$line" ]; then
		ending=""
	else
		break
	fi
	if [[ $line == *$'\r' ]]; then
		line=${line%$'\r'}
		ending=$'\r'$ending
	fi

	if [[ $line == '##'* && $line != '###'* ]]; then
		if [ -n "$draft_date" ] && [ "$has_text" = false ]; then
			echo "Release note for $draft_date has no text" >&2
			exit 1
		fi
		draft_date=""
		if [[ $line =~ ^##\ ([0-9]{4}-[0-9]{2}-[0-9]{2})$ ]]; then
			entry_date=${BASH_REMATCH[1]}
			draft_date=$entry_date
			has_text=false
			line="## Build No. $version ($entry_date)"
		elif [[ $line =~ ^##\ Build\ No\.\ [0-9]+\ \(([0-9]{4}-[0-9]{2}-[0-9]{2})\)$ ]]; then
			entry_date=${BASH_REMATCH[1]}
		else
			echo "Invalid release note header: $line" >&2
			exit 1
		fi
		if [[ $entry_date == 0000-* ]] || ! date -u -d "$entry_date" '+%Y-%m-%d' >/dev/null 2>&1; then
			echo "Invalid release note date: $entry_date" >&2
			exit 1
		fi
		has_header=true
	elif [ "$has_header" = false ]; then
		if [[ $line =~ [^[:space:]] ]]; then
			echo "Release note text must follow a dated header" >&2
			exit 1
		fi
	elif [ -n "$draft_date" ] && [[ $line =~ [^[:space:]] ]]; then
		printf '%s\n' "$line" >>"$output"
		has_text=true
	fi

	printf '%s%s' "$line" "$ending" >>"$updated"
done <"$notes"

if [ -n "$draft_date" ] && [ "$has_text" = false ]; then
	echo "Release note for $draft_date has no text" >&2
	exit 1
fi

jq -n --arg version "$version" --rawfile original "$notes" --rawfile published "$updated" \
	'{version: $version,
	  original: ($original | gsub("\r\n?"; "\n")),
	  published: ($published | gsub("\r\n?"; "\n"))}' >"$guard"
