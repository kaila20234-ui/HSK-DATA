const assert = require("node:assert/strict");
const { test } = require("node:test");
const {
  assertMockProviderIsEmulatorOnly,
} = require("../lib/providers/index.js");
const {
  requireFunctionsEmulator,
} = require("../lib/runtime-guards.js");

test("mock provider is refused outside the Functions emulator", () => {
  assert.throws(
    () => assertMockProviderIsEmulatorOnly("mock", undefined),
    (error) =>
      error.code === "failed-precondition" &&
      error.message.includes("Service not available yet"),
  );
});

test("mock provider remains available in the Functions emulator", () => {
  assert.doesNotThrow(() => assertMockProviderIsEmulatorOnly("mock", "true"));
});

test("live provider selection is not rejected by the mock-only guard", () => {
  assert.doesNotThrow(() => assertMockProviderIsEmulatorOnly("live", undefined));
});

test("dev wallet funding is refused outside the Functions emulator", () => {
  assert.throws(
    () =>
      requireFunctionsEmulator(
        undefined,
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
      "true",
      "Test wallet funding is available only in the emulator.",
    ),
  );
});
