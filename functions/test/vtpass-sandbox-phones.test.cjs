const assert = require("node:assert/strict");
const { test } = require("node:test");
const {
  normalizePurchasePhone,
} = require("../lib/vtpass-sandbox-phones.js");

const scenarioPhones = [
  "08011111111",
  "201000000000",
  "500000000000",
  "400000000000",
  "300000000000",
];
const sandboxUrl = "https://sandbox.vtpass.com/api";

test("accepts documented scenario phones only for VTpass sandbox", () => {
  for (const phone of scenarioPhones) {
    assert.equal(
      normalizePurchasePhone(phone, "vtpass", sandboxUrl, "airtime"),
      phone,
    );
    assert.equal(
      normalizePurchasePhone(
        phone,
        "vtpass",
        "https://vtpass.com/api",
        "airtime",
      ),
      null,
    );
    assert.equal(
      normalizePurchasePhone(
        phone,
        "vtpass",
        "https://sandbox.vtpass.com.example/api",
        "airtime",
      ),
      null,
    );
    assert.equal(normalizePurchasePhone(phone, "vtpass", "", "airtime"), null);
    assert.equal(
      normalizePurchasePhone(phone, "vtpass", sandboxUrl, "electricity"),
      null,
    );
    assert.equal(
      normalizePurchasePhone(phone, "vtpass", sandboxUrl, "tv"),
      null,
    );
    assert.equal(
      normalizePurchasePhone(phone, "mock", sandboxUrl, "airtime"),
      null,
    );
  }
});

test("rejects undocumented numbers and continues normal phone normalization", () => {
  assert.equal(
    normalizePurchasePhone("999000000000", "vtpass", sandboxUrl, "airtime"),
    null,
  );
  assert.equal(
    normalizePurchasePhone(" +234 801 234 5678 ", "mock", "", "airtime"),
    "08012345678",
  );
});
