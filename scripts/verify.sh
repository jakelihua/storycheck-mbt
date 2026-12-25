#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
moon version --all
moon fmt --check
moon check
moon info
git diff --exit-code -- '*.mbti'
moon test
moon test --target js
sh check-cli.sh
sh scripts/build-web.sh
python3 scripts/integration.py
node scripts/differential.mjs
node scripts/benchmark.mjs
python3 scripts/mutations.py
node scripts/ui-test.cjs
