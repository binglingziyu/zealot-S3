#!/bin/sh
# Run from the root of a disposable source tree, before Vite or Rails.
set -eu
dir=extensions/zealot_s3/compat
test ! -e "$dir/assembled" || { echo "Already assembled" >&2; exit 1; }
sha256sum -c "$dir/replacements.sha256"
# An upstream file with the same name can silently win over an engine file.
find extensions/zealot_s3/app -type f | while IFS= read -r file; do
  host=${file#extensions/zealot_s3/}
  if test -e "$host" && ! cut -c67- "$dir/replacements.sha256" | grep -Fxq "$host"; then
    echo "Unexpected host collision: $host" >&2
    exit 1
  fi
done
while read -r hash host; do
  test -s "extensions/zealot_s3/$host" || { echo "Missing replacement: $host" >&2; exit 1; }
done < "$dir/replacements.sha256"
set -- "$dir/access.patch" "$dir/backups.patch" "$dir/downloads.patch" \
  "$dir/locales.patch" "$dir/navigation.patch" "$dir/notifications.patch" "$dir/uploads.patch"
test "$(find "$dir" -name '*.patch' | wc -l)" -eq "$#" || { echo "Review patch list" >&2; exit 1; }
git apply --check "$@"
git apply "$@"
touch "$dir/assembled"
