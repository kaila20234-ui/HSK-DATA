import { HttpsError } from "firebase-functions/v2/https";
import { isFunctionsEmulatorRuntime } from "../runtime-guards.js";
import { MockProvider } from "./mock-provider.js";
import { VtpassProvider, type VtpassProviderConfig } from "./vtpass.js";
import type { ProviderAdapter } from "./provider-adapter.js";

export type {
  ProviderAdapter,
  ProviderRequest,
  ProviderResult,
  ProviderVerificationRequest,
} from "./provider-adapter.js";

export interface ProviderAdapterConfig {
  provider?: string;
  vtpass?: VtpassProviderConfig;
}

export function assertMockProviderIsEmulatorOnly(
  provider = process.env.WALLET_PROVIDER ?? "mock",
  isEmulatorRuntime = isFunctionsEmulatorRuntime(),
): void {
  if (provider === "mock" && !isEmulatorRuntime) {
    throw new HttpsError(
      "failed-precondition",
      "Service not available yet. Real airtime, bill, and transfer delivery is not configured.",
    );
  }
}

export function getProviderAdapter(
  config: ProviderAdapterConfig = {},
): ProviderAdapter {
  const provider = config.provider ?? process.env.WALLET_PROVIDER ?? "mock";
  assertMockProviderIsEmulatorOnly(provider);
  if (provider === "mock") return new MockProvider();
  if (provider === "vtpass") {
    if (!config.vtpass) {
      throw new HttpsError(
        "failed-precondition",
        "VTpass provider is not configured.",
      );
    }
    return new VtpassProvider(config.vtpass);
  }
  throw new HttpsError(
    "failed-precondition",
    `Wallet provider "${provider}" is not configured.`,
  );
}
