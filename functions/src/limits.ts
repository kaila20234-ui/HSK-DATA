export const purchaseLimits = {
  maxAmountPerTransactionKobo: 10_000_000,
  maxDailyTotalKobo: 50_000_000,
  maxPurchasesPerMinute: 10,
} as const;

export const supportLimits = {
  maxReportsPerHour: 3,
} as const;

export const providerVerificationLimits = {
  maxVerificationsPerHour: 20,
} as const;

export const walletFundingLimits = {
  minAmountKobo: 10_000,
  maxAmountKobo: 10_000_000,
} as const;
