// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
import assert from 'node:assert/strict';
import { pathToFileURL } from 'node:url';
const [root, revision] = process.argv.slice(2);
const load = (file) => import(pathToFileURL(`${root}/site/${file}`));
const { empty, encode, newChannel, decode } = await load('static/js/codeplug/model.js');
const { TFTP_SIZE, CodeplugImage } = await load('static/js/codeplug/image.js');
const detection = await load('static/js/codeplug/detect.js');
const { openFile } = await load('static/js/editor/files.js');
const { makeBundle } = await load('static/js/flasher/backup.js');
const { convertersFor } = await load('static/js/flasher/codeplug.js');
const { Stock } = await load('tests/stockfix.mjs');
const stale = new Stock('tyt-uv380');
stale.channel(1, { name: 'STALE STOCK', mode: 'fm', rx: 146520000 });
assert.equal(detection.classify(stale.b).layout, 'tyt-uv380');
// Deliberately synthetic board mapping, matching the documented nonzero base contract.
const base = 0x700000;
const board = { id: 'synthetic-offset', codeplug: { base, end: base + 0x100000 } };
const radios = [board];
const recoveredNames = (image) => decode(image).channels.map(c => c.name);
let cases = 0;
for (const raw of ['openfw', 'unknown', 'blank']) {
  const m = empty();
  if (raw !== 'blank') for (let i = 1; i <= 8; i++)
    m.channels.push({ ...newChannel(m), number: i, name: raw === 'unknown' ? '' : `CURRENT RF ${i}` });
  const image = raw === 'blank' ? new Uint8Array(TFTP_SIZE).fill(255) : encode(m).bytes;
  for (const length of [0x9000, TFTP_SIZE - 1, TFTP_SIZE]) {
    const part = image.subarray(0, length);
    assert.equal(detection.classify(part).layout, raw, `${revision}: fixture raw classification`);
    const bytes = new Uint8Array(base + length).fill(255);
    bytes.set(stale.b); bytes.set(part, base);
    if (revision === 'pr') {
      const at = detection.locate(bytes, detection.codeplugPlaces(radios, board.id));
      assert.equal(at.layout, length < TFTP_SIZE ? 'blank' : raw);
      assert.equal(at.base, base);
    }
    // An interrupted partial read: real bundle metadata flags this as incomplete.
    const zip = await makeBundle({ radio: { board: board.id }, firmware_now: { kind: 'rfoundry' } },
      [{ file: 'data.bin', what: 'spi-flash', addr: 0, data: bytes, complete: false }]);
    let editor, tools;
    try {
      const f = await openFile('synthetic.zip', zip, { radios });
      editor = { result: f.kind, names: recoveredNames(f.image) };
    } catch (e) { editor = { error: e.code || e.message }; }
    try {
      const out = await convertersFor('rfoundry-backup')[0].convert(zip, 'synthetic.zip', radios);
      tools = { result: 'image', names: recoveredNames(CodeplugImage.from(out.data)) };
    } catch (e) { tools = { error: e.code || e.message }; }
    if (revision === 'main' || length < TFTP_SIZE || raw === 'blank') {
      assert.deepEqual(editor, { result: 'converted', names: ['STALE STOCK'] });
      assert.deepEqual(tools, { result: 'image', names: ['STALE STOCK'] });
    } else if (raw === 'unknown') {
      assert.equal(editor.error, 'backup_no_codeplug');
      assert.equal(tools.error, 'no_spi');
    } else {
      assert.deepEqual(editor, { result: 'image', names: m.channels.map(c => c.name) });
      assert.deepEqual(tools, { result: 'image', names: m.channels.map(c => c.name) });
    }
    console.log(JSON.stringify({ revision, raw, length, incomplete: true, editor, tools }));
    cases++;
  }
}
console.log(`${revision}: ${cases} actual opener/converter cases passed`);
