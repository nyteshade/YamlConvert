#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# The -Xcxx define mirrors build-app.sh EXACTLY and is REQUIRED here too: without
# it, toml++ (in TOMLKit's CTOML target) keeps its internal asserts live, and any
# test that feeds malformed/partial TOML to the parser will abort() the whole test
# process instead of throwing a catchable error. Always run the suite through this
# script so tests validate the same configuration we ship.
#
# Do NOT substitute -DNDEBUG here: under NDEBUG, toml++'s TOML_ASSERT_ASSUME lowers
# to __builtin_assume(expr), which is undefined behavior precisely on the malformed
# input we care about. Neutralizing TOML_ASSERT to a no-op (without NDEBUG) keeps
# the parser's real error path intact, so TOMLKit throws a catchable Swift error.
exec swift test -Xcxx '-DTOML_ASSERT(expr)=' "$@"
