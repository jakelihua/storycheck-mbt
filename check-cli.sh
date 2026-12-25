#!/bin/sh
set -eu
cd "$(dirname "$0")"
check() {
  expected=$1
  match=$2
  shift 2
  status=0
  output=$(moon run . -- "$@") || status=$?
  if [ "$status" != "$expected" ] || ! printf '%s\n' "$output" | grep -Fq -- "$match"; then
    printf 'Expected status %s containing %s; got %s and %s\n' "$expected" "$match" "$status" "$output" >&2
    exit 1
  fi
}
good=$(cat examples/fixed.json)
bad=$(cat examples/trap.json)
check 0 OK "$good"
check 1 'UNREACHABLE_END 灯塔' "$bad"
check 0 '[]' --json "$good"
check 1 '["NO_EXIT' --json "$bad"
check 2 '["INVALID_JSON' --json '{'
check 2 INVALID_JSON '{"start":"a","start":"b","nodes":{},"endings":[]}'
check 0 'ENDING 码头 -> 山洞 -> 石门 -> 灯塔' --paths "$good"
check 0 'REACHABLE 5/5 ENDINGS 2 TRAPPED 0' --stats "$good"
check 1 'CYCLE 山洞 -> 石门 -> 山洞' --cycles "$bad"
check 0 '"石门" -> "灯塔";' --dot "$good"
check 1 'NO_EXIT' --dot "$bad"
check 2 Usage --unknown "$good"
echo '12 CLI checks passed'
