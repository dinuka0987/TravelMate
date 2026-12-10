import {googleAccessToken} from './auth.mjs';

export const timestamp = (value = new Date().toISOString()) => ({$timestamp:value});
export const geoPoint = (latitude,longitude) => ({$geoPoint:{latitude,longitude}});
export function encode(value) {
  if (value === null) return {nullValue:null};
  if (typeof value === 'string') return {stringValue:value};
  if (typeof value === 'boolean') return {booleanValue:value};
  if (typeof value === 'number') return Number.isInteger(value) ? {integerValue:String(value)} : {doubleValue:value};
  if (value?.$timestamp) return {timestampValue:value.$timestamp};
  if (value?.$geoPoint) return {geoPointValue:value.$geoPoint};
  if (Array.isArray(value)) return {arrayValue:{values:value.map(encode)}};
  if (value && typeof value === 'object') return {mapValue:{fields:fields(value)}};
  throw new Error('Unsupported database value.');
}
export function fields(data) { return Object.fromEntries(Object.entries(data).map(([key,value])=>[key,encode(value)])); }
export function decode(value) {
  if ('stringValue' in value) return value.stringValue;
  if ('booleanValue' in value) return value.booleanValue;
  if ('integerValue' in value) return Number(value.integerValue);
  if ('doubleValue' in value) return value.doubleValue;
  if ('timestampValue' in value) return timestamp(value.timestampValue);
  if ('geoPointValue' in value) return {$geoPoint:value.geoPointValue};
  if ('arrayValue' in value) return (value.arrayValue.values||[]).map(decode);
  if ('mapValue' in value) return object(value.mapValue.fields||{});
  return null;
}
export function object(data) { return Object.fromEntries(Object.entries(data).map(([key,value])=>[key,decode(value)])); }

export class Firestore {
  constructor(env, transport = (...args) => fetch(...args)) {
    this.env = env; this.transport = transport;
    this.base = `https://firestore.googleapis.com/v1/projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents`;
    this.name = `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents`;
  }
  async call(path, body, method = 'POST') {
    let token;
    try {token = await (this.access ??= googleAccessToken(this.env,this.transport));}
    catch(error) {this.access=undefined;throw error;}
    const response = await this.transport(this.base+path,{
      method, headers:{Authorization:`Bearer ${token}`,'Content-Type':'application/json'},
      ...(body === undefined ? {} : {body:JSON.stringify(body)}), signal:AbortSignal.timeout(15000),
    });
    if (response.status === 404) return null;
    if (!response.ok) {
      const detail=await response.json().catch(()=>({}));
      const error = new Error('Database request unavailable.');
      error.status = response.status;
      const reason=detail.error?.details?.find((entry)=>typeof entry.reason==='string')?.reason;
      error.code=typeof reason==='string'&&/^[A-Z_]+$/.test(reason)?reason:detail.error?.status;
      throw error;
    }
    return response.status === 204 ? null : response.json();
  }
  async get(path, transaction) {
    if (transaction) {
      // JSON batchGet supports transactional reads on both production Firestore
      // and the emulator, whose GET query adapter cannot decode byte strings.
      const response=await this.call(':batchGet',{documents:[`${this.name}/${path}`],transaction});
      const result=(Array.isArray(response)?response:[response]).find((entry)=>entry?.found)?.found;
      return result ? object(result.fields||{}) : null;
    }
    const result = await this.call('/'+path.split('/').map(encodeURIComponent).join('/'),undefined,'GET');
    return result ? object(result.fields||{}) : null;
  }
  async transaction(callback) {
    for (let attempt = 0; attempt < 4; attempt++) {
      const {transaction} = await this.call(':beginTransaction',{});
      const writes = [];
      try {
        const result = await callback({
          get:(path)=>this.get(path,transaction),
          set:(path,data)=>writes.push({update:{name:`${this.name}/${path}`,fields:fields(data)}}),
          delete:(path)=>writes.push({delete:`${this.name}/${path}`}),
        });
        if (writes.length) await this.call(':commit',{transaction,writes});
        else await this.call(':rollback',{transaction});
        return result;
      } catch (error) {
        await this.call(':rollback',{transaction}).catch(()=>{});
        if ((error.status === 409 || error.status === 412) && attempt < 3) continue;
        throw error;
      }
    }
  }
  async expiredDrafts() {
    const result = await this.call(':runQuery',{structuredQuery:{
      from:[{collectionId:'place_drafts'}], where:{fieldFilter:{field:{fieldPath:'expiresAt'},op:'LESS_THAN',value:encode(timestamp(new Date(Date.now()-2*3600000).toISOString()))}},limit:50,
    }});
    return (result||[]).filter((entry)=>entry.document).map((entry)=>({
      id:entry.document.name.split('/').pop(),...object(entry.document.fields),
    }));
  }
  async avatarChecks() {
    const result=await this.call(':runQuery',{structuredQuery:{
      from:[{collectionId:'avatar_limits'}],where:{fieldFilter:{field:{fieldPath:'checkAfter'},op:'LESS_THAN',value:encode(timestamp())}},limit:50,
    }});
    return (result||[]).filter(entry=>entry.document).map(entry=>({
      id:entry.document.name.split('/').pop(),...object(entry.document.fields),
    }));
  }
}
