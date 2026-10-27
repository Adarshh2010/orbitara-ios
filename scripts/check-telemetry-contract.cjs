const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const { parseBody } = require(path.resolve(process.argv[3], 'src/telemetry/events.js'));
const batches = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
let accepted = 0;
for (const batch of batches) {
  const result = parseBody(batch);
  assert.equal(result.dropped, 0);
  assert.equal(result.events.length, batch.events.length);
  assert.equal(result.context.platform, 'ios');
  for (const event of result.events) {
    assert.ok(!Object.keys(event.props).some(key => /birth|name|email|question|journal|token|password/i.test(key)));
  }
  accepted += result.events.length;
}
assert.ok(accepted > 50);
console.log(`Actual backend parser accepted all ${accepted} native event fixtures across ${batches.length} batches.`);
