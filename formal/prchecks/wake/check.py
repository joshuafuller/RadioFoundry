# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
import pathlib
import os
import subprocess
import sys

repo, here = map(pathlib.Path, sys.argv[1:])
out = here / 'out'
out.mkdir(exist_ok=True)

def git(*args):
    return subprocess.check_output(['git', '-C', str(repo), *args], text=True).strip()

def function(text, signature):
    start = text.index(signature + '\n{')
    brace = text.index('{', start)
    depth = 1
    end = brace + 1
    while depth:
        depth += (text[end] == '{') - (text[end] == '}')
        end += 1
    return text[start:end]

refs = {'main': os.environ['CHECK_MAIN'], 'pr': os.environ['CHECK_PR']}
assert refs['main'].startswith('6296bfea3'), refs
refs['base'] = git('merge-base', refs['main'], refs['pr'])
(out / 'refs.txt').write_text(''.join(f'{k} {v}\n' for k, v in refs.items()))
results = {}
for side, rev in [*refs.items(), ('mutant', refs['pr'])]:
    src = out / side / 'src'
    src.mkdir(parents=True, exist_ok=True)
    archive = subprocess.Popen(['git', '-C', str(repo), 'archive', rev, '--',
                                'LICENSE', 'AUTHORS', 'tools', 'core', 'drivers', 'hal', 'boards',
                                'tests/host', 'platform/stm32f4/THIRD_PARTY'], stdout=subprocess.PIPE)
    subprocess.run(['tar', '-xf', '-', '-C', str(src)], stdin=archive.stdout, check=True)
    archive.stdout.close()
    assert archive.wait() == 0
    call = src / 'core/dmr/call/dmr_call.c'
    text = call.read_text()
    if side == 'mutant':
        # Remove only the second PTT check added by #2259; key restoration remains intact.
        needle = '\t\tptt_check(now_ms);\n\t}\n\tview_update(now_ms);'
        assert text.count(needle) == 1
        text = text.replace(needle, '\t}\n\tview_update(now_ms);')
        call.write_text(text)
    host = src / 'tests/host'
    test = host / 'dmrCallTest.c'
    test.write_text(test.read_text().replace('int main(void)', 'int upstream_main(void)') +
                    '\n' + (here / 'native.c').read_text())
    with (out / side / 'build.log').open('w') as log:
        subprocess.run(['make', '-s', '-C', str(host), 'dmrCallTest'], stdout=log, stderr=log, check=True)
    with (out / side / 'native.log').open('w') as log:
        result = subprocess.run([str(host / 'dmrCallTest')], stdout=log, stderr=log, timeout=30)
    results[side] = result.returncode
    print(side, 'native', result.returncode, flush=True)

# CBMC checks extracted production functions with an abstract failed-wake poll.
# Source callbacks are non-reentrant, the stack is running/configured and no modem fault is present.
text = (out / 'pr/src/core/dmr/call/dmr_call.c').read_text()
assert 'if (!s.data_active)' in function(text, 'static void tx_wakeup(uint32_t now)')
prefix = r'''// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include <assert.h>
#include <stddef.h>
#include <stdbool.h>
#include <stdint.h>
#define RFOUNDRY_PACKET_MODEM 1
#define TR_TX(...) ((void)0)
enum { TX_NONE, TX_DATA, TX_ACCESS };
typedef struct { const char *tag; void (*done)(uint8_t, void *); void *ctx; } dmr_data_source_t;
static unsigned aborts, done_calls, starts, releases, key_restores;
static bool physical_listening;
static void abort_tx(void) { aborts++; }
static struct { void (*tx_abort)(void); } modem = { abort_tx };
static struct {
 bool data_active, data_staged, ptt, ptt_seen, wake_listening, dirty;
 int tx;
 uint32_t now, tx_since;
 dmr_data_source_t data;
 struct { void (*tx_abort)(void); } *unused;
 __typeof__(modem) *modem;
} s;
static bool transmitting(void) { return s.tx != TX_NONE; }
static void done(uint8_t err, void *ctx) { done_calls++; }
static void board_listen(bool listen) {
 physical_listening = listen;
 if (!listen) key_restores++;
}
static void (*wake_listen_fn)(bool) = board_listen;
'''
functions = '\n'.join(function(text, sig) for sig in [
    'static void wake_listen(bool listen)', 'static void data_end(uint8_t err)'])
# The abstract start consumes the PTT edge and retains a pending transmit phase;
# native execution separately checks real tx_ptt_pressed, tx_wakeup and modem behavior.
stubs = r'''
static void tx_ptt_pressed(uint32_t now) {
 if (s.tx == TX_NONE) { starts++; s.tx = TX_ACCESS; }
}
static void tx_ptt_released(void) { releases++; }
'''
ptt = function(text, 'static void ptt_check(uint32_t now_ms)')
suffix = r'''
extern bool nondet_bool(void);
int main(void) {
 s.modem = &modem;
 s.data.done = done;
 s.data_active = true;
 s.data_staged = nondet_bool();
 s.tx = TX_DATA;
 s.wake_listening = physical_listening = nondet_bool();
 bool was_listening = physical_listening;
 for (unsigned i = 0; i < 4; i++) {
  s.ptt = nondet_bool();
  ptt_check(i);
 }
 // A failed data wake leaves the listening flag intact for data_end in #2259.
 bool held = s.ptt;
 data_end(1);
 SECOND_PTT
 assert(done_calls == 1 && aborts == 1);
 assert(!s.data_active && !s.data_staged);
 assert(held ? s.tx == TX_ACCESS : s.tx == TX_NONE);
 assert(starts == (unsigned)held);
 assert(!held || !physical_listening);
 assert(key_restores == (unsigned)(held && was_listening));
 for (unsigned i = 0; i < 4; i++) { s.ptt = held; ptt_check(i); }
 assert(starts == (unsigned)held && done_calls == 1);
}
'''
cbmc = os.environ['CBMC']
for side, second in [('pr', 'ptt_check(5);'), ('mutant', '')]:
    proof = out / side / 'proof.c'
    proof.write_text(prefix + functions + stubs + ptt + suffix.replace('SECOND_PTT', second))
    with (out / side / 'cbmc.log').open('w') as log:
        r = subprocess.run([str(cbmc), str(proof), '--unwind', '6', '--unwinding-assertions',
                            '--bounds-check', '--pointer-check', '--trace'], stdout=log, stderr=log, timeout=60)
    results['cbmc_' + side] = r.returncode
    print(side, 'CBMC', r.returncode, flush=True)
assert results == {'main': 1, 'pr': 0, 'base': 1, 'mutant': 1, 'cbmc_pr': 0, 'cbmc_mutant': 10}, results
(out / 'summary.txt').write_text(str(results) + '\n')
print('PASS: PR meets native and formal handoff invariants; main/base and same-poll mutation rejected.')
