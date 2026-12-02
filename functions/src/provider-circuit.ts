export interface ProviderStatus {
  purchasesEnabled: boolean;
  fundingEnabled: boolean;
}

export function createProviderStatusCache(
  ttlMs: number,
  now: () => number = Date.now,
) {
  let expiresAt = 0;
  let value: ProviderStatus | null = null;
  return {
    async get(
      load: () => Promise<ProviderStatus>,
    ): Promise<ProviderStatus> {
      if (value && now() < expiresAt) return value;
      value = await load();
      expiresAt = now() + ttlMs;
      return value;
    },
    clear(): void {
      value = null;
      expiresAt = 0;
    },
  };
}

export function shouldOpenPurchasesCircuit(
  outcomeCount: number,
  threshold: number,
): boolean {
  return outcomeCount > threshold;
}

export function vtpassBalanceState(
  balanceKobo: number,
  alertThresholdKobo: number,
  hardFloorKobo: number,
): { alert: boolean; openCircuit: boolean } {
  return {
    alert: balanceKobo < alertThresholdKobo,
    openCircuit: balanceKobo < hardFloorKobo,
  };
}

export function validVtpassBalanceThresholds(
  alertThresholdKobo: number,
  hardFloorKobo: number,
): boolean {
  return Number.isSafeInteger(alertThresholdKobo) &&
    alertThresholdKobo > 0 &&
    Number.isSafeInteger(hardFloorKobo) &&
    hardFloorKobo >= 0 &&
    hardFloorKobo < alertThresholdKobo;
}
