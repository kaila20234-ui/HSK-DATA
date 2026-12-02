const assert = require("node:assert/strict");
const { test } = require("node:test");
const { createVtpassRequestId } = require("../lib/providers/vtpass-request-id.js");

test("VTpass request ID begins with Lagos date and minute and has an alphanumeric suffix", () => {
  const requestId = createVtpassRequestId(
    new Date("2026-12-02T08:20:00.000Z"),
    "fixedSuffix123",
  );
  assert.equal(requestId, "202612020920fixedSuffix123");
  assert.match(requestId, /^\d{12}[A-Za-z0-9]+$/);
});

test("VTpass request ID rejects invalid timestamp or suffix data", () => {
  assert.throws(() =>
    createVtpassRequestId(new Date("invalid"), "suffix"),
  );
  assert.throws(() =>
    createVtpassRequestId(new Date("2026-12-02T08:20:00.000Z"), "bad-suffix"),
  );
});
