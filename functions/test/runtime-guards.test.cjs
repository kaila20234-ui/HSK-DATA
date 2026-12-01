const assert = require("node:assert/strict");
const { test } = require("node:test");
const {
  assertMockProviderIsEmulatorOnly,
} = require("../lib/providers/index.js");
const {
  isFunctionsEmulatorRuntime,
  requireFunctionsEmulator,
  shouldEnforceAppCheck,
} = require("../lib/runtime-guards.js");

test("mock provider is refused outside the Functions emulator", () => {
  assert.throws(
    () => assertMockProviderIsEmulatorOnly("mock", false),
    (error) =>
      error.code === "failed-precondition" &&
      error.message.includes("Service not available yet"),
  );
});

test("mock provider remains available in the Functions emulator", () => {
  assert.doesNotThrow(() => assertMockProviderIsEmulatorOnly("mock", true));
});

test("mock provider is available in the Functions emulator with K_SERVICE set", () => {
  assert.doesNotThrow(() =>
    assertMockProviderIsEmulatorOnly("mock", true),
  );
});

test("mock provider cannot be enabled in a Cloud Run production runtime", () => {
  assert.throws(
    () => assertMockProviderIsEmulatorOnly("mock", false),
    (error) =>
      error.code === "failed-precondition" &&
      error.message.includes("Service not available yet"),
  );
});

test("live provider selection is not rejected by the mock-only guard", () => {
  assert.doesNotThrow(() => assertMockProviderIsEmulatorOnly("live", false));
});

test("dev wallet funding is refused outside the Functions emulator", () => {
  assert.throws(
    () =>
      requireFunctionsEmulator(
        false,
        "Test wallet funding is available only in the emulator.",
      ),
    (error) =>
      error.code === "failed-precondition" &&
      error.message === "Test wallet funding is available only in the emulator.",
  );
});

test("dev wallet funding guard accepts only the Functions emulator", () => {
  assert.doesNotThrow(() =>
    requireFunctionsEmulator(
      true,
      "Test wallet funding is available only in the emulator.",
    ),
  );
});

test("dev wallet funding is enabled in the Functions emulator with K_SERVICE set", () => {
  assert.doesNotThrow(() =>
    requireFunctionsEmulator(
      true,
      "Test wallet funding is available only in the emulator.",
    ),
  );
});

test("dev wallet funding remains disabled in Cloud Run despite emulator flag", () => {
  assert.throws(
    () =>
      requireFunctionsEmulator(
        false,
        "Test wallet funding is available only in the emulator.",
      ),
    (error) =>
      error.code === "failed-precondition" &&
      error.message === "Test wallet funding is available only in the emulator.",
  );
});

test("App Check stays enforced whenever K_SERVICE is set", () => {
  assert.equal(shouldEnforceAppCheck("true", undefined, "true", "127.0.0.1:8080"), false);
  assert.equal(shouldEnforceAppCheck(undefined, undefined, undefined, ""), true);
  assert.equal(shouldEnforceAppCheck("true", "hsk-data", "true", ""), true);
  assert.equal(
    shouldEnforceAppCheck(
      "true",
      "us-central1-createPurchase",
      "true",
      "127.0.0.1:8080",
    ),
    true,
  );
});

test("emulator detection requires Firestore emulator host", () => {
  assert.equal(isFunctionsEmulatorRuntime("true", "hsk-data", "true", ""), false);
  assert.equal(
    isFunctionsEmulatorRuntime(
      "true",
      "us-central1-createPurchase",
      "true",
      "127.0.0.1:8080",
    ),
    true,
  );
});
