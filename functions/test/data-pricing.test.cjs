const assert = require("node:assert/strict");
const { test } = require("node:test");
const {
  effectiveDataPrice,
  readSpecialAccountStatus,
  validateDataPrice,
  validateSpecialDataPrice,
} = require("../lib/data-pricing.js");

test("validates exact data prices as positive whole kobo", () => {
  assert.equal(validateDataPrice(50000, "Regular price"), 50000);
  for (const value of [0, -1, 1.5, Number.MAX_SAFE_INTEGER + 1, "50000"]) {
    assert.throws(
      () => validateDataPrice(value, "Regular price"),
      (error) => error.code === "invalid-argument",
    );
  }
});

test("allows a missing special price and rejects a price above regular", () => {
  assert.equal(validateSpecialDataPrice(null, 50000), null);
  assert.equal(validateSpecialDataPrice(45000, 50000), 45000);
  assert.throws(
    () => validateSpecialDataPrice(50001, 50000),
    (error) => error.code === "invalid-argument",
  );
});

test("selects the special price only for eligible accounts", () => {
  const plan = { priceKobo: 50000, specialPriceKobo: 45000 };
  assert.deepEqual(effectiveDataPrice(plan, false), {
    priceKobo: 50000,
    specialPriceApplied: false,
  });
  assert.deepEqual(effectiveDataPrice(plan, true), {
    priceKobo: 45000,
    specialPriceApplied: true,
  });
  assert.deepEqual(
    effectiveDataPrice({ priceKobo: 50000, specialPriceKobo: null }, true),
    { priceKobo: 50000, specialPriceApplied: false },
  );
});

test("rejects invalid stored data prices and account status", () => {
  assert.throws(
    () => effectiveDataPrice({ priceKobo: 50000, specialPriceKobo: 60000 }, true),
    (error) => error.code === "data-loss",
  );
  assert.equal(readSpecialAccountStatus(undefined), false);
  assert.equal(readSpecialAccountStatus(false), false);
  assert.equal(readSpecialAccountStatus(true), true);
  assert.throws(
    () => readSpecialAccountStatus("true"),
    (error) => error.code === "data-loss",
  );
});
