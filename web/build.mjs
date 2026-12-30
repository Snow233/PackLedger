// From the repository root: node web/build.mjs
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { homedir } from 'node:os';

const read = path => readFileSync(path, 'utf8');
const lib = join(process.env.MOON_HOME || join(homedir(), '.moon'), 'lib', 'core');
execFileSync('moon', ['build', 'web', '--release', '--target', 'js', '--deny-warn'], {stdio:'inherit'});
const js = read('_build/js/release/build/web/web.js');
if (!js.includes('exports.compare') || /<\/script/i.test(js)) throw Error('Unexpected MoonBit bundle');
const notices = ['PackLedger',read('LICENSE'),'MoonBit Core',read(join(lib,'LICENSE')),read(join(lib,'NOTICE'))].join('\n');
const html = read('web/template.html')
  .replace('// MOONBIT_CORE', () => js)
  .replace('<!-- NOTICES -->', () => notices.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;'));
mkdirSync('_build/offline', {recursive:true});
writeFileSync('_build/offline/PackLedger.html', html);
console.log('Built _build/offline/PackLedger.html');
