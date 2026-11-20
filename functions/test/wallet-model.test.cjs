const assert = require("node:assert/strict");
const { test } = require("node:test");
const {
  idempotencyDocumentId,
} = require("../lib/transaction-idempotency.js");
const { isNonNegativeKobo } = require("../lib/wallet-model.js");

test("idempotency document IDs are stable for a user and key", () => {
  const firstId = idempotencyDocumentId("user-a", "request-123");

  assert.equal(firstId, idempotencyDocumentId("user-a", "request-123"));
  assert.notEqual(firstId, idempotencyDocumentId("user-b", "request-123"));
  assert.notEqual(firstId, idempotencyDocumentId("user-a", "request-456"));
  assert.match(firstId, /^[a-f0-9]{64}$/);
});

test("kobo amounts must be non-negative safe integers", () => {
  assert.equal(isNonNegativeKobo(0), true);
  assert.equal(isNonNegativeKobo(12345), true);
  assert.equal(isNonNegativeKobo(-1), false);
  assert.equal(isNonNegativeKobo(1.5), false);
  assert.equal(isNonNegativeKobo(Number.MAX_SAFE_INTEGER + 1), false);
  assert.equal(isNonNegativeKobo("100"), false);
});
