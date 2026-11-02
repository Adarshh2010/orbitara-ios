const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const service = require(path.resolve(process.argv[3], 'src/services/journalService.js'));
const fixtures = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
assert.ok(fixtures.length >= 3);
for (const fixture of fixtures) {
  const entries = service.decodeLegacy(fixture.payload);
  assert.equal(entries.length, 1);
  assert.equal(entries[0].id, fixture.entryID);
  assert.equal(service.hash(fixture.payload), fixture.hash);
  const chunks = service.chunks(fixture.payload);
  assert.equal(chunks.join(''), fixture.payload);
  assert.ok(chunks.every(chunk => chunk.length <= 50000 && Buffer.byteLength(chunk, 'utf8') <= 150000));
}
assert.ok(fixtures.some(fixture => Buffer.byteLength(fixture.payload, 'utf8') > 700000));
console.log('Actual backend decoder, SHA-256 and chunk protocol accepted native Unicode and large-page fixtures. No Firebase call executed.');
