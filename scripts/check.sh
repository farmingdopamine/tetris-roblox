#!/usr/bin/env bash
set -euo pipefail

project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_root"

require_tool() {
	if ! command -v "$1" >/dev/null 2>&1; then
		printf 'error: required tool not found: %s\n' "$1" >&2
		printf 'Install the project toolchain with `rokit install`.\n' >&2
		exit 1
	fi
}

for tool in stylua selene lune rojo; do
	require_tool "$tool"
done

printf '%s\n' 'Checking formatting...'
stylua --check src tests

printf '%s\n' 'Linting...'
selene src tests

printf '%s\n' 'Running Lune tests...'
test_files=(tests/*.luau)
if [[ ! -e "${test_files[0]}" ]]; then
	printf '%s\n' 'error: no Lune test files found in tests/' >&2
	exit 1
fi

for test_file in "${test_files[@]}"; do
	printf 'Running %s...\n' "$test_file"
	lune run "$test_file"
done

printf '%s\n' 'Building Rojo project...'
build_output="$(mktemp "${TMPDIR:-/tmp}/tetris-roblox-check.XXXXXX.rbxlx")"
trap 'rm -f "$build_output"' EXIT
rojo build default.project.json --output "$build_output"

printf '%s\n' 'All checks passed.'
