const assert = require("node:assert/strict");
const { test } = require("node:test");
const {
  makeCustomerPasswordRecord,
  normalizeCustomerPhone,
  validateCustomerPassword,
  validateCustomerPin,
  verifyCustomerPassword,
} = require("../lib/customer-password.js");

test("accepts E.164 phone numbers and rejects malformed values", () => {
  assert.equal(normalizeCustomerPhone("+2348012345678"), "+2348012345678");
  for (const value of [
    "",
    "08012345678",
    "+0123456789",
    "+234 8012345678",
    "+1",
  ]) {
    assert.throws(
      () => normalizeCustomerPhone(value),
      (error) => error.code === "invalid-argument",
    );
  }
});

test("requires a long password with letters and numbers", () => {
  assert.equal(validateCustomerPassword("correct horse 8"), "correct horse 8");
  for (const value of [
    "short1",
    "onlylettersxx",
    "123456789012",
    " leading1password",
    "trailing1password ",
    "x".repeat(129) + "1",
  ]) {
    assert.throws(
      () => validateCustomerPassword(value),
      (error) => error.code === "invalid-argument",
    );
  }
});

test("accepts only six decimal digits for a new customer sign-in PIN", () => {
  assert.equal(validateCustomerPin("012345"), "012345");
  for (const value of ["12345", "1234567", "12a456", "", 123456]) {
    assert.throws(
      () => validateCustomerPin(value),
      (error) => error.code === "invalid-argument",
    );
  }
});

test("stores a salted scrypt hash and verifies without storing plaintext", () => {
  const password = "correct horse 8";
  const record = makeCustomerPasswordRecord(password);
  assert.equal(record.version, "scrypt-v1");
  assert.notEqual(record.hash, password);
  assert.notEqual(record.salt, password);
  assert.equal(
    verifyCustomerPassword(password, record),
    true,
  );
  assert.equal(
    verifyCustomerPassword("incorrect password 1", record),
    false,
  );
});
