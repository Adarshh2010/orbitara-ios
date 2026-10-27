// Checks the shared parser against the existing backend normalizer, with no HTTP requests.
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const android = path.resolve(__dirname, '../../Astrology 2');
const { normalizePalmReading } = require(path.join(android, 'backend/functions/src/services/palmReading'));
const cases = JSON.parse(fs.readFileSync(path.join(android, 'shared/build/palm-fixtures/contract.json'), 'utf8'));
for (const fixture of cases) {
  let expected = null;
  try { expected = normalizePalmReading(fixture.input); } catch (_) { }
  assert.deepEqual(fixture.output, expected);
}
console.log(`Palm contract parity passed: ${cases.length} cases match the backend's strict reading, annotation and metric rules.`);
