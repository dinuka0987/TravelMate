export const incomingTransformation = 'c_limit,w_1600,h_1600/f_jpg,fl_force_strip';
export const uploadPreset = 'travelmate_places_signed';
export const photoId = (placeId,index) => `travelmate/places/${placeId}/${index}`;
export async function signature(parameters, secret) {
  const text = Object.entries(parameters).filter(([key])=>!['file','api_key','signature','cloud_name','resource_type'].includes(key))
    .sort(([a],[b])=>a.localeCompare(b)).map(([key,value])=>`${key}=${value}`).join('&')+secret;
  const hash = await crypto.subtle.digest('SHA-1',new TextEncoder().encode(text));
  return [...new Uint8Array(hash)].map((byte)=>byte.toString(16).padStart(2,'0')).join('');
}
export class Cloudinary {
  constructor(env,transport = (...args) => fetch(...args)) { this.env = env; this.transport = transport; }
  async resource(id) {
    const response = await this.transport(`https://api.cloudinary.com/v1_1/${this.env.CLOUDINARY_CLOUD_NAME}/resources/image/upload/${encodeURIComponent(id)}`,{
      headers:{Authorization:'Basic '+btoa(`${this.env.CLOUDINARY_API_KEY}:${this.env.CLOUDINARY_API_SECRET}`)},signal:AbortSignal.timeout(15000),
    });
    if (response.status === 404) return null;
    if (!response.ok) throw new Error('Image service unavailable.');
    return response.json();
  }
  valid(resource,id) {
    return resource?.public_id === id && resource.resource_type === 'image' && resource.type === 'upload' &&
      resource.format === 'jpg' && resource.bytes > 0 && resource.bytes <= 5*1024*1024 &&
      resource.width > 0 && resource.width <= 1600 && resource.height > 0 && resource.height <= 1600 &&
      Number.isSafeInteger(resource.version) && resource.version > 0;
  }
  url(resource) {
    return `https://res.cloudinary.com/${this.env.CLOUDINARY_CLOUD_NAME}/image/upload/f_auto,q_auto/v${resource.version}/${resource.public_id}.jpg`;
  }
  async authorize(placeId,index) {
    const fields = {public_id:photoId(placeId,index),timestamp:Math.floor(Date.now()/1000),
      overwrite:false,transformation:incomingTransformation,upload_preset:uploadPreset};
    return {index,fields:{...fields,api_key:this.env.CLOUDINARY_API_KEY,signature:await signature(fields,this.env.CLOUDINARY_API_SECRET)}};
  }
  async destroy(id) {
    const parameters = {public_id:id,invalidate:true,timestamp:Math.floor(Date.now()/1000)};
    const response = await this.transport(`https://api.cloudinary.com/v1_1/${this.env.CLOUDINARY_CLOUD_NAME}/image/destroy`,{
      method:'POST', body:new URLSearchParams({...parameters,api_key:this.env.CLOUDINARY_API_KEY,
        signature:await signature(parameters,this.env.CLOUDINARY_API_SECRET)}), signal:AbortSignal.timeout(15000),
    });
    if (!response.ok) throw new Error('Image cleanup unavailable.');
  }
}
