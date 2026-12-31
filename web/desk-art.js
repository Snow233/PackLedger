// Original axonometric scenes for the loading dock and the stockroom.
// Use the same physical projection for the faces, cargo and markings.
function deskScene(inventory) {
  const origin=inventory?[212,89]:[242,83];
  const project=(u,v,h)=>[origin[0]+.91*(u-v),origin[1]+.40*(u+v)-h];
  const pt=(u,v,h)=>project(u,v,h).map(n=>Number(n.toFixed(2))).join(',');
  const tile=(a,b,c,d,color,extra='')=>`<polygon points="${[a,b,c,d].join(' ')}" fill="${color}" ${extra}/>`;
  const box=(u,v,z,w,d,h,colors)=>{
    const [top,side,end]=colors;
    const a=pt(u,v,z+h), b=pt(u+w,v,z+h), c=pt(u+w,v+d,z+h), e=pt(u,v+d,z+h);
    return tile(e,c,pt(u+w,v+d,z),pt(u,v+d,z),side)+
      tile(b,c,pt(u+w,v+d,z),pt(u+w,v,z),end)+tile(a,b,c,e,top);
  };
  const side=(u,v,h,content,front=false)=>{
    const [x,y]=project(u,v,h);
    return `<g transform="matrix(${front?-.91:.91} .4 0 1 ${x} ${y})">${content}</g>`;
  };
  const white=['#fff','#e0e8f6','#b9cce9'];
  const blue=['#829fff','url(#vanBlue)','#2748b0'];
  const navy=['#455d8a','#233b66','#182c51'];
  const pallet=['#ffd895','#d18e56','#ae6a34'];
  const wheel=(u,v)=>{
    const [x,y]=project(u,v,14);
    return `<g transform="translate(${x},${y}) skewY(23.7)"><circle r="15" cx="4" cy="-1.8" fill="#13264a"/>
      <circle r="15" fill="#2d4269"/><circle r="9.5" fill="#8da2c9"/><circle r="7.8" fill="#dce6f7"/>
      <circle r="3.9" fill="#617493"/><circle r="2.3" fill="#c6d6f6"/></g>`;
  };
  const parcel=(x,y,s,shape=crate)=>`<g transform="translate(${x} ${y}) scale(${s})">${shape()}</g>`;
  const ground=`<path d="M1 122 225 20 473 127 252 230Z" fill="url(#lotLight)"/>
    <g fill="none" stroke="white" stroke-width="2.5" opacity=".85"><path d="M80 180 138 154 246 202M290 198l87-39m37-16 55-24" stroke-dasharray="14 6"/>
    <path d="M25 126 202 48M196 173l-44-19 45-20"/></g>`;
  function van() {
    let parts=box(-8,-2,0,192,92,1,['#7898ca65','#7d96c9','#7d96c9']);
    parts+=wheel(30,10)+wheel(152,10)+box(1,2,11,175,76,11,navy);
    parts+=box(1,0,20,119,80,64,white);
    parts+=box(1,0,26,119,80,56,blue);
    parts+=side(6,80,74,`<g fill="none" stroke="#d1e0ff" stroke-width=".7" opacity=".3">
      ${Array.from({length:15},(_,i)=>`<path d="M${i*7+4} -4v48"/>`).join('')}</g>
      <path d="M8 11l11-5 11 5-11 6zM8 14l10 5v12L8 26zm13 5 9-5v6l-9 5zm0 8 9-5v4l-9 5z" fill="#fff"/>
      <text fill="white" x="35" y="23" font-size="12" font-weight="750" letter-spacing="-.4">PackLedger</text>
      <path d="M1 42h36m9 0h5m7 0h45" stroke="#92b0ff" stroke-width="1.8"/>`);
    parts+=box(121,5,16,56,71,26,white)+box(121,5,42,44,71,28,white);
    parts+=tile(pt(165,5,70),pt(165,76,70),pt(177,76,42),pt(177,5,42),'#a9c1e6');
    parts+=tile(pt(166.3,9,67),pt(166.3,72,67),pt(175.7,72,45),pt(175.7,9,45),'url(#vanGlass)');
    parts+=tile(pt(166.3,54,67),pt(166.3,41,67),pt(175.7,59,45),pt(175.7,72,45),'#c7eaff44');
    parts+=tile(pt(165,76,70),pt(177,76,42),pt(165,76,42),pt(165,76,70),'#e0e8f6');
    parts+=side(125,76,66,`<path d="M0 0h37l9 21H0Z" fill="url(#vanGlass)"/><path d="M7 1h8l16 19h-8z" fill="white" opacity=".2"/>
      <rect y="25" width="9" height="2.5" rx="1" fill="#52709d"/><path d="M0 23v20m46-20v14" stroke="#9baed3"/>
      <path d="M44 20l6-1v-8" stroke="#233d6d" stroke-width="2" fill="none"/><rect x="46" y="6" width="7" height="12" rx="2" fill="#273d61"/>`);
    parts+=side(177,5,40,`<rect x="16" y="5" width="39" height="10" fill="#4d6997" rx="2"/>
      <path d="M20 8h31m-31 4h31" stroke="#a7bdd7"/><rect x="2" y="5" width="11" height="7" fill="#ffbe44" rx="1"/>
      <rect x="58" y="5" width="11" height="7" fill="#ffbe44" rx="1"/>`,true);
    parts+=box(177,4,13,4,73,5,navy)+box(168,26,68,1,20,2,white);
    parts+=wheel(26,80)+wheel(59,80)+wheel(151,77);
    return parts;
  }
  function racks(){
    const beams=['#80a3ed','#4468bb','#264a90'];
    const beacon=['#ffca73','#f7943f','#d56727'];
    let s=box(0,0,0,171,48,1,navy);
    for (const x of [0,83,167]) s+=box(x,1,0,4,4,117,beams);
    for (let level=0;level<3;level++) {
      const z=level*38+4;
      s+=box(0,0,z,171,48,4,white)+box(0,46,z-1,171,3,5,beacon);
      for (let col=0;col<4;col++) {
        if ((level===1&&col===2)||(level===2&&col===0)) continue;
        const pos=col*40+7;
        const tint=(level+col)%3===0?blue:pallet;
        const top=z+8+25;
        s+=box(pos,9,z+4,34,34,29,tint);
        s+=box(pos+13,9,top,7,34,.6,['#fff3cd','#fff3cd','#ffeabc']);
        s+=side(pos,43,top,`<path d="M13 0h7v8h-7z" fill="#fff3cd"/>
          <rect x="4" y="12" width="15" height="10" rx=".5" fill="#fff"/><path d="M6 14h10m-10 2h6m-6 3h11" stroke="#8794a8" stroke-width=".9"/>`);
      }
    }
    for (const x of [0,83,167]) s+=box(x,46,0,4,4,118,beams);
    return s+box(-1,0,117,173,50,3,beams);
  }
  const checking=`<g transform="translate(372 41) rotate(8)">
    <rect x="2" y="4" width="60" height="79" rx="8" fill="#4468c1" opacity=".3" filter="url(#tight)"/>
    <rect width="59" height="76" rx="7" fill="white" stroke="#adbfeb"/>
    <rect x="17" y="-4" width="25" height="8" rx="3.6" fill="#527be3"/>
    ${[0,1,2].map((n)=>`<g transform="translate(8 ${14+n*18})"><rect width="10" height="10" rx="3" fill="${n===2?'#fee5ba':'#caf0e5'}"/>
      <path d="M2 5l2 2 4-4" fill="none" stroke="${n===2?'#cc8226':'#178067'}" stroke-width="1.5"/>
      <rect x="15" y="1" width="26" height="3" rx="1.5" fill="#849fcd"/><rect x="15" y="7" width="18" height="2" fill="#cedcf0"/></g>`).join('')}</g>`;
  return `<svg viewBox="0 0 480 215" class="deskArt" aria-hidden="true">
    <defs>${gradients()}<filter id="shade" x="-40%" y="-50%" width="180%" height="220%"><feGaussianBlur stdDeviation="7"/></filter>
    <filter id="tight" x="-40%" y="-50%" width="180%" height="220%"><feGaussianBlur stdDeviation="3"/></filter>
    <linearGradient id="vanBlue" x2="1" y2="1"><stop stop-color="#497af3"/><stop offset="1" stop-color="#133bb4"/></linearGradient>
    <linearGradient id="vanGlass" x2=".7" y2="1"><stop stop-color="#4875a9"/><stop offset="1" stop-color="#153257"/></linearGradient>
    <radialGradient id="lotLight"><stop stop-color="#b1cefc"/><stop offset="1" stop-color="#b1cefc" stop-opacity="0"/></radialGradient></defs>
    ${ground}${inventory?`<g transform="translate(7,29)">${racks()}</g>${checking}`:van()}
    ${parcel(69,66,.39)}${parcel(33,91,.39)}${parcel(83,117,.36)}
    ${parcel(158,141,.44,carton)}${parcel(187,163,.34,carton)}
  </svg>`;
}
