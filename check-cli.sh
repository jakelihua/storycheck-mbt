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

story=$(cat examples/harbor.json)
repair=$(cat examples/harbor-fixed.json)
suite=$(moon run . -- --generate "$story")
check 1 '"witness":[0,1]' --states "$story"
check 1 '"continuation":[["等退潮",3],["折返",1]]' --states "$story"
check 0 '"trapped":0' --states "$repair"
check 1 '"failures":[[1,"NO_EXIT"],[3,"NO_EXIT"]]' --replay "$story" "$suite"
check 0 '"checked":7,"failures":[]' --replay "$repair" "$suite"
check 3 '"status":"UNKNOWN"' --states "$story" 2
check 3 '"status":"UNKNOWN"' --generate "$story" 2
check 3 '"status":"UNKNOWN"' --replay "$story" "$suite" 2
check 2 INVALID --states "$story" -1
check 2 INVALID --states "$story" bad
check 2 INVALID --states "$story" 1.00000000000000001
check 2 INVALID --states "$good"
check 2 INVALID --replay "$story" '{}'
check 1 '"outcome":"DEAD_END"' --states "$(cat examples/trust.json)"
check 0 '"status":"OK"' --states "$(cat examples/trust-fixed.json)"
echo '15 stateful CLI checks passed'

twee=$(cat examples/checkpoint.twee)
rules=$(cat examples/checkpoint.rules.json)
check 0 '"leaves":["站台"]' --twee "$twee"
check 0 '"status":"OK"' --twee-check "$twee"
check 1 '"witness":[0,1]' --twee-check "$twee" "$rules"
check 2 'NO_DECLARED_ENDINGS' --twee-check ':: Start'
check 2 'line 2: broken link' --twee ':: Start
[[missing]]'
check 2 'Usage:' --twee
echo '6 Twee CLI checks passed'
