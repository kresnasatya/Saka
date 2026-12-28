#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
tests="$root/Tests/SakaTests"

if [ "$#" -eq 0 ]; then
  printf 'usage: %s <Domain>...\ndomains:\n' "$0" >&2
  ls -p "$tests" | sed -n 's|^\(.*\)/$|  \1|p' | grep -vx '  Support' >&2
  exit 2
fi

suites=""
for domain in "$@"; do
  if [ -z "$domain" ] || [ ! -d "$tests/$domain" ]; then
    printf 'no test folder for domain "%s"\n' "$domain" >&2
    exit 2
  fi
  found=$(find "$tests/$domain" -name '*Tests.swift' -exec basename {} .swift \; | sort | paste -sd '|' -)
  if [ -z "$found" ]; then
    printf 'no test suites in domain "%s"\n' "$domain" >&2
    exit 2
  fi
  suites="${suites:+$suites|}$found"
done

cd "$root"
exec swift test --disable-xctest --filter "\\.($suites)/"
