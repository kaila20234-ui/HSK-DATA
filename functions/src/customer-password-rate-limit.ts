import { createHash } from "node:crypto";

export interface PasswordSignInLimit {
  attempts?: unknown;
  windowStartedAtMs?: unknown;
  alerted?: unknown;
}

export const passwordSignInLimits = {
  accountIpAttempts: 5,
  ipAttempts: 5_000,
  windowMs: 15 * 60 * 1000,
  documentTtlMs: 24 * 60 * 60 * 1000,
} as const;

export function passwordSignInIpLimitId(ipAddress: string): string {
  return createHash("sha256")
    .update(`customer-password-ip\0${ipAddress}`)
    .digest("hex");
}

export function passwordSignInLimitIds(uid: string, ipAddress: string) {
  const accountIpId = createHash("sha256")
    .update(`customer-password-account-ip\0${uid}\0${ipAddress}`)
    .digest("hex");
  const ipId = passwordSignInIpLimitId(ipAddress);
  return { accountIpId, ipId };
}

export function activePasswordSignInAttempts(
  limit: PasswordSignInLimit | undefined,
  now: number,
): number {
  const startedAt = limit?.windowStartedAtMs;
  const attempts = limit?.attempts;
  if (
    typeof startedAt !== "number" ||
    !Number.isSafeInteger(startedAt) ||
    now < startedAt ||
    now - startedAt >= passwordSignInLimits.windowMs ||
    typeof attempts !== "number" ||
    !Number.isSafeInteger(attempts) ||
    attempts < 0
  ) {
    return 0;
  }
  return attempts;
}
