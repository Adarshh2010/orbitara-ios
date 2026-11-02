const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const { createHash } = require('node:crypto');
const { parseBody } = require(path.resolve(process.argv[3], 'src/telemetry/events.js'));
const { newId } = require(path.resolve(process.argv[3], 'src/admin/controlUtil.js'));
assert.match(newId('cmp'), /^cmp_[a-z]{12}$/, 'Native campaign ID validation must follow the current server generator');
const batches = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
let accepted = 0;
for (const batch of batches) {
  const result = parseBody(batch);
  assert.equal(result.dropped, 0);
  assert.equal(result.events.length, batch.events.length);
  assert.equal(result.context.platform, 'ios');
  for (const event of result.events) {
    assert.ok(!Object.keys(event.props).some(key => /birth|name|email|question|journal|token|password/i.test(key)));
    const original = batch.events.find(candidate => createHash('sha256').update(candidate.id).digest('hex') === event.receiptId);
    assert.ok(original);
    if (original.props.campaignId) assert.equal(event.props.campaignId, original.props.campaignId);
  }
  accepted += result.events.length;
}
assert.ok(accepted > 50);
console.log(`Actual backend parser accepted all ${accepted} native event fixtures across ${batches.length} batches.`);
