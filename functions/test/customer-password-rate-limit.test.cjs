const assert = require("node:assert/strict");
const { test } = require("node:test");
const {
  activePasswordSignInAttempts,
  passwordSignInIpLimitId,
  passwordSignInLimitIds,
  passwordSignInLimits,
} = require("../lib/customer-password-rate-limit.js");

test("shared-IP threshold is tunable without weakening account-IP limits", () => {
  assert.equal(passwordSignInLimits.ipAttempts, 5_000);
  assert.equal(passwordSignInLimits.accountIpAttempts, 5);
});

test("password sign-in limits are scoped to a customer and source IP", () => {
  const first = passwordSignInLimitIds("customer-a", "203.0.113.1");
  assert.deepEqual(first, passwordSignInLimitIds("customer-a", "203.0.113.1"));
  assert.notEqual(
    first.accountIpId,
    passwordSignInLimitIds("customer-b", "203.0.113.1").accountIpId,
  );
  assert.notEqual(first.accountIpId, first.ipId);
  assert.equal(first.ipId, passwordSignInIpLimitId("203.0.113.1"));
  assert.equal(
    first.ipId,
    passwordSignInLimitIds("customer-b", "203.0.113.1").ipId,
  );
  assert.notEqual(
    first.ipId,
    passwordSignInLimitIds("customer-a", "203.0.113.2").ipId,
  );
  assert.ok(!JSON.stringify(first).includes("203.0.113.1"));
});

test("password sign-in attempts expire after the configured window", () => {
  const now = 1_800_000_000_000;
  const current = { attempts: 4, windowStartedAtMs: now };
  assert.equal(activePasswordSignInAttempts(current, now), 4);
  assert.equal(
    activePasswordSignInAttempts(current, now + passwordSignInLimits.windowMs),
    0,
  );
  assert.equal(
    activePasswordSignInAttempts(
      { attempts: 4, windowStartedAtMs: now + 1 },
      now,
    ),
    0,
  );
  assert.equal(
    activePasswordSignInAttempts(
      { attempts: Number.MAX_SAFE_INTEGER + 1, windowStartedAtMs: now },
      now,
    ),
    0,
  );
});
