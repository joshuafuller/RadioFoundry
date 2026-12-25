#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
P=$(cd "$(dirname "$0")" && pwd)
RF=$(pwd)
: "${CHECK_MAIN:?Set CHECK_MAIN to the main commit} "
: "${CHECK_PR:?Set CHECK_PR to the PR commit} "
: "${CBMC:?Set CBMC to an absolute checker executable} "
: "${RFOUNDRY_THIRD_PARTY:?Set RFOUNDRY_THIRD_PARTY to the shared dependency directory} "
[[ "$CBMC" = /* && -x "$CBMC" ]]
T=$(mktemp -d "$P/.tmp.XXXXXXXX")
trap 'rm -rf "$T"' EXIT
exec > >(tee "$P/run.log") 2>&1
printf 'main=%s\npr2247=%s\n' "$(git rev-parse "$CHECK_MAIN^{commit}")" "$(git rev-parse "$CHECK_PR^{commit}")"
git archive "$CHECK_PR" -- AUTHORS tools core drivers hal tests/host platform/stm32f4/THIRD_PARTY | tar -x -C "$T"
mkdir -p "$T/formal/operator"
# Adapt the shared fixture only in the disposable archive.
python3 - "$RF/formal/operator/host.mk" "$T/formal/operator/host.mk" <<'PYHOST'
from pathlib import Path
import sys
text = Path(sys.argv[1]).read_text()
text = text.replace('$(UIAPP)) $(CORE)/input/input_engine.c)',
                    '$(UIAPP)) $(CRC16) $(CORE)/input/input_engine.c)')
text = text.replace('flags := $(UIFLAGS)',
                    'flags := $(filter-out -DCONFIG_BT=1,$(UIFLAGS))')
Path(sys.argv[2]).write_text(text)
PYHOST
cp "$RF/formal/operator/operator.c" "$T/tests/host/operator.c"
cp "$P/levels.c" "$T/tests/host/levels.c"
sed 's/^int main(/int operator_main(/' "$T/tests/host/operator.c" > "$T/tests/host/operator_fixture.h"
# Reuse the fixture across the pre/post ui_app_init signature.
if grep -q 'ui_app_init(const radio_view_t' "$T/core/ui/ui_app.h"; then
 sed -i 's/ui_app_init();/ui_app_init(\&snapshot);/' "$T/tests/host/operator_fixture.h"
fi
cat > "$T/formal/operator/levels.mk" <<'MAKE'
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
include $(dir $(lastword $(MAKEFILE_LIST)))host.mk
$(obj)/levels: levels.c radioCoreTest.c $(addprefix $(obj)/,$(addsuffix .o,$(notdir $(parts))))
	$(CC) $(flags) -Wl,--gc-sections,--wrap=gfx_text,--wrap=dmr_call_configure,--wrap=codeplug_set_channel,--wrap=codeplug_channel_name -o $@ levels.c $(filter %.o,$^) -lm
MAKE
make -s -j4 -C "$T/tests/host" -f "$T/formal/operator/levels.mk" out/proof/levels > "$P/build.log" 2>&1
for mono in 0 1; do "$T/tests/host/out/proof/levels" "$mono" > "$P/native-$mono.log"; done
python3 "$P/extract.py" "$T/core/ui/ui_dual.c" "$T/proof.c"
(ulimit -v 2800000; "$CBMC" "$T/proof.c" --unwind 5 --unwinding-assertions --bounds-check --pointer-check) > "$P/proof.log" 2>&1
grep -q 'VERIFICATION SUCCESSFUL' "$P/proof.log"
python3 "$P/extract.py" "$T/core/ui/ui_dual.c" "$T/mutant.c" mutant
set +e
(ulimit -v 2800000; "$CBMC" "$T/mutant.c" --unwind 5 --unwinding-assertions --bounds-check --pointer-check --trace) > "$P/mutant.log" 2>&1
status=$?
set -e
[[ $status == 10 ]]
grep -q 'VERIFICATION FAILED' "$P/mutant.log"
printf 'PASS native color/mono sequences; extracted production function proof; unvisited-power mutant rejected\n'
