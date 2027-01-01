#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
tests="$root/Tests"

if [ "$#" -eq 0 ]; then
  printf 'usage: %s <Domain>...\ndomains:\n' "$0" >&2
  ls -p "$tests/Engine" "$tests" | sed -n 's|^\(.*\)/$|  \1|p' | grep -vx -e '  Engine' -e '  Support' >&2
  exit 2
fi

# Prints the test target that Package.swift puts a folder of Tests/Engine into.
engine_target() {
  group=$(sed -n "s/.*(name: \"\([^\"]*\)\", folders: \[.*\"$1\".*/\1/p" "$root/Package.swift")
  if [ -n "$group" ]; then
    printf '%s\n' "$group"
  elif grep -q "^let ungroupedFolders.*\"$1\"" "$root/Package.swift"; then
    printf 'EngineTests\n'
  fi
}

# One line for each suite: its target, then its name.
selected=""
for domain in "$@"; do
  folder="$tests/Engine/$domain"
  if [ -n "$domain" ] && [ -d "$folder" ]; then
    target=$(engine_target "$domain")
  else
    folder="$tests/$domain"
    target="${domain}Tests"
  fi
  if [ -z "$domain" ] || [ ! -d "$folder" ]; then
    printf 'no test folder for domain "%s"\n' "$domain" >&2
    exit 2
  fi
  if [ -z "$target" ]; then
    printf 'no test target for domain "%s" in Package.swift\n' "$domain" >&2
    exit 2
  fi
  found=$(find "$folder" -name '*Tests.swift' -exec basename {} .swift \; | sed "s/^/$target /")
  if [ -z "$found" ]; then
    printf 'no test suites in domain "%s"\n' "$domain" >&2
    exit 2
  fi
  selected="$selected$found
"
done

cd "$root"
status=0
for target in $(printf '%s' "$selected" | cut -d ' ' -f 1 | sort -u); do
  suites=$(printf '%s' "$selected" | sed -n "s/^$target //p" | sort -u | paste -sd '|' -)
  swift test --jobs 4 --enable-swift-testing --disable-xctest \
    --test-product "$target" --filter "^$target\\.($suites)/" || status=1
done
exit "$status"
