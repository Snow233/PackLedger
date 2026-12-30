// Exercise the actual compiled bridge embedded in the offline artifact.
import {readFileSync} from 'node:fs';
import {createRequire} from 'node:module';
import assert from 'node:assert/strict';

const js = '../_build/js/release/build/web/web.js';
const {compare} = createRequire(import.meta.url)(js);
const source = readFileSync(new URL(js, import.meta.url), 'utf8');
const page = readFileSync('_build/offline/PackLedger.html', 'utf8');
assert.ok(page.includes(source));
assert.ok(!page.includes('// MOONBIT_CORE'));
assert.doesNotMatch(page, /<script[^>]+src=|<link[^>]+href=/i);
const run = (...values) => JSON.parse(compare(...values.map(String)));
let tests = 0;
for (let n = 0; n <= 20; n++) {
  for (let old = 1; old <= 7; old++) {
    for (let inner = 1; inner <= 4; inner++) {
      for (let boxes = 1; boxes <= 5; boxes++) {
        const staged = 53;
        const r = run(n, old, inner, boxes, staged);
        const before = n * old, size = inner * boxes;
        assert.equal(r.before, before);
        assert.equal(r.size, size);
        assert.equal(r.cases.after, n * size);
        assert.equal(r.cases.delta, n * size - before);
        assert.equal(r.cases.stagedDelta, staged - n * size);
        assert.equal(r.loose.after, before);
        assert.equal(r.loose.stagedDelta, staged - before);
        if (before % size === 0) assert.deepEqual(r.whole, r.loose);
        else assert.deepEqual(r.whole, {remainder:before%size,shortfall:size-before%size});
        tests++;
      }
    }
  }
}
assert.equal(run(20,10,3,4,200).loose.packed, '16 箱 + 2 盒 + 2 件');
for(const n of ['', -1, '2e2', '3.2', ' 2', '2147483648']) {
  assert.ok(run(20,10,3,4,n).error);
}
console.log('Offline comparison verified for ' + tests + ' inputs plus edge cases.');
