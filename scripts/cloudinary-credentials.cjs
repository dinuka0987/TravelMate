// Never return the raw Cloudinary error body: credential errors may echo input.
function credentialError(status,body,cloud) {
  const message=typeof body?.error?.message==='string'?body.error.message.toLowerCase():'';
  const prefix=`Cloudinary verification failed (HTTP ${status}) for ${cloud}.`;
  if(status===401 && /unknown api.?key|invalid api.?key/.test(message)) {
    return `${prefix} This API key is not recognized in that product environment. Copy the key from the environment whose cloud name is ${cloud}.`;
  }
  if(status===401) return `${prefix} Copy the API key and the revealed API secret from the same enabled key row. Do not copy the masked dots or the key name.`;
  if(status===403) return `${prefix} Check that the account and key are enabled and that the key has Admin API access.`;
  if(status===404) return `${prefix} Check the exact cloud name in Product Environments.`;
  if(status===429) return `${prefix} Cloudinary is rate-limiting requests. Wait before retrying; do not change your credentials yet.`;
  if(status>=500) return `${prefix} Cloudinary is temporarily unavailable. Retry later.`;
  return `${prefix} Check that the cloud name, API key, and API secret all belong to the same product environment.`;
}

function validateCredentials(key,secret) {
  if(!key || !secret) throw new Error('Enter both Cloudinary credentials in the local prompt.');
  if(!/^\d+$/.test(key)) throw new Error('Paste the numeric API Key value, not its Key Name or a full Cloudinary URL.');
  if(/^[*•●·]+$/.test(secret)) throw new Error('The API secret is still masked. Use Reveal or Copy on the API Secret field, then paste the actual value into the local prompt.');
  if(secret.startsWith('cloudinary://')) throw new Error('Paste only the API Secret value, not the complete CLOUDINARY_URL.');
}
module.exports={credentialError,validateCredentials};
