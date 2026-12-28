#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
tests="$root/Tests"

if [ "$#" -eq 0 ]; then
  printf 'usage: %s <Domain>...\ndomains:\n' "$0" >&2
  ls -p "$tests/Engine" "$tests" | sed -n 's|^\(.*\)/$|  \1|p' | grep -vx -e '  Engine' -e '  Support' >&2
  exit 2
fi

suites=""
for domain in "$@"; do
  folder="$tests/Engine/$domain"
  if [ ! -d "$folder" ]; then
    folder="$tests/$domain"
  fi
  if [ -z "$domain" ] || [ ! -d "$folder" ]; then
    printf 'no test folder for domain "%s"\n' "$domain" >&2
    exit 2
  fi
  found=$(find "$folder" -name '*Tests.swift' -exec basename {} .swift \; | sort | paste -sd '|' -)
  if [ -z "$found" ]; then
    printf 'no test suites in domain "%s"\n' "$domain" >&2
    exit 2
  fi
  suites="${suites:+$suites|}$found"
done

cd "$root"
exec swift test --jobs 4 --enable-swift-testing --disable-xctest --filter "\\.($suites)/"
