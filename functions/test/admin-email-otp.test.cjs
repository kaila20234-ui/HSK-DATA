const assert = require("node:assert/strict");
const { test } = require("node:test");
const {
  hashAdminOtp,
  matchesAdminOtp,
  normalizeAdminEmail,
  validateAdminOtp,
} = require("../lib/admin-email-otp.js");

test("normalizes valid admin emails and rejects malformed values", () => {
  assert.equal(
    normalizeAdminEmail("Admin@Example.com"),
    "admin@example.com",
  );
  for (const value of [
    "",
    "admin@example.com ",
    "not-an-email",
    "admin@example",
    "a".repeat(250) + "@example.com",
  ]) {
    assert.throws(
      () => normalizeAdminEmail(value),
      (error) => error.code === "invalid-argument",
    );
  }
});

test("validates OTPs as six decimal digits", () => {
  assert.equal(validateAdminOtp("012345"), "012345");
  for (const value of ["12345", "1234567", "12a456", 123456, ""]) {
    assert.throws(
      () => validateAdminOtp(value),
      (error) => error.code === "invalid-argument",
    );
  }
});

test("stores a keyed digest and compares verification codes safely", () => {
  const hash = hashAdminOtp(
    "admin@example.com",
    "012345",
    "long-test-secret-value-with-at-least-32-characters",
  );
  assert.equal(hash.length, 64);
  assert.equal(
    matchesAdminOtp(
      "admin@example.com",
      "012345",
      "long-test-secret-value-with-at-least-32-characters",
      hash,
    ),
    true,
  );
  assert.equal(
    matchesAdminOtp(
      "admin@example.com",
      "012346",
      "long-test-secret-value-with-at-least-32-characters",
      hash,
    ),
    false,
  );
  assert.equal(
    matchesAdminOtp(
      "other@example.com",
      "012345",
      "long-test-secret-value-with-at-least-32-characters",
      hash,
    ),
    false,
  );
  assert.throws(
    () => hashAdminOtp("admin@example.com", "012345", "short"),
    (error) => error.code === "failed-precondition",
  );
});
