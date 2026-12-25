#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
repo=$(pwd)
ref=$CHECK_PR
mkdir -p "$here/evidence"
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
ulimit -v 2900000
ulimit -t 180
sha=$(git -C "$repo" rev-parse "$ref")
printf '# SPDX-License-Identifier: MIT\n# Copyright (c) 2026 The RadioFoundry Authors\nsource=%s\ncbmc=%s\n' "$sha" "$("$CBMC" --version)" > "$here/evidence/result.txt"
git -C "$repo" archive "$sha" core/radio/xband.c core/radio/xband.h core/radio/radio_sm.c | tar -x -C "$scratch"
python3 - "$scratch" <<'PY'
import pathlib,sys
root=pathlib.Path(sys.argv[1]);src=(root/'core/radio/radio_sm.c').read_text()
functions=[]
for name in ['xband_unkey','xband_can','xband_key','xband_service','xband_request']:
    import re
    match=re.search(r'^static (?:void|bool) '+name+r'\([^;]*?\)\n\{',src,re.M)
    if not match: raise SystemExit('missing function: '+name)
    start=match.start();pos=match.end();depth=1
    # These functions contain no braces in strings or block comments.
    while depth:
        if src[pos]=='{':depth+=1
        elif src[pos]=='}':depth-=1
        pos+=1
    functions.append(src[start:pos])
(root/'sm_extract.inc').write_text('// SPDX-License-Identifier: MIT\n// Copyright (c) 2026 The RadioFoundry Authors\nstatic void xband_request(radio_sm_t *, int32_t, uint32_t);\n'+'\n'.join(functions)+'\n')
engine=root/'core/radio/xband.c'
text=engine.read_text();needle='return end(x, XBAND_END_TIMEOUT, now);'
assert text.count(needle)==1
(root/'mutant.c').write_text(text.replace(needle,'return XBAND_NONE;'))
PY
cc -std=gnu11 -Wall -Wextra -Werror -I"$scratch/core/radio" "$here/proof.c" "$scratch/core/radio/xband.c" -o "$scratch/replay"
"$scratch/replay" | tee -a "$here/evidence/result.txt"
cc -std=gnu11 -Wall -Wextra -Werror -I"$scratch" -I"$scratch/core/radio" "$here/interaction.c" "$scratch/core/radio/xband.c" -o "$scratch/interaction"
"$scratch/interaction" | tee -a "$here/evidence/result.txt"
args=(--bounds-check --pointer-check --signed-overflow-check --unwind 9 --unwinding-assertions -I "$scratch/core/radio")
for property in proof_timeout proof_events; do
    "$CBMC" "${args[@]}" "$here/proof.c" "$scratch/core/radio/xband.c" --function "$property" > "$scratch/$property.log" 2>&1
    tail -n 3 "$scratch/$property.log" | tee -a "$here/evidence/result.txt"
done
set +e
"$CBMC" "${args[@]}" "$here/proof.c" "$scratch/mutant.c" --function proof_timeout > "$scratch/mutant.log" 2>&1
rc=$?
set -e
if [[ $rc != 10 ]] || ! rg -q 'timeout unkeys at its exact deadline.*FAILURE' "$scratch/mutant.log"; then
    cat "$scratch/mutant.log";echo 'sensitivity control did not fail as intended';exit 1
fi
grep -E 'timeout unkeys at its exact deadline|VERIFICATION FAILED' "$scratch/mutant.log" | tee -a "$here/evidence/result.txt"
printf 'PASS: native replay, actual C bounded proofs, failing timeout sensitivity control\n' | tee -a "$here/evidence/result.txt"
