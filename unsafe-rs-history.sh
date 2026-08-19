#!/usr/bin/env bash
# Count occurrences of the `unsafe` keyword in .rs files at every commit on the
# first-parent line of the given ref, oldest first.
#
# Deliberately grep-style, not a Rust parse: `git grep -o -w unsafe` counts the
# bare word wherever it appears, so `// unsafe` in a comment counts while
# `unsafe_cell` does not.
#
# Usage: ./unsafe-rs-history.sh [end-ref] [start-ref] > unsafe-rs-history.csv
set -euo pipefail

END_REF="${1:-HEAD}"
# Default start: the commit that first introduced any .rs file. Everything
# older has no .rs files at all, so the walk stops there.
START_REF="${2:-$(git log --first-parent --reverse --diff-filter=A --format=%H "$END_REF" -- '*.rs' | awk "NR==1")}"
START_SHA=$(git rev-parse "$START_REF")

count_unsafe() { { git grep -I -h -o -w -e unsafe "$1" -- '*.rs' || true; } | wc -l; }
count_files()  { git ls-tree -r --name-only "$1" | grep -c '\.rs$' || true; }
count_lines()  { { git grep -I -c -e '' "$1" -- '*.rs' || true; } | awk -F: '{s+=$NF} END {print s+0}'; }

echo "commit,date,rs_files,rs_lines,unsafe_count,subject"

git rev-list --first-parent --reverse "$END_REF" | sed -n "/^$START_SHA\$/,\$p" |
{
  prev_files=""; prev_lines=""; prev_unsafe=""
  while read -r c; do
    # Reuse the first parent's numbers when the commit touched no .rs file.
    if [ -n "$prev_unsafe" ] && [ -z "$(git diff --name-only "$c^" "$c" -- '*.rs')" ]; then
      files=$prev_files; lines=$prev_lines; unsafe=$prev_unsafe
    else
      files=$(count_files "$c"); lines=$(count_lines "$c"); unsafe=$(count_unsafe "$c")
    fi
    prev_files=$files; prev_lines=$lines; prev_unsafe=$unsafe
    date=$(git log -1 --format=%cI "$c")
    subject=$(git log -1 --format=%s "$c" | tr -d '\r' | sed 's/"/""/g')
    printf '%s,%s,%s,%s,%s,"%s"\n' "$c" "$date" "$files" "$lines" "$unsafe" "$subject"
  done
}
