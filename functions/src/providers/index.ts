import { HttpsError } from "firebase-functions/v2/https";
import { isFunctionsEmulatorRuntime } from "../runtime-guards.js";
import { MockProvider } from "./mock-provider.js";
import type { ProviderAdapter } from "./provider-adapter.js";

export type { ProviderAdapter, ProviderRequest, ProviderResult } from "./provider-adapter.js";

export function assertMockProviderIsEmulatorOnly(
  provider = process.env.WALLET_PROVIDER ?? "mock",
  functionsEmulator = process.env.FUNCTIONS_EMULATOR,
  cloudRunService = process.env.K_SERVICE,
  firebaseDebugMode = process.env.FIREBASE_DEBUG_MODE,
): void {
  if (
    provider === "mock" &&
    !isFunctionsEmulatorRuntime(
      functionsEmulator,
      cloudRunService,
      firebaseDebugMode,
    )
  ) {
    throw new HttpsError(
      "failed-precondition",
      "Service not available yet. Real airtime, bill, and transfer delivery is not configured.",
    );
  }
}

export function getProviderAdapter(): ProviderAdapter {
  const provider = process.env.WALLET_PROVIDER ?? "mock";
  assertMockProviderIsEmulatorOnly(provider);
  if (provider === "mock") return new MockProvider();
  throw new HttpsError(
    "failed-precondition",
    `Wallet provider "${provider}" is not configured.`,
  );
}
