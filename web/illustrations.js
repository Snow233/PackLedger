// Original isometric drawings. Each group is a representative sample, with
// its full quantity printed separately. Rendering is bounded even at INT_MAX.
const iconPaths = {
  search:'<circle cx="10" cy="10" r="6.5"/><path d="m15 15 6 6"/>',
  upload:'<path d="M3 15v4a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-4M12 4v12m-5-7 5-5 5 5"/>',
  undo:'<path d="M3 10h12a6 6 0 1 1 0 12h-4M8 5l-5 5 5 5" transform="translate(0,-2)"/>',
  locate:'<circle cx="12" cy="12" r="7"/><circle cx="12" cy="12" r="2"/><path d="M12 2v4m0 12v4M2 12h4m12 0h4"/>',
  prev:'<path d="m15 6-6 6 6 6"/>',
  file:'<path d="M5 3h10l4 4v14H5zM14 3v5h5M8 12h8M8 16h8m-5-4v7"/>',
  convert: '<path d="M4 7h16m-4-4 4 4-4 4M20 17H4m4 4-4-4 4-4"/>',
  supplies: '<path d="m12 3 10 5-10 5L2 8zM2 12l10 5 10-5M2 16l10 5 10-5"/>',
  warehouse: '<path d="M3 21V8l9-5 9 5v13M2 21h20M7 21V11h10v10M7 14h10M7 17h10"/>',
  ledger: '<rect x="5" y="5" width="14" height="16" rx="2"/><rect x="9" y="3" width="6" height="4" rx="1" fill="white"/><path d="m8.5 14 2.5 2.5 5-5"/>',
  truck: '<path d="M2 17V6h12v11M2 17h2m4 0h8m4 0h2v-5l-3-3h-5M14 13h8M2 10h5m-5 3h3"/><circle cx="6" cy="18" r="2"/><circle cx="18" cy="18" r="2"/>',
  lock: '<rect x="5" y="10" width="14" height="11" rx="2"/><path d="M8 10V7a4 4 0 0 1 8 0v3m-4 5v2"/>',
  reset: '<path d="M4 4v6h6M4 10a8.5 8.5 0 1 1 1 7"/>',
  down: '<path d="m6 9 6 6 6-6"/>', right: '<path d="m9 6 6 6-6 6"/>',
  arrow: '<path d="M3 12h17m-7-7 7 7-7 7"/>',
  save: '<path d="M3 14v5q0 2 2 2h14q2 0 2-2v-5M12 3v13m-5-5 5 5 5-5"/>',
  open: '<path d="M3 18V6q0-2 2-2h5l2 3h7q2 0 2 2v2M5 20h14l3-9H6l-3 8z"/>',
  print: '<path d="M6 9V3h12v6m-12 8H3v-7l1-1h16l1 1v7h-3m-11-3h10v7H7zM17 12h1"/>',
  box: '<path d="m12 2 9 5v10l-9 5-9-5V7zM3 7l9 5 9-5m-9 5v10M8 4l9 5v4"/>',
  piece: '<ellipse cx="12" cy="6" rx="6" ry="3"/><path d="M6 6v12a6 3 0 0 0 12 0V6M6 10a6 3 0 0 0 12 0"/>',
  check: '<path d="m5 12 4.5 4.5L19 7"/>', good: '<circle cx="12" cy="12" r="9"/><path d="m8 12 3 3 5-6"/>',
  alert: '<path d="M10.5 4c.7-1.3 2.3-1.3 3 0l8.4 15q.5 2-2 2H4q-2 0-1.9-2zM12 10v4m0 3v.1"/>',
  info: '<circle cx="12" cy="12" r="9"/><path d="M12 11v5m0-9v.3"/>',
  docs: '<path d="M4 3h11l5 5v13H4zM14 3v6h6M8 13h8m-8 4h5"/>',
  close: '<path d="m6 6 12 12M6 18 18 6"/>', add:'<path d="M4 12h16M12 4v16"/>',
  edit: '<path d="m4 16 12-12q1-1 2 0l2 2q1 1 0 2L8 20l-5 1zM14 6l4 4"/>',
  trash: '<path d="M3 6h18M9 6V3h6v3M6 6l1 15h10l1-15M10 10v7m4-7v7"/>',
  list: '<path d="M9 5h12M9 12h12M9 19h12M3 5h1m-1 7h1m-1 7h1"/>',
  measure: '<path d="M4 4h16v16H4zM9 4v5m6-5v3M4 10h3m-3 5h5"/>',
  swap: '<path d="M10 4H4v6m0-6 7 7m3 9h6v-6m0 6-7-7"/>',
};
function icon(name, size = 18) {
  return `<svg class="icon" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${iconPaths[name]}</svg>`;
}
const brandSymbol = `<svg width="36" height="38" viewBox="0 0 36 38" aria-hidden="true">
  <path d="m18 1 16 8.5-16 8.6L2 9.5z" fill="#6996ff"/><path d="M2 12.5 16.5 20v17L2 29z" fill="#2445b4"/>
  <path d="M19.5 20 34 12.5v8L19.5 28z" fill="#325dec"/><path d="M19.5 31 31 25v6l-11.5 6z" fill="#325dec"/>
  <path d="m10.8 5 15.8 8.5-3.8 2.1L7 7z" fill="#d8e5ff"/></svg>`;

function gradients() {
  const palette = {
    kraftTop: ['#ffe6bb','#f4c686','#eab373'],
    kraftLeft: ['#f4c186','#eeb674','#da985c'],
    kraftRight: ['#c68148','#c3844d','#aa6132'],
    tape: ['#ffdb9c','#f5c58b','#de9c5c'],
    blueTop: ['#adccff','#86adff','#7396fc'],
    blueLeft: ['#5888ff','#3768e4','#2854ca'],
    blueRight: ['#315acb','#1c40aa','#183687'],
    tin: ['#ffab52','#ffd786','#ffa233','#f27617','#ba4d1d'],
    steel: ['#8395b4','#f4f7fe','#c2cee0','#8395b4'],
    floor: ['#f8fbff','#e4edfb','#cfddf5']
  };
  return Object.entries(palette).map(([name, colors]) => {
    const vertical = ['tin','steel'].includes(name) ? 0 : 1;
    return `<linearGradient id="${name}" x2="1" y2="${vertical}">${colors.map((c,i)=>`<stop offset="${i/(colors.length-1)}" stop-color="${c}"/>`).join('')}</linearGradient>`;
  }).join('');
}

function barcode(x,y,scale=1) {
  const lines = [0,2,4,7,8,10,13,14,18,21,24,25,26,29,33,35,37,39,41,44,47,50,51,54,56,59,60,62];
  return `<g transform="translate(${x} ${y}) scale(${scale})" fill="#152846">${lines.map((p,i)=>`<rect x="${p}" width="${i%5===0?1.6:0.85}" height="${i%4?14:16}"/>`).join('')}</g>`;
}

// Three surface projections share the same fold. The tape follows both
// edges across the lid and continues down the front of the carton.
function crate() {
  return `<g stroke-linejoin="round">
    <path d="M0 165 112 110 238 167 126 226Z" fill="#172f5b" opacity=".26" filter="url(#shade)"/>
    <path d="M0 53 106 0 232 56 126 109Z" fill="url(#kraftTop)" stroke="#d49256" stroke-width=".9"/>
    <path d="M0 53 126 109V222L0 166Z" fill="url(#kraftLeft)" stroke="#ce8b4d" stroke-width=".9"/>
    <path d="M126 109 232 56V169L126 222Z" fill="url(#kraftRight)" stroke="#b76d3d" stroke-width=".9"/>
    <path d="M2 53.4 126 108.6 231 56M126 110v110" fill="none" stroke="#fff3ce" opacity=".8" stroke-width="1.5"/>
    <path d="m52 76 106-53 25 11-106 53Z" fill="#ffedbd" opacity=".87"/>
    <path d="m64.5 81.5 106-53" stroke="#ae713d" stroke-width="1.3"/>
    <path d="m52 76 25 11v29l-2.7-3-2 1-2.3-3-3.2 1-2.3-3.2-3.6.6-2.8-3.2-3.7.1-2.4-2.6Z" fill="url(#tape)"/>
    <path d="M54 78v25m20-16v24M4 56v108m118-52v104m7-107v108M229 61v106" stroke="#fff7c8" fill="none" opacity=".32"/>
    <path d="m13 60 106 47m11 4 97-48m-96 154 96-48M6 166l111 49" stroke="#784325" fill="none" opacity=".22"/>
    <g transform="matrix(1 .444 0 1 12 104)" fill="#734627">
      <path d="M0 7 14 0l14 7-14 7zM0 10l12.5 6v15L0 25zM15.5 16 28 10v7l-12.5 6zM15.5 26l10-5v5l-10 5z" fill="#193f93"/>
      <text x="34" y="20" font-size="13" font-weight="800" letter-spacing="-.5" font-family="Arial,sans-serif" fill="#243f74">PackLedger</text>
      <g stroke="currentColor" style="color:#724125" stroke-width="1.6" fill="none">
        <path d="M1 54h17M5 51V39l-3 4m3-4 3 4m6 8V39l-3 4m3-4 3 4M25 38h10q0 8-5 8t-5-8zm5 9v6m-4 0h8"/>
      </g>
      <path d="M99 40h9v12h-9z" fill="none" stroke="#854e28"/>
      <text x="103.5" y="49.7" font-size="9" text-anchor="middle">1</text>
    </g>
    <g transform="matrix(1 -.5 0 1 126 109)">
      <rect x="32" y="13" width="43" height="10" rx="5" fill="#f0b173"/>
      <rect x="32" y="12" width="43" height="10" rx="5" fill="#744023"/>
      <rect x="33" y="12.7" width="41" height="7.5" rx="4" fill="#462914"/>
      <rect x="14" y="40" width="59" height="49" rx="2" fill="#fff9eb"/>
      <path d="M17 58H70M17 65H70m-16-22v15" stroke="#9a9b9d" stroke-width=".8"/>
      <text x="18" y="54" fill="#223352" font-size="12" font-weight="800" font-family="Arial">PL</text>
      <path d="M18 61h16m2 0h4m-6-12h13m-13 3h9m14-4h12m-12 3h12m-12 3h7" stroke="#52617c" stroke-width="1.2"/>
      ${barcode(18,69,.79)}
      <path d="M80 84h16m-16 3h10m-10 3h14" stroke="#744023" stroke-width="1.2"/>
    </g>
    <path d="m85 42 19-9 25 11-19 9z" fill="#fff6de"/>
    <path d="m94 41 14 6m-10-7 14 6m-10-8 14 6m-10-8 14 6" stroke="#bb8957" stroke-width="1.3"/>
  </g>`;
}

function carton() {
  return `<g>
    <path d="M0 78 51 52 118 82 68 107Z" fill="#0e2b70" opacity=".28" filter="url(#tight)"/>
    <path d="M0 24 49 0 116 30 67 54Z" fill="url(#blueTop)"/>
    <path d="M0 24 67 54v52L0 76Z" fill="url(#blueLeft)"/>
    <path d="M67 54 116 30v52l-49 24Z" fill="url(#blueRight)"/>
    <path d="M0 24 67 54l49-24M67 54v51M8 20l67 30" fill="none" stroke="#daeaff" opacity=".7"/>
    <path d="m29 37 49-24 11 5-49 24Z" fill="#d6e6ff" opacity=".8"/>
    <path d="m29 37 11 5v11l-11-5Z" fill="#abcaff"/>
    <g transform="matrix(1 .448 0 1 0 24)" fill="#eff5ff">
      <path d="m8 21 9-4 9 4-9 5zM8 23l8 4v10l-8-4zM18 27l8-4v5l-8 4zM18 34l6-3v3l-6 3z"/>
      <path d="M32 24h25m-25 4h17m-17 4h7" fill="none" stroke="#e0ebff" stroke-width="1.6"/>
      <path d="M0 44h67v3H0z" fill="#7badff" opacity=".8"/>
    </g>
    <g transform="matrix(1 -.49 0 1 67 54)">
      <rect x="8" y="15" width="31" height="20" rx="1" fill="#ecf3ff"/>
      ${barcode(11,24,.385)}
      <path d="M12 19h12m-12 2h19" stroke="#7595c4" stroke-width="1.2"/>
    </g>
  </g>`;
}

function tin() {
  return `<g>
    <ellipse cx="20" cy="66" rx="23" ry="9" opacity=".26" fill="#47331c" filter="url(#tight)"/>
    <path d="M2 9h36v48c0 11-36 11-36 0Z" fill="url(#steel)"/>
    <path d="M1 12c0-9 38-9 38 0v43c0 11-38 11-38 0Z" fill="url(#tin)"/>
    <path d="M1 24c0 10 38 10 38 0v19c0 10-38 10-38 0Z" fill="#ffefd6" opacity=".95"/>
    <path d="M7 28v18M35 27v18" stroke="#ffd49a" stroke-width="1.3"/>
    <circle cx="20" cy="41" r="5" fill="#ff8420"/>
    <path d="M19 38v6m-2-4 3 2 3-2" fill="none" stroke="white"/>
    <ellipse cx="20" cy="9" rx="18.6" ry="7.7" fill="url(#steel)" stroke="white"/>
    <ellipse cx="20" cy="8" rx="15.7" ry="5.7" fill="#d7e0ee" stroke="#8d9ab4" stroke-width=".9"/>
    <ellipse cx="14" cy="7.4" rx="4" ry="2.3" fill="#8a9bb2"/>
    <path d="M19 8h8" stroke="#fefeff" stroke-width="4" stroke-linecap="round"/>
    <path d="M19 8h7" stroke="#8697ae" stroke-width=".9" stroke-linecap="round"/>
  </g>`;
}

function scene(pack) {
  const {cases,boxes,pieces} = pack;
  const group = (x,y,s,shape)=>`<g transform="translate(${x} ${y}) scale(${s})">${shape()}</g>`;
  const boxGroup = (x,y,s) => `<g transform="translate(${x} ${y}) scale(${s})">
    ${boxes>1 ? group(36,-55,.96,carton) : ''}${group(0,0,1,carton)}</g>`;
  const tinGroup = (x,y,s)=>`<g transform="translate(${x} ${y}) scale(${s})">
    ${pieces>1 ? group(31,-17,1,tin):''}${group(0,0,1,tin)}</g>`;
  let objects = '';
  if (cases && (boxes || pieces)) {
    objects += group(35,28,.98,crate);
    if (boxes) objects += boxGroup(pieces?222:253,boxes>1?150:137,pieces?1.01:1.08);
    if (pieces) objects += tinGroup(boxes?379:297,161,boxes?1.04:1.38);
  } else if (cases) {
    if (cases > 1) objects += group(205,11,.88,crate);
    objects += group(cases > 1?66:122,36,1.01,crate);
  } else if (boxes) {
    objects += boxGroup(pieces?80:122,boxes>1?121:64,1.38);
    if (pieces) objects += tinGroup(300,129,1.62);
  } else if (pieces) {
    objects += tinGroup(pieces>1?159:188,80,2.6);
  } else {
    objects = `<g opacity=".42" fill="none" stroke="#7192bc" stroke-width="2.2" stroke-dasharray="6 5">
      <path d="m125 97 101-52 111 51v95l-101 51-111-51zM125 97l111 50 101-51M236 147v95m-56-120 101-51"/></g>`;
  }
  return `<svg viewBox="0 0 475 280" class="scene" aria-hidden="true">
    <defs>${gradients()}
      <filter id="shade" x="-30%" y="-40%" width="180%" height="210%"><feGaussianBlur stdDeviation="9"/></filter>
      <filter id="tight" x="-30%" y="-60%" width="200%" height="240%"><feGaussianBlur stdDeviation="3.5"/></filter>
    </defs>${objects}</svg>`;
}
