#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
repo=$(git rev-parse --show-toplevel)
here=$(cd "$(dirname "$0")" && pwd)
exec python3 "$here/check.py" "$repo" "$here"
