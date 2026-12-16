// Travel-specific additions follow the Altered Chubby 24px grid, rounded caps,
// joins, and 1.5px stroke. These are TravelMate additions, not upstream icons.
const fs=require('node:fs');
const path=require('node:path');
const target=path.resolve(__dirname,'../assets/icons/altered');
const shapes={
  backpack:'<path d="M9 5V4a2 2 0 0 1 2-2h2a2 2 0 0 1 2 2v1M8 5h8a4 4 0 0 1 4 4v9a3 3 0 0 1-3 3H7a3 3 0 0 1-3-3V9a4 4 0 0 1 4-4Z"/><path d="M8 16v-1a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v1H8Z"/>',
  hotel:'<path d="M3 20V9m18 11V9M3 17h18M3 12h18v5M5 12V8c0-2 1-3 3-3h8c2 0 3 1 3 3v4M7 12V9h4v3m2 0V9h4v3"/>',
  mountain:'<path d="M2.5 19c1-3 4-11 6.5-14 1-1 2-1 3 1l3 6 2-3c1-1 2 1 3 4l2 6c-4 2-15 2-20 0ZM7 9l2 2 2-1 2 2"/>',
  waves:'<path d="M3 7c3-4 6 4 9 0s6 4 9 0M3 12c3-4 6 4 9 0s6 4 9 0M3 17c3-4 6 4 9 0s6 4 9 0"/>',
  waterfall:'<path d="M3 5h11c4 0 5 2 5 5v9M7 5v6m4-6v10m4-9v11M3 20c3-3 5 3 8 0s5 3 10 0"/>',
  beach:'<path d="M3 11c1-6 5-8 10-7s7 5 7 9c-5-3-10-4-17-2ZM12 4c-3 2-4 4-4 7m4-7c3 3 4 5 4 8m-5-1-2 8M3 21c4-2 5 2 9 0s5 2 9 0"/>',
  tree:'<path d="M12 3c-2 2-4 4-5 6h2c-3 2-5 5-6 8 6 3 12 3 18 0-1-3-3-6-6-8h2c-1-2-3-4-5-6Zm0 14v5"/>',
  monument:'<path d="m3 8 9-5 9 5c-5 1-13 1-18 0ZM5 11v7m5-7v7m4-7v7m5-7v7M3 21h18M4 18h16"/>',
  temple:'<path d="M12 3v3M8 9l4-3 4 3M5 13l7-4 7 4M3 16c5 1 13 1 18 0M6 17v4m12-4v4M4 21h16m-10 0v-3h4v3"/>',
  hiking:'<circle cx="13" cy="4.5" r="2"/><path d="m10 9 3-2 3 4 3 1m-7-4-1 7-4 6m4-7 4 3 1 4M8 8l-2 6 3 1m11-3v9"/>',
  city:'<path d="M3 21V8c0-2 1-3 3-3h4c2 0 3 1 3 3v13m0-11h5c2 0 3 1 3 3v8M2 21h20M6 9h1m3 0h1m-5 4h1m3 0h1m-5 4h1m3 0h1m5-3h1m-1 3h1"/>',
  restaurant:'<path d="M5 3v7c0 2 1 3 3 3s3-1 3-3V3M8 3v18M19 21V3c-4 1-5 5-5 10h5"/>',
  map:'<path d="m3 6 6-3 6 3 6-3v15l-6 3-6-3-6 3V6Zm6-3v15m6-12v15"/>',
  route:'<circle cx="6" cy="5" r="2.5"/><circle cx="18" cy="19" r="2.5"/><path d="M8.5 5H17c5 0 5 7 0 7H7c-5 0-5 7 0 7h8.5"/>',
  phone:'<path d="M7 3c1 0 4 5 3 6l-2 2c1 2 3 4 5 5l2-2c1-1 6 2 6 3 0 3-2 5-5 4C9 19 5 15 3 8 2 5 4 3 7 3Z"/>',
  'circle-check':'<path d="M21 12c0 7-2 9-9 9s-9-2-9-9 2-9 9-9 9 2 9 9Z"/><path d="m8 12 3 3 5-6"/>',
  'radio-selected':'<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="3.5" fill="currentColor" stroke="none"/>',
  'radio-empty':'<circle cx="12" cy="12" r="9"/>',
};
fs.mkdirSync(target,{recursive:true});
for(const [name,shape] of Object.entries(shapes))fs.writeFileSync(path.join(target,name+'.svg'),
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">${shape}</svg>\n`);
console.log(`Prepared ${Object.keys(shapes).length} matching travel-specific SVG icons.`);
