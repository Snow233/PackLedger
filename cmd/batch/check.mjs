// Run from the project root after building both targets. No package install.
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

const cli = '_build/js/debug/build/cmd/batch/batch.js';
const native = '_build/native/debug/build/cmd/batch/batch.exe';
const file = 'cmd/batch/example.json';
const text = readFileSync(file, 'utf8');

function call(argv, status, input = '') {
  const [command, ...args] = argv;
  const result = spawnSync(command, args, {
    input, encoding: 'utf8', maxBuffer: 8 * 1024 * 1024
  });
  assert.ifError(result.error);
  assert.equal(result.status, status, result.stderr);
  return JSON.parse(result.stdout);
}

const js = [process.execPath, cli];
const mixed = call([...js, '--file', file], 1);
assert.equal(mixed.accepted, 2);
assert.equal(mixed.blocked, 2);
assert.equal(mixed.rows[1].error.shortfall, 4);
const docs = readFileSync('cmd/batch/README.md','utf8');
const rowExample = docs.match(/^```json\n(.*?)\n```$/ms);
assert.ok(rowExample, 'Missing JSON example in the batch command reference');
assert.deepEqual(mixed.rows[1], JSON.parse(rowExample[1]));
assert.equal(mixed.rows[2].error.field, 'cases');
assert.deepEqual(call([...js, '-'], 1, text), mixed);
assert.deepEqual(call([...js, text], 1), mixed);
assert.deepEqual(call([native, text], 1), mixed);
assert.equal(call([...js, '-'], 2, Buffer.from([255])).error.code, 'input');
assert.equal(call([...js, '--file', file + '.missing'], 2).error.code, 'input');
assert.equal(call([native, '[]'], 2).error.code, 'invalid_batch');

const orders = JSON.parse(text);
const valid = JSON.stringify([orders[0]]);
assert.deepEqual(call([...js, valid], 0), call([native, valid], 0));

// An early process.exit(1) can truncate stdout when it is a pipe.
const many = JSON.stringify(Array(1024).fill(orders).flat());
const report = call([...js, '-'], 1, many);
assert.equal(report.rows.length, 4096);
assert.equal(report.rows.at(-1).row, 4096);
assert.equal(report.accepted, 2048);
console.log('Batch CLI verified across JS and native, including 4096 piped rows.');
