// From the repository root: node web/build.mjs
import {execFileSync} from 'node:child_process';
import {readFileSync, writeFileSync, mkdirSync} from 'node:fs';
import {join} from 'node:path';
import {homedir} from 'node:os';
import {Script} from 'node:vm';

const read = path => readFileSync(path, 'utf8');
const lib = join(process.env.MOON_HOME || join(homedir(), '.moon'), 'lib', 'core');
execFileSync('moon', ['build', 'web', '--release', '--target', 'js', '--deny-warn'], {stdio:'inherit'});
const js = read('_build/js/release/build/web/web.js');
const version = read('moon.mod').match(/^version\s*=\s*"([\d.]+)"/m)[1];
for (const name of ['compare','materials','dispatch','audit','recheck','alternatives']) {
  if (!js.includes('exports.'+name)) throw Error('Missing bridge export '+name);
}
const notices = ['PackLedger',read('LICENSE'),'MoonBit Core',read(join(lib,'LICENSE')),read(join(lib,'NOTICE'))].join('\n');
// Explicit allow-list. Never include an operator's files in a public build.
const samples = Object.fromEntries([
  'orders/orders','orders/staged','orders/verified','orders/exceptions',
  'inventory/catalog','inventory/book','inventory/counted',
  'dispatch/orders','dispatch/events',
].map(key => [key, read('examples/'+key+'.csv').replaceAll('\r\n','\n')]));
const chunks = {
  MOONBIT_CORE: js,
  ILLUSTRATIONS: read('web/illustrations.js'),
  UI_SHARED: read('web/ui.js'),
  CONVERSION: read('web/conversion.js'),
  MATERIALS: read('web/materials.js'),
  ALTERNATIVES: read('web/alternatives.js'),
  FIXTURES:'const fixtures = Object.freeze(' + JSON.stringify(samples).replaceAll('<','\\u003c') + ');',
  DESK_ART:read('web/desk-art.js'),
  DATASETS:read('web/datasets.js'),
  INPUTS:read('web/inputs.js'),
  REVIEW:read('web/review.js'),
  RECOUNT:read('web/recount.js'),
  DISPATCH:read('web/dispatch.js'),
  BOOT: read('web/boot.js'),
};
let html = read('web/template.html')
  .replace('@@VERSION@@', version)
  .replace('/* STYLE */', () => read('web/style.css')+'\n'+read('web/ledger.css'))
  .replace('<!-- NOTICES -->', () => notices.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;'));
for (const [name, source] of Object.entries(chunks)) {
  const token = '// ' + name;
  if (!html.includes(token) || /<\/script/i.test(source)) throw Error('Invalid section ' + name);
  html = html.replace(token, () => source);
}
new Script(html.split('<script>')[1].split('</script>')[0], {filename:'PackLedger.html'});
mkdirSync('_build/offline', {recursive:true});
writeFileSync('_build/offline/PackLedger.html', html);
console.log('Built _build/offline/PackLedger.html');
