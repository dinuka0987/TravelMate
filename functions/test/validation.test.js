const {test} = require('node:test');
const assert = require('node:assert/strict');
const {placeInput, publicPlace} = require('../validation');
const valid = {requestId:'a'.repeat(20), name:'Ella', description:'A place in the hills.', category:'Nature',
  address:'Ella', city:'Badulla', country:'Sri Lanka', latitude:6.8, longitude:81, imageCount:2};

test('server rejects author injection, invalid coordinates, and excessive photos', () => {
  assert.throws(() => placeInput({...valid, ownerUid:'private-id'}));
  assert.throws(() => placeInput({...valid, latitude:NaN}));
  assert.throws(() => placeInput({...valid, longitude:181}));
  assert.throws(() => placeInput({...valid, imageCount:6}));
  assert.equal(placeInput(valid).name, 'Ella');
});

test('public destination is constructed without private identity or upload metadata', () => {
  const draft = {...placeInput(valid), ownerUid:'secret', email:'secret@example.com', input:valid, leaseUntil:123};
  const result = publicPlace(draft, ['places/random/images/0.jpg'], 'timestamp', 'geopoint');
  assert.deepEqual(Object.keys(result).sort(), ['name','description','category','address','city','country','location',
    'imagePaths','thumbnailPath','status','createdAt','updatedAt'].sort());
  assert.ok(!JSON.stringify(result).includes('secret'));
});

test('expanded travel categories and official website booking links are validated', () => {
  for (const category of ['Hotel','Mountain','River','Beach','Waterfall','Temple','Park','Adventure']) {
    assert.equal(placeInput({...valid,category}).category,category);
  }
  const input = placeInput({...valid,websiteUrl:'https://example.com',bookingUrl:'https://reserve.example.com/stay'});
  const published = publicPlace(input,['photo'],'timestamp','location');
  assert.equal(published.websiteUrl,'https://example.com/');
  assert.equal(published.bookingUrl,'https://reserve.example.com/stay');
  assert.throws(() => placeInput({...valid,websiteUrl:'javascript:alert(1)'}));
  assert.throws(() => placeInput({...valid,websiteUrl:'https://user:password@example.com'}));
  assert.throws(() => placeInput({...valid,bookingUrl:'https://example.com/book'}));
  assert.throws(() => placeInput({...valid,websiteUrl:'https://example.com',bookingUrl:'https://example.com.evil.test/book'}));
});
