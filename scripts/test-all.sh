#!/bin/sh
# Builds every test target once, then runs them at the same time, each in a process of its own.
# JOBS=4 scripts/test-all.sh runs at most four at a time.
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
jobs=${JOBS:-$(getconf _NPROCESSORS_ONLN)}

case "$jobs" in
  ''|*[!0-9]*|0)
    printf 'JOBS must be a positive integer, got %s\n' "$jobs" >&2
    exit 2
    ;;
esac

cd "$root"

# The slowest targets start first. A target that is not named here runs after them.
targets=$(
  {
    printf '%s\n' SlowTests ScriptingTests PageTests LayoutTests
    sed -n 's/.*name: "\([A-Za-z]*Tests\)".*/\1/p' Package.swift
  } | awk '!seen[$0]++'
)

# One line for each process: its name, its target, and which tests it runs.
# The last part of a split target skips what the others run, so a new suite is never left out.
parts() {
  for target in $targets; do
    case "$target" in
      SlowTests)
        echo "SlowTests-spacing SlowTests --filter ^SlowTests[.]RandomSpacingTests/"
        echo "SlowTests-rest SlowTests --skip ^SlowTests[.]RandomSpacingTests/"
        ;;
      ScriptingTests)
        echo "ScriptingTests-A-M ScriptingTests --filter ^ScriptingTests[.][A-M]"
        echo "ScriptingTests-rest ScriptingTests --skip ^ScriptingTests[.][A-M]"
        ;;
      *)
        echo "$target $target"
        ;;
    esac
  done
}

swift build --build-tests --jobs 4 --enable-swift-testing --disable-xctest

logs=$(mktemp -d "${TMPDIR:-/tmp}/saka-tests.XXXXXX")
export logs

# The processes only read the build folder, so they do not need its lock.
if parts | xargs -P "$jobs" -L 1 sh -c '
  name=$1
  target=$2
  shift 2
  log="$logs/$name.log"
  if swift test --skip-build --ignore-lock --enable-swift-testing --disable-xctest --test-product "$target" "$@" >"$log" 2>&1; then
    result=passed
  else
    result=FAILED
  fi
  summary=$(sed -n "s/.*Test run with \(.*\)/\1/p" "$log" | tail -n 1)
  if [ -z "$summary" ]; then
    result=FAILED
    summary="stopped before the end: $(tail -n 3 "$log")"
  fi
  printf "%s  %s: %s\n" "$result" "$name" "$summary"
  if [ "$result" = FAILED ]; then
    grep -E "recorded an issue|Fatal error" "$log" || true
    exit 1
  fi
' run-part; then
  cat "$logs"/*.log | sed -n 's/.*Test run with \([0-9]*\) tests* .*/\1/p' | awk '{ total += $1 } END { print "All " total " tests passed." }'
  rm -r "$logs"
else
  printf 'Some tests failed. Logs: %s\n' "$logs" >&2
  exit 1
fi
