// External providers receive location queries/coordinates, never Firebase tokens,
// user IDs, plan titles, notes, or journey history.
export async function tripRequest(path, input, {db, uid, env, fail, transport = (...args) => fetch(...args), now = Date.now}) {
  const search = path === '/v1/plans/locations';
  if (!input || typeof input !== 'object' || Array.isArray(input)) fail(400,'invalid-argument','Check your locations.');
  let upstream;
  if (search) {
    if (Object.keys(input).some(k=>k!=='query') || typeof input.query!=='string' ||
        input.query.trim().length<3 || input.query.length>160) fail(400,'invalid-argument','Enter a location with 3–160 characters.');
    upstream = new URL(env.GEOCODING_URL || 'https://photon.komoot.io/api/');
    upstream.search = new URLSearchParams({q:input.query.trim(),limit:'5',lang:'en'}).toString();
  } else {
    if (Object.keys(input).some(k=>k!=='coordinates') || !Array.isArray(input.coordinates) || input.coordinates.length<2 || input.coordinates.length>20 ||
        input.coordinates.some(p=>!Array.isArray(p)||p.length!==2||!Number.isFinite(p[0])||!Number.isFinite(p[1])||Math.abs(p[0])>180||Math.abs(p[1])>90)) {
      fail(400,'invalid-argument','Add valid coordinates for 2–20 stops.');
    }
    upstream = new URL(env.ROUTING_URL || 'https://routing.openstreetmap.de/routed-car/route/v1/driving/');
    upstream.pathname = upstream.pathname.replace(/\/?$/,'/')+input.coordinates.map(p=>p.join(',')).join(';');
    upstream.search = 'overview=simplified&geometries=geojson&steps=false&alternatives=false&radiuses='+input.coordinates.map(()=>'5000').join(';');
  }
  if (upstream.protocol!=='https:' || upstream.username || upstream.password) fail(503,'unavailable','Location service is not configured.');
  const provider = search ? 'geocoding' : 'driving';
  const lease=crypto.randomUUID();
  await db.transaction(async tx=>{
    const [user,deleting,global,personal] = await Promise.all([
      tx.get(`users/${uid}`),tx.get(`account_deletions/${uid}`),tx.get(`trip_service_limits/${provider}`),tx.get(`trip_service_users/${uid}`),
    ]);
    if (!user || deleting) fail(403,'failed-precondition','An active profile is required.');
    const time=now(), day=new Date(time).toISOString().slice(0,10);
    if (global?.nextAt>time || global?.inFlightUntil>time) fail(429,'resource-exhausted','Location service is busy. Wait a moment and try again.');
    const count=personal?.day===day ? personal.count : 0;
    if(count>=100)fail(429,'resource-exhausted','Daily location lookup limit reached. Try again tomorrow.');
    tx.set(`trip_service_limits/${provider}`,{nextAt:time+1100,inFlightUntil:time+90000,lease});
    tx.set(`trip_service_users/${uid}`,{day,count:count+1});
  });
  try {
  let response, data;
  try {
    response = await transport(upstream,{headers:{'User-Agent':'TravelMate/1.0 (https://travelmate-media.travelmate-media-worker.workers.dev)',Accept:'application/json'},redirect:'manual',signal:AbortSignal.timeout(18000)});
    if(!response.ok) {
      const error=new Error('provider-http');error.providerStatus=response.status;throw error;
    }
    const raw=await response.text();
    if(raw.length>500000)throw new Error('Large upstream result');
    data=JSON.parse(raw);
  } catch(error) {fail(503,error.providerStatus?`provider-http-${error.providerStatus}`:'provider-network','The location service is temporarily unavailable. Try again later.');}
  if(search) {
    if(!Array.isArray(data.features))fail(503,'unavailable','Location lookup could not finish.');
    return {locations:data.features.slice(0,5).flatMap(f=>{
      const p=f.properties||{}, c=f.geometry?.coordinates;
      if(!Array.isArray(c)||!Number.isFinite(c[0])||!Number.isFinite(c[1])||Math.abs(c[0])>180||Math.abs(c[1])>90)return [];
      const address=[p.street,p.city,p.state,p.country].filter(v=>typeof v==='string').join(', ').slice(0,300);
      return [{name:String(p.name||p.city||p.street||'Map location').slice(0,120),address,longitude:c[0],latitude:c[1]}];
    })};
  }
  const legs=data.routes?.[0]?.legs;
  if(data.code!=='Ok'||!Array.isArray(legs)||legs.length!==input.coordinates.length-1 ||
      legs.some(l=>!Number.isFinite(l.duration)||l.duration<0||!Number.isFinite(l.distance)||l.distance<0)) {
    fail(422,'not-found','No driving route found between these stops. Check the map locations.');
  }
  const geometry=data.routes[0].geometry;
  if(geometry?.type!=='LineString'||!Array.isArray(geometry.coordinates)||geometry.coordinates.length<2||geometry.coordinates.length>10000||
      geometry.coordinates.some(p=>!Array.isArray(p)||p.length!==2||!Number.isFinite(p[0])||!Number.isFinite(p[1])||Math.abs(p[0])>180||Math.abs(p[1])>90)) {
    fail(503,'unavailable','The route map could not be loaded. Please retry.');
  }
  return {legs:legs.map(l=>({seconds:l.duration,meters:l.distance})),geometry:geometry.coordinates};
  } finally {
    // Space calls after completion as well as at reservation time, including
    // slow providers and concurrent requests on different Worker instances.
    await db.transaction(async tx=>{
      const state=await tx.get(`trip_service_limits/${provider}`);
      if(state?.lease===lease)tx.set(`trip_service_limits/${provider}`,{nextAt:now()+1100,inFlightUntil:0,lease:''});
    }).catch(()=>{});
  }
}
