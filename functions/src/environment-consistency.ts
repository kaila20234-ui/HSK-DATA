import { HttpsError } from "firebase-functions/v2/https";

export interface EnvironmentConsistencyConfig {
  appEnv: string;
  vtpassBaseUrl: string;
  paystackSecretKey: string;
}

export function isEnvironmentConsistent(
  config: EnvironmentConsistencyConfig,
): boolean {
  const expectedHost = config.appEnv === "production"
    ? "vtpass.com"
    : config.appEnv === "staging"
    ? "sandbox.vtpass.com"
    : null;
  const expectedKeyPrefix = config.appEnv === "production"
    ? "sk_live_"
    : config.appEnv === "staging"
    ? "sk_test_"
    : null;
  if (!expectedHost || !expectedKeyPrefix) return false;

  let host: string;
  try {
    host = new URL(config.vtpassBaseUrl).hostname;
  } catch {
    return false;
  }
  return host === expectedHost &&
    config.paystackSecretKey.startsWith(expectedKeyPrefix);
}

export function assertEnvironmentConsistent(
  config: EnvironmentConsistencyConfig,
): void {
  if (!isEnvironmentConsistent(config)) {
    throw new HttpsError(
      "failed-precondition",
      "Service not available yet.",
    );
  }
}
