"use strict";

function text(value, label, max, min = 1) {
  if (typeof value !== 'string' || value.trim().length < min || value.trim().length > max) {
    throw new Error(`${label} must contain ${min}–${max} characters.`);
  }
  return value.trim();
}

function placeInput(input) {
  if (!input || typeof input !== 'object' || Array.isArray(input)) throw new Error('Invalid place.');
  const keys = ['requestId','name','description','category','address','city','country','latitude','longitude','imageCount','websiteUrl','bookingUrl'];
  if (Object.keys(input).some((key) => !keys.includes(key))) throw new Error('Unexpected place fields.');
  if (typeof input.requestId !== 'string' || !/^[A-Za-z0-9]{20}$/.test(input.requestId)) throw new Error('Invalid request ID.');
  if (!Number.isInteger(input.imageCount) || input.imageCount < 1 || input.imageCount > 5) throw new Error('Choose 1–5 photos.');
  if (!Number.isFinite(input.latitude) || Math.abs(input.latitude) > 90 ||
      !Number.isFinite(input.longitude) || Math.abs(input.longitude) > 180) throw new Error('Invalid coordinates.');
  const category = text(input.category, 'Category', 40);
  if (!['Hotel','Beach','Mountain','River','Waterfall','Nature','Historic','Temple','Park','Adventure','City','Food','Other'].includes(category)) throw new Error('Invalid category.');
  const websiteUrl = website(input.websiteUrl);
  const bookingUrl = website(input.bookingUrl);
  if (bookingUrl) {
    if (!websiteUrl) throw new Error('Add the official website before a booking link.');
    const host = new URL(websiteUrl).hostname.replace(/^www\./,'');
    const bookingHost = new URL(bookingUrl).hostname.replace(/^www\./,'');
    if (bookingHost !== host && !bookingHost.endsWith(`.${host}`)) throw new Error('The booking link must use the official website domain.');
  }
  return {
    name: text(input.name, 'Name', 100),
    description: text(input.description, 'Description', 2000, 10), category,
    address: text(input.address, 'Address', 200), city: text(input.city, 'City', 80),
    country: text(input.country, 'Country', 80), latitude: input.latitude,
    longitude: input.longitude, imageCount: input.imageCount, websiteUrl, bookingUrl,
  };
}

// Construct a public record from an allowlist. Never spread private drafts into it.
function publicPlace(draft, imagePaths, timestamp, location) {
  return {name: draft.name, description: draft.description, category: draft.category,
    address: draft.address, city: draft.city, country: draft.country, location,
    imagePaths, thumbnailPath: imagePaths[0], status: 'active',
    createdAt: timestamp, updatedAt: timestamp,
    ...(draft.websiteUrl ? {websiteUrl:draft.websiteUrl} : {}),
    ...(draft.bookingUrl ? {bookingUrl:draft.bookingUrl} : {})};
}

function website(value) {
  if (value === undefined || value === '') return '';
  const trimmed = text(value, 'Website URL', 2048);
  let url;
  try { url = new URL(trimmed); } catch { throw new Error('Use a full HTTPS website address.'); }
  if (url.protocol !== 'https:' || !url.hostname.includes('.') || url.username || url.password) throw new Error('Use a full HTTPS website address.');
  return url.href;
}

module.exports = {placeInput, publicPlace};
