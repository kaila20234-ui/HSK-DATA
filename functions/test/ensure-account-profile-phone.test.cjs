const assert = require("node:assert/strict");
const { test } = require("node:test");
const { resolveAccountProfilePhone } = require("../lib/account-profile-phone.js");

test("emulator accepts an authenticated token without a phone number", () => {
  const phone = resolveAccountProfilePhone("emulator-user-123", undefined, "true");

  assert.match(phone, /^\+2340000\d{7}$/);
  assert.equal(
    phone,
    resolveAccountProfilePhone("emulator-user-123", undefined, "true"),
  );
});

test("non-emulator invocation rejects the same token without a phone number", () => {
  assert.throws(
    () => resolveAccountProfilePhone("emulator-user-123", undefined, undefined),
    (error) =>
      error.code === "unauthenticated" &&
      error.message === "Verify your phone number before creating an account.",
  );
});
