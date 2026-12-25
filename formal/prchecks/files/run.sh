#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
main=$CHECK_MAIN
pr=$CHECK_PR
(cd "$here" && lean --version)
(cd "$here" && lean Fallback.lean)
# Negative proof control: weakening the conclusion must be rejected by the kernel.
sed 's/fallback (observed true unknown) true = .stock/fallback (observed true unknown) true = .reject/' "$here/Fallback.lean" > "$here/Negative.lean"
if (cd "$here" && lean Negative.lean) > "$here/negative.log" 2>&1; then
  echo 'FAIL: negative proof control unexpectedly accepted' >&2; exit 1
fi
rm "$here/Negative.lean"
tmp=$(mktemp -d "$here/archive.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
for label in main pr; do
  mkdir "$tmp/$label"
  revision=$main
  [[ $label != pr ]] || revision=$pr
  git archive "$revision" site | tar -x -C "$tmp/$label"
  node "$here/replay.mjs" "$tmp/$label" "$label"
done | tee "$here/replay.log"
