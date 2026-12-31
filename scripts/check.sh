#!/bin/sh
# Run from the repository root. See .github/workflows/ci.yml for the hosted run.
set -eu
moon version --all
moon fmt --check
moon check --target all --deny-warn
moon build --target all --deny-warn
moon test --target all --deny-warn
sh scripts/integration.sh
