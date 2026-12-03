import { getAuth } from "firebase-admin/auth";
import { initializeApp } from "firebase-admin/app";
import {
  FieldPath,
  FieldValue,
  Timestamp,
  getFirestore,
  type DocumentSnapshot,
  type Query,
} from "firebase-admin/firestore";
import { createHash, randomInt, randomUUID } from "node:crypto";
import { getMessaging } from "firebase-admin/messaging";
import { logger } from "firebase-functions";
import { createTransport } from "nodemailer";
import { HttpsError, onCall, onRequest } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { setGlobalOptions } from "firebase-functions/v2";
import { onDocumentUpdated } from "firebase-functions/v2/firestore";
import {
  defineInt,
  defineSecret,
  defineString,
} from "firebase-functions/params";
import type { MemoryOption } from "firebase-functions/v2";
import {
  hashAdminOtp,
  matchesAdminOtp,
  normalizeAdminEmail,
  validateAdminOtp,
} from "./admin-email-otp.js";
import {
  customerSignInPinLimits,
  makeCustomerPasswordRecord,
  normalizeCustomerPhone,
  validateCustomerPassword,
  validateCustomerPin,
  verifyCustomerPassword,
  type CustomerPasswordRecord,
} from "./customer-password.js";
import {
  activePasswordSignInAttempts,
  passwordSignInIpLimitId,
  passwordSignInLimitIds,
  passwordSignInLimits,
} from "./customer-password-rate-limit.js";
import { resolveAccountProfilePhone } from "./account-profile-phone.js";
import {
  effectiveDataPrice,
  readSpecialAccountStatus,
  validateDataPrice,
  validateSpecialDataPrice,
} from "./data-pricing.js";
import {
  providerVerificationLimits,
  purchaseLimits,
  supportLimits,
  walletFundingLimits,
} from "./limits.js";
import { idempotencyDocumentId } from "./transaction-idempotency.js";
import {
  assertEnvironmentConsistent,
  isEnvironmentConsistent,
} from "./environment-consistency.js";
import { normalizePurchasePhone } from "./vtpass-sandbox-phones.js";
import {
  createPaystackFundingService,
  HttpPaystackClient,
} from "./paystack-funding.js";
import {
  getProviderAdapter,
  type ProviderRequest,
} from "./providers/index.js";
import { createVtpassRequestId } from "./providers/vtpass-request-id.js";
import { createTimedCache } from "./catalog-cache.js";
import { processBounded } from "./bounded-reconciliation.js";
import {
  incrementWalletTotals,
  readWalletTotals,
} from "./wallet-totals.js";
import { runWithContentionRetry } from "./firestore-contention-retry.js";
import type { VtpassProviderConfig } from "./providers/vtpass.js";
import { VtpassProvider } from "./providers/vtpass.js";
import {
  createProviderStatusCache,
  shouldOpenPurchasesCircuit,
  validVtpassBalanceThresholds,
  vtpassBalanceState,
} from "./provider-circuit.js";
import type { CatalogItemRecord } from "./wallet-model.js";
import {
  getProfileData,
  updateProfileData,
  type ProfileDataStore,
} from "./profile-store.js";
import {
  changeTransactionPinData,
  hasTransactionPin,
  storeTransactionPinData,
  verifyTransactionPinData,
  type TransactionPinStore,
} from "./transaction-pin.js";
import {
  isFunctionsEmulatorRuntime,
  requireFunctionsEmulator,
  shouldEnforceAppCheck,
} from "./runtime-guards.js";

initializeApp();
const functionsRegion = defineString("FUNCTIONS_REGION");
const functionMaxInstances = defineInt("FUNCTION_MAX_INSTANCES", {
  default: 100,
});
const functionConcurrency = defineInt("FUNCTION_CONCURRENCY", {
  default: 40,
});
const functionTimeoutSeconds = defineInt("FUNCTION_TIMEOUT_SECONDS", {
  default: 120,
});
const functionScheduledMaxInstances = defineInt(
  "FUNCTION_SCHEDULED_MAX_INSTANCES",
  { default: 1 },
);
const functionTriggerMaxInstances = defineInt(
  "FUNCTION_TRIGGER_MAX_INSTANCES",
  { default: 10 },
);
const reconciliationTimeoutSeconds = defineInt(
  "FUNCTION_RECONCILIATION_TIMEOUT_SECONDS",
  { default: 300 },
);
const monitorTimeoutSeconds = defineInt("FUNCTION_MONITOR_TIMEOUT_SECONDS", {
  default: 60,
});
const functionMemory = defineString("FUNCTION_MEMORY", {
  default: "512MiB",
  input: {
    select: {
      options: [
        { label: "256 MiB", value: "256MiB" },
        { label: "512 MiB", value: "512MiB" },
        { label: "1 GiB", value: "1GiB" },
      ],
    },
  },
});
const minInstancesHot = defineInt("MIN_INSTANCES_HOT", { default: 0 });
const adminMaxInstances = defineInt("ADMIN_MAX_INSTANCES", { default: 2 });
const supportMaxInstances = defineInt("SUPPORT_MAX_INSTANCES", { default: 3 });
const vtpassMinBalanceKobo = defineInt("VTPASS_MIN_BALANCE_KOBO", {
  default: 10_000_000,
});
const vtpassHardFloorKobo = defineInt("VTPASS_HARD_FLOOR_KOBO", {
  default: 1_000_000,
});
const providerOutcomeThreshold = defineInt("PROVIDER_OUTCOME_THRESHOLD", {
  default: 5,
});
const walletProvider = defineString("WALLET_PROVIDER", { default: "mock" });
const paystackCustomerEmailDomain = defineString(
  "PAYSTACK_CUSTOMER_EMAIL_DOMAIN",
  { default: "example.com" },
);
const purchaseMaxAmountKobo = defineInt("PURCHASE_MAX_AMOUNT_KOBO", {
  default: purchaseLimits.maxAmountPerTransactionKobo,
});
const purchaseMaxDailyTotalKobo = defineInt("PURCHASE_MAX_DAILY_TOTAL_KOBO", {
  default: purchaseLimits.maxDailyTotalKobo,
});
const purchasesPerMinute = defineInt("PURCHASES_PER_MINUTE", {
  default: purchaseLimits.maxPurchasesPerMinute,
});
const supportMaxReportsPerHour = defineInt("SUPPORT_MAX_REPORTS_PER_HOUR", {
  default: supportLimits.maxReportsPerHour,
});
const providerVerificationsPerHour = defineInt(
  "PROVIDER_VERIFICATIONS_PER_HOUR",
  { default: providerVerificationLimits.maxVerificationsPerHour },
);
const walletFundingMinAmountKobo = defineInt(
  "WALLET_FUNDING_MIN_AMOUNT_KOBO",
  { default: walletFundingLimits.minAmountKobo },
);
const walletFundingMaxAmountKobo = defineInt(
  "WALLET_FUNDING_MAX_AMOUNT_KOBO",
  { default: walletFundingLimits.maxAmountKobo },
);
const memoryOption = (): MemoryOption => {
  const value = functionMemory.value().trim() || "512MiB";
  if (!["256MiB", "512MiB", "1GiB"].includes(value)) {
    throw new Error("FUNCTION_MEMORY must be a supported Functions memory size.");
  }
  return value as MemoryOption;
};
setGlobalOptions({
  region: functionsRegion,
  maxInstances: functionMaxInstances,
  concurrency: functionConcurrency,
  timeoutSeconds: functionTimeoutSeconds,
  memory: memoryOption(),
});

function runtimeOptions(
  options: {
    minInstances?: number;
    maxInstances?: number;
    timeoutSeconds?: number;
  } = {},
) {
  return {
    maxInstances: options.maxInstances ?? functionMaxInstances.value(),
    concurrency: functionConcurrency.value(),
    timeoutSeconds: options.timeoutSeconds ?? functionTimeoutSeconds.value(),
    memory: memoryOption(),
    ...options,
  };
}

function hotPathOptions() {
  return runtimeOptions({ minInstances: minInstancesHot.value() });
}

const enforceAppCheck = shouldEnforceAppCheck();
const providerStatusCache = createProviderStatusCache(15_000);
const providerCircuitWindowMs = 10 * 60 * 1000;
const vtpassAlertWindowMs = 60 * 60 * 1000;
const activeCatalogCache = createTimedCache<
  Array<{ id: string; data: Record<string, unknown> }>
>(60_000);
let activeCatalogRevision: string | null = null;
const adminOtpHashSecret = defineSecret("ADMIN_OTP_HASH_SECRET");
const adminSmtpHost = defineSecret("ADMIN_SMTP_HOST");
const adminSmtpPort = defineSecret("ADMIN_SMTP_PORT");
const adminSmtpUser = defineSecret("ADMIN_SMTP_USER");
const adminSmtpPassword = defineSecret("ADMIN_SMTP_PASSWORD");
const adminSmtpFrom = defineSecret("ADMIN_SMTP_FROM");
const paystackSecretKey = defineSecret("PAYSTACK_SECRET_KEY");
const paystackWebhookSigningSecret = defineSecret(
  "PAYSTACK_WEBHOOK_SIGNING_SECRET",
);
const appEnvironment = defineString("APP_ENV", {
  description: "Deployment environment used to validate payment credentials.",
  input: {
    select: {
      options: [
        { label: "Staging", value: "staging" },
        { label: "Production", value: "production" },
      ],
    },
  },
});
const vtpassApiKey = defineSecret("VTPASS_API_KEY");
const vtpassSecretKey = defineSecret("VTPASS_SECRET_KEY");
const vtpassPublicKey = defineSecret("VTPASS_PUBLIC_KEY");
const vtpassBaseUrl = defineString("VTPASS_BASE_URL", {
  default: "https://sandbox.vtpass.com/api",
});
const vtpassSecrets = [vtpassApiKey, vtpassSecretKey, vtpassPublicKey];
const paystackFunding = createPaystackFundingService({
  db: getFirestore(),
  client: new HttpPaystackClient(),
  getSecretKey: () => paystackSecretKey.value(),
  getSigningSecret: () => paystackWebhookSigningSecret.value(),
  minAmountKobo: walletFundingMinAmountKobo.value(),
  maxAmountKobo: walletFundingMaxAmountKobo.value(),
  customerEmailDomain: paystackCustomerEmailDomain.value(),
});

const adminEmailOtpSecrets = [
  adminOtpHashSecret,
  adminSmtpHost,
  adminSmtpPort,
  adminSmtpUser,
  adminSmtpPassword,
  adminSmtpFrom,
];
const localAdminOtpHashSecret =
  "local-emulator-only-admin-otp-hash-secret-32";

function readVtpassConfig(): VtpassProviderConfig {
  return {
    baseUrl: vtpassBaseUrl.value(),
    apiKey: vtpassApiKey.value(),
    secretKey: vtpassSecretKey.value(),
    publicKey: vtpassPublicKey.value(),
  };
}

function vtpassSecretsConfigured(config: VtpassProviderConfig): boolean {
  return Boolean(
    config.apiKey.trim() &&
      config.secretKey.trim() &&
      config.publicKey.trim(),
  );
}

function paystackSecretsConfigured(): boolean {
  return Boolean(
    paystackSecretKey.value().trim() &&
      paystackWebhookSigningSecret.value().trim(),
  );
}

function environmentConsistencyConfig() {
  return {
    appEnv: appEnvironment.value(),
    vtpassBaseUrl: vtpassBaseUrl.value(),
    paystackSecretKey: paystackSecretKey.value(),
  };
}

const providerStatusRef = () =>
  getFirestore().collection("systemStatus").doc("providers");

async function getProviderStatus(): Promise<{
  purchasesEnabled: boolean;
  fundingEnabled: boolean;
}> {
  return providerStatusCache.get(async () => {
    const snapshot = await providerStatusRef().get();
    return {
      purchasesEnabled: snapshot.get("purchasesEnabled") !== false,
      fundingEnabled: snapshot.get("fundingEnabled") !== false,
    };
  });
}

function clearProviderStatusCache(): void {
  providerStatusCache.clear();
}

async function writeHourlyProviderAlert(
  type: string,
  details: Record<string, unknown>,
): Promise<void> {
  const bucket = Math.floor(Date.now() / vtpassAlertWindowMs);
  const alertRef = getFirestore()
    .collection("adminAlerts")
    .doc(`${type}-${bucket}`);
  await getFirestore().runTransaction(async (transaction) => {
    const alert = await transaction.get(alertRef);
    if (alert.exists) return;
    transaction.create(alertRef, {
      type,
      status: "open",
      ...details,
      createdAt: FieldValue.serverTimestamp(),
    });
  });
}

async function openPurchasesCircuit(
  reason: string,
  details: Record<string, unknown>,
): Promise<void> {
  const db = getFirestore();
  const statusRef = db.collection("systemStatus").doc("providers");
  await db.runTransaction(async (transaction) => {
    const current = await transaction.get(statusRef);
    transaction.set(statusRef, {
      purchasesEnabled: false,
      fundingEnabled: current.get("fundingEnabled") !== false,
      purchasesDisabledReason: reason,
      purchasesDisabledAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true });
  });
  clearProviderStatusCache();
  await writeHourlyProviderAlert("provider_circuit_open", {
    reason,
    ...details,
  });
}

async function requireFundingEnabled(): Promise<void> {
  if (!(await getProviderStatus()).fundingEnabled) {
    throw new HttpsError(
      "failed-precondition",
      "Service temporarily unavailable.",
    );
  }
}

async function writeEnvironmentMismatchAlert(): Promise<void> {
  const hourBucket = Math.floor(Date.now() / (60 * 60 * 1000));
  const alertRef = getFirestore()
    .collection("adminAlerts")
    .doc(`environment-mismatch-${hourBucket}`);
  try {
    await getFirestore().runTransaction(async (transaction) => {
      const existing = await transaction.get(alertRef);
      if (!existing.exists) {
        transaction.create(alertRef, {
          type: "environment_configuration_mismatch",
          message: "Runtime environment configuration mismatch.",
          status: "open",
          createdAt: FieldValue.serverTimestamp(),
        });
      }
    });
  } catch (error) {
    console.error("Could not record environment configuration mismatch.", {
      errorName: error instanceof Error ? error.name : "unknown",
    });
  }
}

const guardedEnvironmentFunctions = [
  "getPaymentSetupStatus",
  "createPurchase",
  "createTransfer",
  "initializeWalletFunding",
];

function isEnvironmentGuardedFunctionRuntime(): boolean {
  if (process.env.FUNCTIONS_CONTROL_API === "true") return false;
  if (isFunctionsEmulatorRuntime()) return true;
  const serviceName = (process.env.K_SERVICE ?? "").toLowerCase();
  return guardedEnvironmentFunctions.some((name) =>
    serviceName.endsWith(name.toLowerCase())
  );
}

async function checkEnvironmentConsistencyAtStartup(): Promise<void> {
  if (
    !isEnvironmentGuardedFunctionRuntime() ||
    isEnvironmentConsistent(environmentConsistencyConfig())
  ) {
    return;
  }
  await writeEnvironmentMismatchAlert();
}

const environmentConsistencyStartup =
  checkEnvironmentConsistencyAtStartup();

async function requireEnvironmentConsistency(): Promise<void> {
  try {
    assertEnvironmentConsistent(environmentConsistencyConfig());
  } catch (error) {
    if (
      error instanceof HttpsError &&
      error.code === "failed-precondition" &&
      error.message === "Service not available yet."
    ) {
      await writeEnvironmentMismatchAlert();
    }
    throw error;
  }
}

function getConfiguredProviderAdapter(provider = walletProvider.value()) {
  return provider === "vtpass"
    ? getProviderAdapter({ provider, vtpass: readVtpassConfig() })
    : getProviderAdapter({ provider });
}

function getAdminOtpHashSecret(): string {
  return isFunctionsEmulatorRuntime()
    ? localAdminOtpHashSecret
    : adminOtpHashSecret.value();
}

export const customerPasswordStatus = onCall(
  { enforceAppCheck },
  async (request) => {
    const uid = requireUid(request);
    const credential = await getFirestore()
      .collection("customerCredentials")
      .doc(uid)
      .get();
    return { hasPassword: credential.exists };
  },
);

function requireVerifiedPhoneSession(request: {
  auth?: { uid: string; token: Record<string, unknown> } | null;
}): { uid: string; phoneNumber: string } {
  const uid = requireUid(request);
  const tokenPhoneNumber = request.auth?.token.phone_number;
  const firebase = request.auth?.token.firebase;
  const signInProvider =
    typeof firebase === "object" && firebase !== null &&
      "sign_in_provider" in firebase
      ? firebase.sign_in_provider
      : null;
  if (
    signInProvider !== "phone" ||
    typeof tokenPhoneNumber !== "string" ||
    !/^\+[1-9]\d{7,14}$/.test(tokenPhoneNumber)
  ) {
    throw new HttpsError(
      "unauthenticated",
      "Verify your phone number before setting a sign-in PIN.",
    );
  }
  return { uid, phoneNumber: tokenPhoneNumber };
}

export const setCustomerPassword = onCall(
  { enforceAppCheck },
  async (request) => {
    const { uid, phoneNumber } = requireVerifiedPhoneSession(request);
    const hasPin = request.data?.pin !== undefined;
    const hasPassword = request.data?.password !== undefined;
    if (hasPin && hasPassword) {
      throw new HttpsError(
        "invalid-argument",
        "Provide a sign-in PIN or a legacy password, not both.",
      );
    }
    const signInSecret = hasPin
      ? validateCustomerPin(request.data?.pin)
      : validateCustomerPassword(request.data?.password);
    const db = getFirestore();
    const userRef = db.collection("users").doc(uid);
    const credentialRef = db.collection("customerCredentials").doc(uid);
    const auditRef = db.collection("auditEvents").doc();

    await db.runTransaction(async (transaction) => {
      const [user, credential] = await Promise.all([
        transaction.get(userRef),
        transaction.get(credentialRef),
      ]);
      if (!user.exists || user.get("phoneNumber") !== phoneNumber) {
        throw new HttpsError(
          "failed-precondition",
          "Verify the phone number on this account before setting its sign-in PIN.",
        );
      }
      const isPasswordReset = credential.exists;
      transaction.set(credentialRef, makeCustomerPasswordRecord(signInSecret));
      transaction.create(auditRef, {
        event: isPasswordReset ? "customer_password_reset" : "customer_password_created",
        actorUid: uid,
        timestamp: FieldValue.serverTimestamp(),
      });
    });
    return {
      updated: true,
      customToken: await getAuth().createCustomToken(uid),
    };
  },
);

export const signInWithCustomerPassword = onCall(
  { enforceAppCheck, ...hotPathOptions() },
  async (request) => {
    const phoneNumber = normalizeCustomerPhone(request.data?.phoneNumber);
    const hasPin = request.data?.pin !== undefined;
    const hasPassword = request.data?.password !== undefined;
    const signInSecret = hasPin
      ? request.data?.pin
      : request.data?.password;
    if (
      (hasPin && hasPassword) ||
      typeof signInSecret !== "string" ||
      signInSecret.length === 0 ||
      signInSecret.length > 128
    ) {
      throw new HttpsError(
        "unauthenticated",
        "Phone number or sign-in credential is incorrect.",
      );
    }

    const db = getFirestore();
    const ipAddress = request.rawRequest.ip;
    if (typeof ipAddress !== "string" || ipAddress.length === 0) {
      throw new HttpsError(
        "unavailable",
        "Sign-in is temporarily unavailable. Try again later.",
      );
    }
    const ipLimitId = passwordSignInIpLimitId(ipAddress);
    const ipLimitRef = db
      .collection("customerPasswordSignInLimits")
      .doc(ipLimitId);
    const ipRequestAllowed = await db.runTransaction(async (transaction) => {
      const currentLimit = await transaction.get(ipLimitRef);
      const now = Date.now();
      const attempts = activePasswordSignInAttempts(currentLimit.data(), now);
      if (attempts >= passwordSignInLimits.ipAttempts) {
        if (currentLimit.get("alerted") !== true) {
          transaction.set(ipLimitRef, { alerted: true }, { merge: true });
          transaction.create(db.collection("auditEvents").doc(), {
            event: "customer_password_sign_in_ip_throttled",
            timestamp: FieldValue.serverTimestamp(),
          });
        }
        return false;
      }

      transaction.set(ipLimitRef, {
        attempts: attempts + 1,
        windowStartedAtMs:
          attempts === 0 ? now : currentLimit.get("windowStartedAtMs"),
        expiresAt: Timestamp.fromMillis(
          now + passwordSignInLimits.documentTtlMs,
        ),
        alerted: false,
      });
      return true;
    });
    if (!ipRequestAllowed) {
      throw new HttpsError(
        "resource-exhausted",
        "Too many sign-in attempts. Wait before trying again.",
      );
    }

    const users = await db.collection("users")
      .where("phoneNumber", "==", phoneNumber)
      .limit(2)
      .get();
    if (users.size !== 1) {
      throw new HttpsError(
        "unauthenticated",
        "Phone number or sign-in credential is incorrect.",
      );
    }
    const user = users.docs[0];
    if (!user) {
      throw new HttpsError(
        "unauthenticated",
        "Phone number or sign-in credential is incorrect.",
      );
    }

    const credentialRef = db.collection("customerCredentials").doc(user.id);
    const credentialSnapshot = await credentialRef.get();
    if (!credentialSnapshot.exists) {
      throw new HttpsError(
        "unauthenticated",
        "Phone number or sign-in credential is incorrect.",
      );
    }
    const credential = credentialSnapshot.data() as CustomerPasswordRecord;
    const credentialLockUntil = credential.lockedUntilMs;
    if (
      typeof credentialLockUntil === "number" &&
      Number.isSafeInteger(credentialLockUntil) &&
      credentialLockUntil > Date.now()
    ) {
      throw new HttpsError(
        "unauthenticated",
        "Phone number or sign-in credential is incorrect. If you've tried several times, wait before trying again.",
      );
    }
    const limitIds = passwordSignInLimitIds(user.id, ipAddress);
    const accountIpLimitRef = db
      .collection("customerPasswordSignInLimits")
      .doc(limitIds.accountIpId);
    const accountIpLimitSnapshot = await accountIpLimitRef.get();
    if (
      activePasswordSignInAttempts(accountIpLimitSnapshot.data(), Date.now()) >=
      passwordSignInLimits.accountIpAttempts
    ) {
      await db.runTransaction(async (transaction) => {
        const currentLimit = await transaction.get(accountIpLimitRef);
        if (currentLimit.get("alerted") === true) return;
        transaction.set(
          accountIpLimitRef,
          { alerted: true },
          { merge: true },
        );
        transaction.create(db.collection("auditEvents").doc(), {
          event: "customer_password_sign_in_throttled",
          actorUid: user.id,
          timestamp: FieldValue.serverTimestamp(),
        });
      });
      throw new HttpsError(
        "unauthenticated",
        "Phone number or sign-in credential is incorrect. If you've tried several times, wait before trying again.",
      );
    }
    const passwordMatches = verifyCustomerPassword(signInSecret, credential);
    const result = await db.runTransaction(async (transaction) => {
      const [current, accountIpLimit] = await Promise.all([
        transaction.get(credentialRef),
        transaction.get(accountIpLimitRef),
      ]);
      if (!current.exists) return { valid: false as const };

      const now = Date.now();
      const accountIpAttempts = activePasswordSignInAttempts(
        accountIpLimit.data(),
        now,
      );
      if (accountIpAttempts >= passwordSignInLimits.accountIpAttempts) {
        if (accountIpLimit.get("alerted") !== true) {
          transaction.set(
            accountIpLimitRef,
            { alerted: true },
            { merge: true },
          );
          transaction.create(db.collection("auditEvents").doc(), {
            event: "customer_password_sign_in_throttled",
            actorUid: user.id,
            timestamp: FieldValue.serverTimestamp(),
          });
        }
        return { rateLimited: true as const };
      }

      const storedRecord = current.data() as CustomerPasswordRecord;
      if (
        storedRecord.hash !== credential.hash ||
        storedRecord.salt !== credential.salt
      ) {
        return { valid: false as const };
      }
      const currentLockUntil = storedRecord.lockedUntilMs;
      if (
        typeof currentLockUntil === "number" &&
        Number.isSafeInteger(currentLockUntil) &&
        currentLockUntil > now
      ) {
        return { rateLimited: true as const };
      }
      if (!passwordMatches) {
        const previousFailures = storedRecord.failedAttempts;
        const failuresBeforeAttempt =
          typeof currentLockUntil === "number" &&
          Number.isSafeInteger(currentLockUntil) &&
          currentLockUntil <= now
            ? 0
            : typeof previousFailures === "number" &&
                Number.isSafeInteger(previousFailures) &&
                previousFailures >= 0
              ? previousFailures
              : 0;
        const failedAttempts = failuresBeforeAttempt + 1;
        const lockedUntilMs =
          failedAttempts >= customerSignInPinLimits.failedAttempts
            ? now + customerSignInPinLimits.lockoutMs
            : null;
        const windowStartedAtMs =
          accountIpAttempts === 0 ? now : accountIpLimit.get("windowStartedAtMs");
        const expiresAt = Timestamp.fromMillis(
          now + passwordSignInLimits.documentTtlMs,
        );
        transaction.set(accountIpLimitRef, {
          attempts: accountIpAttempts + 1,
          windowStartedAtMs,
          expiresAt,
          alerted: false,
        });
        transaction.update(credentialRef, {
          failedAttempts,
          lockedUntilMs,
          updatedAt: FieldValue.serverTimestamp(),
        });
        if (lockedUntilMs !== null) {
          transaction.create(db.collection("auditEvents").doc(), {
            event: "customer_password_sign_in_locked",
            actorUid: user.id,
            timestamp: FieldValue.serverTimestamp(),
          });
        }
        return { valid: false as const };
      }
      transaction.delete(accountIpLimitRef);
      transaction.update(credentialRef, {
        failedAttempts: 0,
        lockedUntilMs: null,
        updatedAt: FieldValue.serverTimestamp(),
      });
      return { valid: true as const };
    });

    if ("rateLimited" in result || !result.valid) {
      throw new HttpsError(
        "unauthenticated",
        "Phone number or sign-in credential is incorrect. If you've tried several times, wait before trying again.",
      );
    }
    return {
      customToken: await getAuth().createCustomToken(user.id),
    };
  },
);

export const requestAdminEmailOtp = onCall(
  {
    enforceAppCheck,
    ...runtimeOptions({ maxInstances: adminMaxInstances.value() }),
    secrets: adminEmailOtpSecrets,
  },
  async (request) => {
    const email = normalizeAdminEmail(request.data?.email);
    let user;
    try {
      user = await getAuth().getUserByEmail(email);
    } catch (error) {
      if (
        typeof error === "object" &&
        error !== null &&
        "code" in error &&
        error.code === "auth/user-not-found"
      ) {
        return { accepted: true };
      }
      throw error;
    }

    if (user.email?.toLowerCase() !== email || !user.emailVerified ||
        user.customClaims?.admin !== true) {
      return { accepted: true };
    }

    const db = getFirestore();
    const otpRef = db.collection("adminEmailOtps").doc(user.uid);
    const now = Date.now();
    const generatedOtp = randomInt(100_000, 1_000_000).toString();
    const codeHash = hashAdminOtp(
      email,
      generatedOtp,
      getAdminOtpHashSecret(),
    );
    const shouldSend = await db.runTransaction(async (transaction) => {
      const current = await transaction.get(otpRef);
      const requestTimes = Array.isArray(current.get("requestTimesMs"))
        ? current.get("requestTimesMs").filter(
            (value: unknown): value is number =>
              typeof value === "number" &&
              Number.isSafeInteger(value) &&
              value > now - 60 * 60 * 1000,
          )
        : [];
      const lastSentAtMs = current.get("lastSentAtMs");
      if (
        (typeof lastSentAtMs === "number" && lastSentAtMs > now - 60_000) ||
        requestTimes.length >= 5
      ) {
        return false;
      }
      transaction.set(otpRef, {
        email,
        codeHash,
        expiresAtMs: now + 5 * 60 * 1000,
        attempts: 0,
        lastSentAtMs: now,
        requestTimesMs: [...requestTimes, now],
        updatedAt: FieldValue.serverTimestamp(),
      });
      return true;
    });

    if (!shouldSend) return { accepted: true };

    if (isFunctionsEmulatorRuntime()) {
      return { accepted: true, debugCode: generatedOtp };
    }

    const port = Number.parseInt(adminSmtpPort.value(), 10);
    if (!Number.isSafeInteger(port) || port < 1 || port > 65_535) {
      throw new HttpsError(
        "failed-precondition",
        "Email delivery is not configured correctly.",
      );
    }
    const transporter = createTransport({
      host: adminSmtpHost.value(),
      port,
      secure: port === 465,
      auth: {
        user: adminSmtpUser.value(),
        pass: adminSmtpPassword.value(),
      },
    });
    try {
      await transporter.sendMail({
        from: adminSmtpFrom.value(),
        to: email,
        subject: "Your HSK-DATA admin sign-in code",
        text:
          `Your HSK-DATA admin verification code is ${generatedOtp}.\n\n` +
          "It expires in 5 minutes. If you did not request this code, " +
          "you can ignore this email.",
      });
    } catch (error) {
      await db.runTransaction(async (transaction) => {
        const current = await transaction.get(otpRef);
        if (current.get("codeHash") === codeHash) {
          transaction.update(otpRef, {
            codeHash: null,
            expiresAtMs: Date.now(),
            updatedAt: FieldValue.serverTimestamp(),
          });
        }
      });
      console.error("Could not send admin sign-in email.", {
        errorName: error instanceof Error ? error.name : "unknown",
      });
      throw new HttpsError(
        "unavailable",
        "Could not send the verification email. Try again later.",
      );
    }
    return { accepted: true };
  },
);

export const verifyAdminEmailOtp = onCall(
  {
    enforceAppCheck,
    ...runtimeOptions({ maxInstances: adminMaxInstances.value() }),
    secrets: [adminOtpHashSecret],
  },
  async (request) => {
    const email = normalizeAdminEmail(request.data?.email);
    const otp = validateAdminOtp(request.data?.code);
    let user;
    try {
      user = await getAuth().getUserByEmail(email);
    } catch (error) {
      if (
        typeof error === "object" &&
        error !== null &&
        "code" in error &&
        error.code === "auth/user-not-found"
      ) {
        throw new HttpsError("unauthenticated", "Verification code is invalid or expired.");
      }
      throw error;
    }
    if (user.email?.toLowerCase() !== email || !user.emailVerified ||
        user.customClaims?.admin !== true) {
      throw new HttpsError("unauthenticated", "Verification code is invalid or expired.");
    }

    const db = getFirestore();
    const otpRef = db.collection("adminEmailOtps").doc(user.uid);
    const verification = await db.runTransaction(async (transaction) => {
      const stored = await transaction.get(otpRef);
      if (!stored.exists) return { valid: false as const };
      const attempts = stored.get("attempts");
      const expiresAtMs = stored.get("expiresAtMs");
      if (
        typeof attempts !== "number" ||
        !Number.isSafeInteger(attempts) ||
        attempts >= 5 ||
        typeof expiresAtMs !== "number" ||
        expiresAtMs <= Date.now() ||
        stored.get("email") !== email
      ) {
        transaction.delete(otpRef);
        return { valid: false as const };
      }
      if (
        !matchesAdminOtp(
          email,
          otp,
          getAdminOtpHashSecret(),
          stored.get("codeHash"),
        )
      ) {
        transaction.update(otpRef, { attempts: attempts + 1 });
        return { valid: false as const };
      }
      transaction.delete(otpRef);
      transaction.create(db.collection("auditEvents").doc(), {
        event: "admin_email_otp_verified",
        actorUid: user.uid,
        timestamp: FieldValue.serverTimestamp(),
      });
      return { valid: true as const };
    });

    if (!verification.valid) {
      throw new HttpsError("unauthenticated", "Verification code is invalid or expired.");
    }

    const refreshedUser = await getAuth().getUser(user.uid);
    if (
      refreshedUser.email?.toLowerCase() !== email ||
      !refreshedUser.emailVerified ||
      refreshedUser.customClaims?.admin !== true
    ) {
      throw new HttpsError("permission-denied", "Administrator access is required.");
    }
    return {
      customToken: await getAuth().createCustomToken(user.uid),
    };
  },
);

export const getPaymentSetupStatus = onCall(
  {
    enforceAppCheck,
    secrets: [
      paystackSecretKey,
      paystackWebhookSigningSecret,
      ...vtpassSecrets,
    ],
  },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError(
        "unauthenticated",
        "Sign in before checking payment setup.",
      );
    }

    await environmentConsistencyStartup;
    const provider = walletProvider.value();
    const mockProviderInEmulator =
      provider === "mock" && isFunctionsEmulatorRuntime();
    const config = readVtpassConfig();
    const environmentConsistent = isEnvironmentConsistent(
      environmentConsistencyConfig(),
    );
    if (!environmentConsistent) await writeEnvironmentMismatchAlert();
    const paymentConfigured =
      environmentConsistent && paystackSecretsConfigured();
    const paymentCollection = paymentConfigured
      ? "paystack"
      : "not_configured";
    const productionVtpassReady =
      provider === "vtpass" &&
      vtpassSecretsConfigured(config) &&
      config.baseUrl === "https://vtpass.com/api" &&
      paymentConfigured &&
      !isFunctionsEmulatorRuntime();
    const providerStatus = await getProviderStatus();
    const transactionsEnabled =
      environmentConsistent &&
      providerStatus.purchasesEnabled &&
      (mockProviderInEmulator || productionVtpassReady);
    const paymentMessage = paymentCollection === "paystack"
      ? "Paystack wallet funding is configured."
      : "Payment collection is not configured.";
    return {
      transactionsEnabled,
      fundingEnabled:
        environmentConsistent && providerStatus.fundingEnabled && paymentConfigured,
      providers: {
        airtimeAndBills: provider,
        paymentCollection,
      },
      message:
        provider === "mock" && !mockProviderInEmulator
          ? `Service not available yet. Real airtime, bill, and transfer delivery is not configured. ${paymentMessage}`
          : transactionsEnabled
          ? mockProviderInEmulator
            ? `Wallet transactions use the mock provider and do not move real money. ${paymentMessage}`
            : `VTpass purchases and Paystack wallet funding are configured.`
          : `The configured wallet provider is unavailable. ${paymentMessage}`,
    };
  },
);

export const initializeWalletFunding = onCall(
  {
    enforceAppCheck,
    ...hotPathOptions(),
    secrets: [paystackSecretKey],
  },
  async (request) => {
    const uid = requireUid(request);
    await environmentConsistencyStartup;
    await requireEnvironmentConsistency();
    await requireFundingEnabled();
    const amountKobo = request.data?.amountKobo;
    if (
      typeof amountKobo !== "number" ||
      !Number.isSafeInteger(amountKobo) ||
      amountKobo < walletFundingMinAmountKobo.value() ||
      amountKobo > walletFundingMaxAmountKobo.value()
    ) {
      throw new HttpsError(
        "invalid-argument",
        "Funding amount must be between ₦100 and ₦100,000.",
      );
    }
    const idempotencyKey = validateIdempotencyKey(
      request.data?.idempotencyKey,
    );
    return paystackFunding.initialize(uid, { amountKobo, idempotencyKey });
  },
);

export const verifyWalletFunding = onCall(
  { enforceAppCheck, secrets: [paystackSecretKey] },
  async (request) => {
    const uid = requireUid(request);
    const reference = request.data?.reference;
    if (
      typeof reference !== "string" ||
      reference.length < 1 ||
      reference.length > 128 ||
      !/^[A-Za-z0-9_-]+$/.test(reference)
    ) {
      throw new HttpsError("invalid-argument", "Funding reference is invalid.");
    }
    return { credited: await paystackFunding.verify(uid, reference) };
  },
);

export const paystackWebhook = onRequest(
  {
    ...hotPathOptions(),
    secrets: [paystackSecretKey, paystackWebhookSigningSecret],
  },
  async (request, response) => {
    try {
      const status = await paystackFunding.handleWebhook(
        request.rawBody,
        request.get("Paystack-Signature"),
        request.get("x-paystack-signature"),
      );
      response
        .status(status)
        .send(status === 401 ? "Unauthorized" : status === 400 ? "Bad request" : "OK");
    } catch (error) {
      console.error("Could not process Paystack webhook.", {
        errorName: error instanceof Error ? error.name : "unknown",
      });
      response.status(500).send("Webhook processing failed.");
    }
  },
);

export const ensureAccountProfile = onCall(
  { enforceAppCheck },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError(
        "unauthenticated",
        "Verify your phone number before creating an account.",
      );
    }
    const phoneNumber = resolveAccountProfilePhone(
      uid,
      request.auth?.token.phone_number,
      isFunctionsEmulatorRuntime() ? "true" : undefined,
    );

    const db = getFirestore();
    const profileRef = db.collection("users").doc(uid);
    const walletRef = db.collection("wallets").doc(uid);

    for (let attempt = 0; attempt < 10; attempt += 1) {
      const accountNumber = randomInt(1_000_000_000, 10_000_000_000).toString();
      const accountNumberRef = db
        .collection("accountNumbers")
        .doc(accountNumber);

      const result = await db.runTransaction(async (transaction) => {
        const profile = await transaction.get(profileRef);
        const wallet = await transaction.get(walletRef);
        if (profile.exists) {
          const existingAccountNumber = profile.get("accountNumber");
          if (typeof existingAccountNumber !== "string") {
            throw new HttpsError(
              "data-loss",
              "The account profile is missing its account number.",
            );
          }
          transaction.update(profileRef, {
            phoneNumber,
            updatedAt: FieldValue.serverTimestamp(),
          });
          if (!wallet.exists) {
            transaction.create(walletRef, {
              balanceKobo: 0,
              currency: "NGN",
              updatedAt: FieldValue.serverTimestamp(),
            });
          }
          return {
            accountNumber: existingAccountNumber,
            isNewAccount: false,
          };
        }

        const reservedNumber = await transaction.get(accountNumberRef);
        if (reservedNumber.exists) return null;
        // Retired account numbers remain reserved; they are never re-issued.

        transaction.create(accountNumberRef, {
          uid,
          createdAt: FieldValue.serverTimestamp(),
        });
        transaction.create(profileRef, {
          phoneNumber,
          accountNumber,
          createdAt: FieldValue.serverTimestamp(),
          updatedAt: FieldValue.serverTimestamp(),
        });
        transaction.create(walletRef, {
          balanceKobo: 0,
          currency: "NGN",
          updatedAt: FieldValue.serverTimestamp(),
        });
        return { accountNumber, isNewAccount: true };
      });

      if (result != null) {
        return { ...result, phoneNumber };
      }
    }

    throw new HttpsError(
      "resource-exhausted",
      "Could not assign an account number. Please try again.",
    );
  },
);

const transactionStatuses = new Set([
  "pending",
  "processing",
  "success",
  "failed",
  "reversed",
  "needs_review",
]);

export const getWalletSummary = onCall(
  { enforceAppCheck, ...hotPathOptions() },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError(
        "unauthenticated",
        "Sign in before viewing your wallet.",
      );
    }

    const db = getFirestore();
    const walletRef = db.collection("wallets").doc(uid);
    const summary = await runWithContentionRetry(db, async (transaction) => {
      const wallet = await transaction.get(walletRef);
      const totals = await readWalletTotals(db, transaction, uid, wallet);
      if (!wallet.exists) {
        transaction.create(walletRef, {
          balanceKobo: 0,
          ...totals,
          currency: "NGN",
          updatedAt: FieldValue.serverTimestamp(),
        });
        return { balanceKobo: 0, ...totals };
      }

      const balance = wallet.get("balanceKobo");
      if (
        typeof balance !== "number" ||
        !Number.isSafeInteger(balance) ||
        balance < 0
      ) {
        throw new HttpsError(
          "data-loss",
          "The wallet balance is invalid. Please contact support.",
        );
      }
      if (
        wallet.get("totalInKobo") === undefined ||
        wallet.get("totalOutKobo") === undefined
      ) {
        transaction.update(walletRef, totals);
      }
      return { balanceKobo: balance, ...totals };
    });

    return summary;
  },
);

export const listTransactions = onCall(
  { enforceAppCheck, ...hotPathOptions() },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError(
        "unauthenticated",
        "Sign in before viewing your transactions.",
      );
    }

    const limit = request.data?.limit ?? 20;
    const status = request.data?.status;
    const cursor = request.data?.cursor;
    if (
      typeof limit !== "number" ||
      !Number.isInteger(limit) ||
      limit < 1 ||
      limit > 100
    ) {
      throw new HttpsError(
        "invalid-argument",
        "Transaction page size must be from 1 to 100.",
      );
    }
    if (
      status != null &&
      (typeof status !== "string" || !transactionStatuses.has(status))
    ) {
      throw new HttpsError("invalid-argument", "Transaction status is invalid.");
    }
    if (cursor != null && (typeof cursor !== "string" || cursor.length > 1500)) {
      throw new HttpsError("invalid-argument", "Transaction cursor is invalid.");
    }

    const db = getFirestore();
    let query: Query = db
      .collection("transactions")
      .where("uid", "==", uid);
    if (status != null) query = query.where("status", "==", status);
    query = query.orderBy("createdAt", "desc").orderBy("__name__", "desc");

    if (cursor != null) {
      const cursorSnapshot = await db
        .collection("transactions")
        .doc(cursor)
        .get();
      if (!cursorSnapshot.exists || cursorSnapshot.get("uid") !== uid) {
        throw new HttpsError("invalid-argument", "Transaction cursor is invalid.");
      }
      if (status != null && cursorSnapshot.get("status") !== status) {
        throw new HttpsError("invalid-argument", "Transaction cursor is invalid.");
      }
      query = query.startAfter(cursorSnapshot as DocumentSnapshot);
    }

    const page = await query.limit(limit).get();
    return {
      transactions: page.docs.map((snapshot) => ({
        id: snapshot.id,
        ...snapshot.data(),
      })),
      nextCursor: page.docs.length === limit
        ? page.docs[page.docs.length - 1]?.id ?? null
        : null,
    };
  },
);

export const getCatalog = onCall(
  { enforceAppCheck, ...hotPathOptions() },
  async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError(
      "unauthenticated",
      "Sign in before viewing available services.",
    );
  }

  const db = getFirestore();
  const [catalogRevisionSnapshot, user] = await Promise.all([
    db.collection("catalogMeta").doc("airtimeNetworks").get(),
    db.collection("users").doc(uid).get(),
  ]);
  const catalogRevision = catalogRevisionSnapshot.updateTime
    ? `${catalogRevisionSnapshot.updateTime.seconds}:${catalogRevisionSnapshot.updateTime.nanoseconds}`
    : "missing";
  if (catalogRevision !== activeCatalogRevision) {
    activeCatalogCache.clear();
    activeCatalogRevision = catalogRevision;
  }
  const catalog = await activeCatalogCache.get(async () => {
    const snapshot = await db
      .collection("catalog")
      .where("active", "==", true)
      .get();
    return snapshot.docs.map((document) => ({
      id: document.id,
      data: document.data(),
    }));
  });
  const isSpecialAccount = readSpecialAccountStatus(
    user.get("isSpecialAccount"),
  );
  const items: Array<Record<string, unknown>> = catalog.map(
    ({ id, data: item }) => {
      const publicItem = { ...item };
      delete publicItem.specialPriceKobo;
      const effectivePrice = item.service === "data"
        ? effectiveDataPrice(item, isSpecialAccount)
        : { priceKobo: item.priceKobo, specialPriceApplied: false };
      return {
        id,
        ...publicItem,
        priceKobo: effectivePrice.priceKobo,
        specialPriceApplied: effectivePrice.specialPriceApplied,
      };
    },
  );
  return items
    .sort((left, right) => {
      const serviceOrder = String(left.service).localeCompare(
        String(right.service),
      );
      if (serviceOrder !== 0) return serviceOrder;
      const networkOrder = String(left.network ?? "").localeCompare(
        String(right.network ?? ""),
      );
      if (networkOrder !== 0) return networkOrder;
      return Number(left.priceKobo) - Number(right.priceKobo);
      },
    );
});

function requireAdmin(request: {
  auth?: unknown;
}): string {
  const auth = request.auth;
  if (
    typeof auth !== "object" ||
    auth === null ||
    !("uid" in auth) ||
    typeof auth.uid !== "string"
  ) {
    throw new HttpsError("unauthenticated", "Sign in to administer HSK-DATA.");
  }
  if (
    !("token" in auth) ||
    typeof auth.token !== "object" ||
    auth.token === null ||
    !("admin" in auth.token) ||
    auth.token.admin !== true
  ) {
    throw new HttpsError("permission-denied", "Administrator access is required.");
  }
  return auth.uid;
}

export const closeProviderCircuitBreaker = onCall(
  {
    enforceAppCheck,
    ...runtimeOptions({ maxInstances: adminMaxInstances.value() }),
  },
  async (request) => {
    const actorUid = requireAdmin(request);
    const db = getFirestore();
    const statusRef = db.collection("systemStatus").doc("providers");
    const auditRef = db.collection("auditEvents").doc();
    await db.runTransaction(async (transaction) => {
      await transaction.get(statusRef);
      transaction.set(statusRef, {
        purchasesEnabled: true,
        fundingEnabled: true,
        purchasesDisabledReason: FieldValue.delete(),
        purchasesDisabledAt: FieldValue.delete(),
        updatedAt: FieldValue.serverTimestamp(),
      }, { merge: true });
      transaction.create(auditRef, {
        event: "provider_circuit_closed",
        actorUid,
        timestamp: FieldValue.serverTimestamp(),
      });
    });
    clearProviderStatusCache();
    return { closed: true };
  },
);

export const getAdminDataPlans = onCall(
  {
    enforceAppCheck,
    ...runtimeOptions({ maxInstances: adminMaxInstances.value() }),
  },
  async (request) => {
    requireAdmin(request);
    const snapshot = await getFirestore()
      .collection("catalog")
      .where("service", "==", "data")
      .get();
    const plans: Array<Record<string, unknown>> = snapshot.docs
      .map((document) => ({
        id: document.id,
        ...document.data(),
        specialPriceKobo: document.get("specialPriceKobo") ?? null,
      }));
    return plans.sort((left, right) =>
      String(left.network).localeCompare(String(right.network)) ||
      Number(left.priceKobo) - Number(right.priceKobo)
    );
  },
);

function adminUserResponse(
  uid: string,
  user: Record<string, unknown>,
): Record<string, unknown> {
  return {
    uid,
    fullName: typeof user.fullName === "string" ? user.fullName : "",
    phoneNumber:
      typeof user.phoneNumber === "string" ? user.phoneNumber : "",
    accountNumber:
      typeof user.accountNumber === "string" ? user.accountNumber : "",
    isSpecialAccount: readSpecialAccountStatus(user.isSpecialAccount),
  };
}

export const searchAdminUsers = onCall(
  {
    enforceAppCheck,
    ...runtimeOptions({ maxInstances: adminMaxInstances.value() }),
  },
  async (request) => {
    requireAdmin(request);
    const search = request.data?.query;
    if (
      typeof search !== "string" ||
      search.trim() !== search ||
      search.length < 3 ||
      search.length > 254 ||
      search.includes("/")
    ) {
      throw new HttpsError(
        "invalid-argument",
        "Enter at least three characters of a user ID or phone number.",
      );
    }

    const users = getFirestore().collection("users");
    const lookups: Promise<DocumentSnapshot | null>[] = [
      users.doc(search).get().then((snapshot) =>
        snapshot.exists ? snapshot : null
      ),
    ];
    const normalizedPhone = search.replace(/[\s()-]/g, "");
    if (/^(?:\+234\d{10}|0\d{10})$/.test(normalizedPhone)) {
      const e164Phone = normalizedPhone.startsWith("0")
        ? `+234${normalizedPhone.slice(1)}`
        : normalizedPhone;
      lookups.push(
        users.where("phoneNumber", "==", e164Phone).limit(10).get()
          .then((snapshot) => snapshot.docs[0] ?? null),
      );
    }

    const snapshots = await Promise.all(lookups);
    const results = new Map<string, Record<string, unknown>>();
    for (const snapshot of snapshots) {
      if (snapshot?.exists) {
        results.set(
          snapshot.id,
          adminUserResponse(snapshot.id, snapshot.data() ?? {}),
        );
      }
    }
    return [...results.values()];
  },
);

export const listAdminUsers = onCall(
  {
    enforceAppCheck,
    ...runtimeOptions({ maxInstances: adminMaxInstances.value() }),
  },
  async (request) => {
    requireAdmin(request);
    const limit = request.data?.limit ?? 25;
    const cursor = request.data?.cursor;
    if (
      typeof limit !== "number" ||
      !Number.isSafeInteger(limit) ||
      limit < 1 ||
      limit > 50 ||
      (cursor !== undefined &&
        (typeof cursor !== "string" ||
          cursor.length === 0 ||
          cursor.includes("/")))
    ) {
      throw new HttpsError("invalid-argument", "User page request is invalid.");
    }

    let query = getFirestore()
      .collection("users")
      .orderBy(FieldPath.documentId());
    if (typeof cursor === "string") query = query.startAfter(cursor);
    const page = await query.limit(limit + 1).get();
    const hasMore = page.docs.length > limit;
    const documents = page.docs.slice(0, limit);
    return {
      users: documents.map((document) =>
        adminUserResponse(document.id, document.data())
      ),
      nextCursor: hasMore ? documents[documents.length - 1]?.id ?? null : null,
    };
  },
);

export const updateDataPlanPricing = onCall(
  {
    enforceAppCheck,
    ...runtimeOptions({ maxInstances: adminMaxInstances.value() }),
  },
  async (request) => {
    const actorUid = requireAdmin(request);
    const catalogItemId = request.data?.catalogItemId;
    if (
      typeof catalogItemId !== "string" ||
      catalogItemId.length === 0 ||
      catalogItemId.length > 150 ||
      catalogItemId.includes("/")
    ) {
      throw new HttpsError("invalid-argument", "Data plan is invalid.");
    }

    const regularPriceKobo = validateDataPrice(
      request.data?.regularPriceKobo,
      "Regular price",
    );
    const specialPriceKobo = validateSpecialDataPrice(
      request.data?.specialPriceKobo,
      regularPriceKobo,
    );
    const db = getFirestore();
    const planRef = db.collection("catalog").doc(catalogItemId);
    const airtimeNetworksRef = db
      .collection("catalogMeta")
      .doc("airtimeNetworks");
    const auditRef = db.collection("auditEvents").doc();

    await db.runTransaction(async (transaction) => {
      const [plan, airtimeNetworksSnapshot] = await Promise.all([
        transaction.get(planRef),
        transaction.get(airtimeNetworksRef),
      ]);
      if (!plan.exists || plan.get("service") !== "data") {
        throw new HttpsError("not-found", "Data plan was not found.");
      }

      const previous = {
        regularPriceKobo: validateDataPrice(
          plan.get("priceKobo"),
          "Current regular price",
        ),
        specialPriceKobo: plan.get("specialPriceKobo") ?? null,
      };
      let activeNetworks = airtimeNetworksSnapshot.get("activeNetworks");
      if (!Array.isArray(activeNetworks) ||
          !activeNetworks.every((network) => typeof network === "string")) {
        const activeAirtime = await transaction.get(
          db.collection("catalog")
            .where("active", "==", true),
        );
        activeNetworks = [
          ...new Set(
            activeAirtime.docs
              .filter((item) => item.get("service") === "airtime")
              .map((item) => item.get("network"))
              .filter((network): network is string =>
                typeof network === "string"
              )
              .map((network) => network.toLowerCase()),
          ),
        ].sort();
      }
      transaction.update(planRef, {
        priceKobo: regularPriceKobo,
        specialPriceKobo,
        updatedAt: FieldValue.serverTimestamp(),
      });
      transaction.set(airtimeNetworksRef, {
        activeNetworks,
        updatedAt: FieldValue.serverTimestamp(),
      });
      transaction.create(auditRef, {
        event: "data_plan_pricing_changed",
        actorUid,
        catalogItemId,
        previous,
        current: { regularPriceKobo, specialPriceKobo },
        timestamp: FieldValue.serverTimestamp(),
      });
    });

    activeCatalogCache.clear();
    return { updated: true };
  },
);

export const setSpecialAccountStatus = onCall(
  {
    enforceAppCheck,
    ...runtimeOptions({ maxInstances: adminMaxInstances.value() }),
  },
  async (request) => {
    const actorUid = requireAdmin(request);
    const targetUid = request.data?.uid;
    const isSpecialAccount = request.data?.isSpecialAccount;
    if (
      typeof targetUid !== "string" ||
      targetUid.trim() !== targetUid ||
      targetUid.length === 0 ||
      targetUid.length > 128 ||
      targetUid.includes("/") ||
      typeof isSpecialAccount !== "boolean"
    ) {
      throw new HttpsError("invalid-argument", "Account status request is invalid.");
    }

    const db = getFirestore();
    const userRef = db.collection("users").doc(targetUid);
    const auditRef = db.collection("auditEvents").doc();
    await db.runTransaction(async (transaction) => {
      const user = await transaction.get(userRef);
      if (!user.exists) {
        throw new HttpsError("not-found", "User account was not found.");
      }
      const previous = readSpecialAccountStatus(user.get("isSpecialAccount"));
      transaction.update(userRef, {
        isSpecialAccount,
        updatedAt: FieldValue.serverTimestamp(),
      });
      transaction.create(auditRef, {
        event: "special_account_status_changed",
        actorUid,
        targetUid,
        previous,
        current: isSpecialAccount,
        timestamp: FieldValue.serverTimestamp(),
      });
    });
    return { updated: true, isSpecialAccount };
  },
);

const validateTransactionPin = (value: unknown): string => {
  if (typeof value !== "string" || !/^\d{4}$/.test(value)) {
    throw new HttpsError(
      "invalid-argument",
      "PIN must be a four-digit number.",
    );
  }
  return value;
};

export const storeTransactionPin = onCall({ enforceAppCheck }, async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Sign in before saving your PIN.");
  }

  const pin = validateTransactionPin(request.data?.pin);
  await storeTransactionPinData(transactionPinStore, uid, pin);

  return { stored: true };
});

export const registerFcmToken = onCall(
  { enforceAppCheck },
  async (request) => {
    const uid = requireUid(request);
    const token = request.data?.token;
    const platform = request.data?.platform;
    if (
      typeof token !== "string" ||
      token.length < 20 ||
      token.length > 4096 ||
      typeof platform !== "string" ||
      !["android", "iOS", "linux", "macOS", "windows", "fuchsia", "web"]
        .includes(platform)
    ) {
      throw new HttpsError("invalid-argument", "Notification token is invalid.");
    }
    const tokenId = createHash("sha256").update(token).digest("hex");
    await getFirestore().collection("fcmTokens").doc(tokenId).set({
      uid,
      token,
      platform,
      updatedAt: FieldValue.serverTimestamp(),
    });
    return { registered: true };
  },
);

export const unregisterFcmToken = onCall(
  { enforceAppCheck },
  async (request) => {
    const uid = requireUid(request);
    const token = request.data?.token;
    if (
      typeof token !== "string" ||
      token.length < 20 ||
      token.length > 4096
    ) {
      throw new HttpsError("invalid-argument", "Notification token is invalid.");
    }
    const tokenId = createHash("sha256").update(token).digest("hex");
    const tokenRef = getFirestore().collection("fcmTokens").doc(tokenId);
    await getFirestore().runTransaction(async (transaction) => {
      const tokenSnapshot = await transaction.get(tokenRef);
      if (tokenSnapshot.exists && tokenSnapshot.get("uid") === uid) {
        transaction.delete(tokenRef);
      }
    });
    return { unregistered: true };
  },
);

const notificationPreferenceKeys = new Set([
  "transactions",
  "promotions",
  "security_alerts",
  "product_updates",
]);

export const updateNotificationPreferences = onCall(
  { enforceAppCheck },
  async (request) => {
    const uid = requireUid(request);
    const preferences = request.data?.preferences;
    if (
      typeof preferences !== "object" ||
      preferences === null ||
      Array.isArray(preferences)
    ) {
      throw new HttpsError(
        "invalid-argument",
        "Notification preferences are invalid.",
      );
    }
    const values = preferences as Record<string, unknown>;
    if (
      Object.keys(values).length === 0 ||
      Object.entries(values).some(
        ([key, enabled]) =>
          !notificationPreferenceKeys.has(key) ||
          typeof enabled !== "boolean",
      )
    ) {
      throw new HttpsError(
        "invalid-argument",
        "Notification preferences are invalid.",
      );
    }
    const userRef = getFirestore().collection("users").doc(uid);
    await getFirestore().runTransaction(async (transaction) => {
      const user = await transaction.get(userRef);
      const current = user.get("notificationPreferences");
      const saved =
        typeof current === "object" && current !== null
          ? (current as Record<string, unknown>)
          : {};
      transaction.set(
        userRef,
        {
          notificationPreferences: { ...saved, ...values },
          updatedAt: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
    });
    return { saved: true };
  },
);

const supportReportCategories = new Set([
  "Service issue",
  "Transaction or account",
  "Security concern",
  "Other",
]);

export const submitSupportReport = onCall(
  {
    enforceAppCheck,
    ...runtimeOptions({ maxInstances: supportMaxInstances.value() }),
  },
  async (request) => {
    const uid = requireUid(request);
    const category = request.data?.category;
    const description = request.data?.description;
    const appVersion = request.data?.appVersion;
    if (
      typeof category !== "string" ||
      !supportReportCategories.has(category) ||
      typeof description !== "string" ||
      description.trim().length < 10 ||
      description.trim().length > 1000 ||
      (appVersion !== undefined &&
        (typeof appVersion !== "string" || appVersion.length > 40))
    ) {
      throw new HttpsError(
        "invalid-argument",
        "Support report details are invalid.",
      );
    }

    const db = getFirestore();
    const now = Date.now();
    const windowMillis = 60 * 60 * 1000;
    const limitRef = db.collection("supportRateLimits").doc(uid);
    const reportRef = db.collection("supportRequests").doc();
    await db.runTransaction(async (transaction) => {
      const limitSnapshot = await transaction.get(limitRef);
      const windowStart = limitSnapshot.get("windowStartedAt");
      const previousCount = limitSnapshot.get("count");
      const isCurrentWindow =
        windowStart instanceof Timestamp &&
        now - windowStart.toMillis() < windowMillis;
      const count =
        isCurrentWindow &&
        typeof previousCount === "number" &&
        Number.isSafeInteger(previousCount) &&
        previousCount >= 0
        ? previousCount
        : 0;
      if (count >= supportMaxReportsPerHour.value()) {
        throw new HttpsError(
          "resource-exhausted",
          "Support report limit reached. Try again later.",
        );
      }

      transaction.set(limitRef, {
        windowStartedAt: isCurrentWindow
          ? windowStart
          : Timestamp.fromMillis(now),
        count: count + 1,
        updatedAt: FieldValue.serverTimestamp(),
      });
      transaction.create(reportRef, {
        uid,
        category,
        description: description.trim(),
        ...(typeof appVersion === "string" ? { appVersion } : {}),
        status: "open",
        createdAt: FieldValue.serverTimestamp(),
      });
    });
    return { submitted: true, reportId: reportRef.id };
  },
);

async function sendTransactionNotification(
  uid: string,
  transactionId: string,
  status: "success" | "failed",
  amountKobo: number,
): Promise<void> {
  try {
    if (isFunctionsEmulatorRuntime()) {
      console.info("Skipping FCM delivery in the Functions emulator.", {
        transactionId,
        status,
      });
      return;
    }

    const db = getFirestore();
    const [user, tokenSnapshots] = await Promise.all([
      db.collection("users").doc(uid).get(),
      db.collection("fcmTokens").where("uid", "==", uid).get(),
    ]);
    const preferences = user.get("notificationPreferences");
    const transactionsEnabled =
      typeof preferences !== "object" ||
      preferences === null ||
      typeof (preferences as Record<string, unknown>).transactions !== "boolean"
        ? true
        : (preferences as Record<string, unknown>).transactions === true;
    if (!transactionsEnabled) return;

    const tokenDocs = tokenSnapshots.docs.filter(
      (snapshot) => typeof snapshot.get("token") === "string",
    );
    const tokens = tokenDocs.map((snapshot) => snapshot.get("token") as string);
    if (tokens.length === 0) return;

    const title = status === "success" ? "Transaction successful" : "Transaction failed";
    const body =
      status === "success"
        ? `Your transaction for ₦${(amountKobo / 100).toFixed(2)} was successful.`
        : `Your transaction for ₦${(amountKobo / 100).toFixed(2)} failed. A refund has been issued.`;
    const response = await getMessaging().sendEachForMulticast({
      tokens,
      notification: { title, body },
      data: { transactionId, status },
    });
    const staleTokens = response.responses.flatMap((result, index) =>
      !result.success &&
      [
        "messaging/registration-token-not-registered",
        "messaging/invalid-registration-token",
      ].includes(result.error?.code ?? "")
        ? [tokenDocs[index]]
        : [],
    );
    if (staleTokens.length > 0) {
      const batch = db.batch();
      for (const staleToken of staleTokens) batch.delete(staleToken.ref);
      await batch.commit();
    }
    if (response.failureCount > 0) {
      console.error("Some transaction notifications could not be delivered.", {
        transactionId,
        failureCount: response.failureCount,
      });
    }
  } catch (error) {
    console.error("Could not send transaction notification.", {
      transactionId,
      errorName: error instanceof Error ? error.name : "unknown",
    });
  }
}

export const notifyTransactionStatusChange = onDocumentUpdated(
  {
    document: "transactions/{transactionId}",
    ...runtimeOptions({
      maxInstances: functionTriggerMaxInstances.value(),
    }),
  },
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    const transactionId = event.params.transactionId;
    if (
      !before ||
      !after ||
      before.status === after.status ||
      (after.status !== "success" && after.status !== "failed") ||
      typeof after.uid !== "string" ||
      typeof after.amountKobo !== "number" ||
      !Number.isSafeInteger(after.amountKobo)
    ) {
      return;
    }

    const db = getFirestore();
    const markerRef = db.collection("transactionNotifications").doc(transactionId);
    const claimed = await db.runTransaction(async (transaction) => {
      const marker = await transaction.get(markerRef);
      if (marker.get("status") === "sent") return false;
      const startedAt = marker.get("startedAt");
      if (
        marker.get("status") === "sending" &&
        startedAt instanceof Timestamp &&
        Date.now() - startedAt.toMillis() < 10 * 60 * 1000
      ) {
        return false;
      }
      transaction.set(markerRef, {
        status: "sending",
        transactionId,
        updatedAt: FieldValue.serverTimestamp(),
        startedAt: Timestamp.now(),
      });
      return true;
    });
    if (!claimed) return;

    await sendTransactionNotification(
      after.uid,
      transactionId,
      after.status,
      after.amountKobo,
    );
    await markerRef.set({
      status: "sent",
      sentAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true });
  },
);

const transactionPinStore: TransactionPinStore = {
  runTransaction(action) {
    const db = getFirestore();
    const userRefFor = (uid: string) => db.collection("users").doc(uid);
    return db.runTransaction(async (firestoreTransaction) =>
      action({
        async get(uid) {
          const snapshot = await firestoreTransaction.get(userRefFor(uid));
          return snapshot.data();
        },
        merge(uid, values) {
          firestoreTransaction.set(
            userRefFor(uid),
            {
              ...values,
              ...(values.transactionPin
                ? {
                    transactionPin: {
                      ...(values.transactionPin as Record<string, unknown>),
                      updatedAt: FieldValue.serverTimestamp(),
                    },
                  }
                : {}),
            },
            { merge: true },
          );
        },
        audit(event, result) {
          firestoreTransaction.create(
            db.collection("auditEvents").doc(),
            {
              event,
              result,
              timestamp: FieldValue.serverTimestamp(),
            },
          );
        },
      }),
    );
  },
};

const devCreditAmountKobo = 100_000;
const supportedPurchaseServices = new Set([
  "airtime",
  "data",
  "electricity",
  "tv",
]);
const purchaseDetailFields = new Set([
  "network",
  "phone",
  "plan",
  "planCode",
  "catalogItemId",
  "provider",
  "meterNumber",
  "meterType",
  "smartcardNumber",
  "planName",
  "note",
]);

function requireUid(request: { auth?: { uid: string } | null }): string {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Sign in before making a transaction.");
  }
  return uid;
}

function validateIdempotencyKey(value: unknown): string {
  if (
    typeof value !== "string" ||
    value.length < 8 ||
    value.length > 128 ||
    !/^[A-Za-z0-9_-]+$/.test(value)
  ) {
    throw new HttpsError("invalid-argument", "Transaction key is invalid.");
  }
  return value;
}

function hashNormalizedRequest(value: unknown): string {
  const serialized = JSON.stringify(value);
  if (typeof serialized !== "string") {
    throw new Error("Could not serialize normalized transaction request.");
  }
  return createHash("sha256").update(serialized).digest("hex");
}

function normalizeDetailsForHash(
  details: Record<string, string>,
): Record<string, string> {
  return Object.fromEntries(
    Object.entries(details).sort(([left], [right]) =>
      left < right ? -1 : left > right ? 1 : 0
    ),
  );
}

function validateCustomAirtimeAmount(value: unknown): number {
  if (
    typeof value !== "number" ||
    !Number.isSafeInteger(value) ||
    value < 10_000 ||
    value > purchaseMaxAmountKobo.value()
  ) {
    throw new HttpsError(
      "invalid-argument",
      "Enter an airtime amount between ₦100 and ₦100,000.",
    );
  }
  return value;
}

function validateDetails(
  value: unknown,
  providerName = "",
  providerBaseUrl = "",
  service = "",
): Record<string, string> {
  if (
    typeof value !== "object" ||
    value === null ||
    Array.isArray(value)
  ) {
    throw new HttpsError("invalid-argument", "Transaction details are invalid.");
  }
  const source = value as Record<string, unknown>;
  if (Object.keys(source).some((key) => !purchaseDetailFields.has(key))) {
    throw new HttpsError(
      "invalid-argument",
      "Transaction details contain unsupported fields.",
    );
  }
  const details: Record<string, string> = {};
  for (const [key, rawValue] of Object.entries(source)) {
    if (
      typeof rawValue !== "string" ||
      rawValue.trim().length === 0 ||
      rawValue.length > (key === "note" ? 80 : 160)
    ) {
      throw new HttpsError(
        "invalid-argument",
        `Transaction detail "${key}" is invalid.`,
      );
    }
    details[key] = rawValue.trim();
  }
  if ("phone" in details) {
    const phone = normalizePurchasePhone(
      details.phone ?? "",
      providerName,
      providerBaseUrl,
      service,
    );
    if (!phone) {
      throw new HttpsError(
        "invalid-argument",
        "Enter a valid Nigerian phone number.",
      );
    }
    details.phone = phone;
  }
  if (
    "meterNumber" in details &&
    !/^[A-Za-z0-9-]{5,30}$/.test(details.meterNumber ?? "")
  ) {
    throw new HttpsError("invalid-argument", "Meter number is invalid.");
  }
  if (
    "smartcardNumber" in details &&
    !/^[A-Za-z0-9-]{5,30}$/.test(details.smartcardNumber ?? "")
  ) {
    throw new HttpsError("invalid-argument", "Smartcard number is invalid.");
  }
  if (
    "meterType" in details &&
    !["Prepaid", "Postpaid"].includes(details.meterType ?? "")
  ) {
    throw new HttpsError("invalid-argument", "Meter type is invalid.");
  }
  return details;
}

function validateCatalogItem(
  item: Record<string, unknown> | undefined,
  service: string,
  details: Record<string, string>,
): CatalogItemRecord {
  if (
    !item ||
    item.active !== true ||
    item.service !== service ||
    (item.network !== null && typeof item.network !== "string") ||
    typeof item.planCode !== "string" ||
    typeof item.name !== "string" ||
    typeof item.validity !== "string" ||
    typeof item.priceKobo !== "number" ||
    !Number.isSafeInteger(item.priceKobo) ||
    item.priceKobo <= 0
  ) {
    throw new HttpsError(
      "failed-precondition",
      "This service option is no longer available. Refresh the catalog.",
    );
  }
  const network = item.network as string | null;
  if (
    details.planCode !== undefined &&
    details.planCode !== item.planCode
  ) {
    throw new HttpsError("invalid-argument", "Selected service plan is invalid.");
  }
  if (
    details.network !== undefined &&
    details.network.toLowerCase() !== network?.toLowerCase()
  ) {
    throw new HttpsError("invalid-argument", "Selected network is invalid.");
  }
  if (
    details.provider !== undefined &&
    details.provider.toLowerCase() !== network?.toLowerCase()
  ) {
    throw new HttpsError("invalid-argument", "Selected provider is invalid.");
  }
  if (service === "tv" && details.planName !== undefined &&
      details.planName !== item.name) {
    throw new HttpsError("invalid-argument", "Selected TV plan is invalid.");
  }
  return {
    network,
    service: service as CatalogItemRecord["service"],
    planCode: item.planCode,
    name: item.name,
    validity: item.validity,
    priceKobo: item.priceKobo,
    active: true,
  };
}

function readPurchaseLimits(
  value: Record<string, unknown> | undefined,
  amountKobo: number,
  nowMs: number,
): { dailyDate: string; dailyTotalKobo: number; purchaseTimestamps: number[] } {
  const dailyDate = new Date(nowMs).toISOString().slice(0, 10);
  const storedTimestamps = Array.isArray(value?.purchaseTimestamps)
    ? value.purchaseTimestamps.filter(
        (timestamp): timestamp is number =>
          typeof timestamp === "number" &&
          Number.isSafeInteger(timestamp) &&
          timestamp > nowMs - 60_000,
      )
    : [];
  if (storedTimestamps.length >= purchasesPerMinute.value()) {
    throw new HttpsError(
      "resource-exhausted",
      "Too many transactions. Please wait a minute and try again.",
    );
  }
  const dailyTotal =
    value?.dailyDate === dailyDate &&
    typeof value.dailyTotalKobo === "number" &&
    Number.isSafeInteger(value.dailyTotalKobo)
      ? value.dailyTotalKobo
      : 0;
  if (dailyTotal + amountKobo > purchaseMaxDailyTotalKobo.value()) {
    throw new HttpsError(
      "resource-exhausted",
      "This transaction exceeds your daily wallet limit.",
    );
  }
  return {
    dailyDate,
    dailyTotalKobo: dailyTotal + amountKobo,
    purchaseTimestamps: [...storedTimestamps, nowMs],
  };
}

async function verifyPinForTransaction(uid: string, value: unknown) {
  const pin = validateTransactionPin(value);
  if (!(await hasTransactionPin(transactionPinStore, uid))) {
    throw new HttpsError(
      "failed-precondition",
      "Set up a transaction PIN before making a purchase.",
    );
  }
  const result = await verifyTransactionPinData(
    transactionPinStore,
    uid,
    pin,
  );
  if (!result.valid) {
    throw new HttpsError("permission-denied", "Incorrect PIN. Please try again.");
  }
}

function transactionResponse(
  id: string,
  data: Record<string, unknown>,
): Record<string, unknown> {
  return {
    transactionId: id,
    status: data.status,
    amountKobo: data.amountKobo,
    feeKobo: data.feeKobo ?? 0,
    details: data.details ?? {},
    providerReference: data.providerReference ?? id,
    ...(typeof data.providerToken === "string"
      ? { providerToken: data.providerToken }
      : {}),
    ...(typeof data.providerUnits === "string"
      ? { providerUnits: data.providerUnits }
      : {}),
    failureReason: data.failureReason ?? null,
    createdAt: data.createdAt ?? data.updatedAt ?? Timestamp.now(),
    updatedAt: data.updatedAt ?? data.createdAt ?? Timestamp.now(),
  };
}

async function applyProviderFailureRefund(
  transactionId: string,
  failureReason: string,
  reference: string | null,
  failureCode?: string,
): Promise<Record<string, unknown> | null> {
  const db = getFirestore();
  const transactionRef = db.collection("transactions").doc(transactionId);
  const ledgerRef = db.collection("ledgerEntries").doc(randomUUID());
  const alertRef = failureCode === "018"
    ? db.collection("adminAlerts").doc(`vtpass-wallet-low-${transactionId}`)
    : null;
  const transition = await runWithContentionRetry(db, async (transaction) => {
    const transactionSnapshot = await transaction.get(transactionRef);
    if (!transactionSnapshot.exists) {
      return null;
    }
    const transactionData = transactionSnapshot.data() ?? {};
    if (transactionData.status !== "processing") {
      return { response: transactionResponse(transactionId, transactionData) };
    }
    const uid = transactionData?.uid;
    const amountKobo = transactionData?.amountKobo;
    if (
      typeof uid !== "string" ||
      typeof amountKobo !== "number" ||
      !Number.isSafeInteger(amountKobo) ||
      amountKobo <= 0
    ) {
      throw new HttpsError("data-loss", "Cannot safely refund this transaction.");
    }
    const walletRef = db.collection("wallets").doc(uid);
    const [walletSnapshot, alertSnapshot] = await Promise.all([
      transaction.get(walletRef),
      alertRef ? transaction.get(alertRef) : Promise.resolve(null),
    ]);
    const walletTotals = await readWalletTotals(db, transaction, uid, walletSnapshot);
    const currentBalance = walletSnapshot.get("balanceKobo");
    if (
      typeof currentBalance !== "number" ||
      !Number.isSafeInteger(currentBalance) ||
      currentBalance < 0 ||
      !Number.isSafeInteger(currentBalance + amountKobo)
    ) {
      throw new HttpsError("data-loss", "Cannot safely refund this wallet.");
    }
    const totalsAfterRefund = incrementWalletTotals(
      walletTotals,
      "credit",
      amountKobo,
    );
    const updatedAt = Timestamp.now();
    transaction.update(walletRef, {
      balanceKobo: currentBalance + amountKobo,
      ...totalsAfterRefund,
      updatedAt,
    });
    transaction.create(ledgerRef, {
      uid,
      type: "credit",
      amountKobo,
      balanceAfterKobo: currentBalance + amountKobo,
      transactionId,
      reason: "provider_failure_refund",
      createdAt: FieldValue.serverTimestamp(),
    });
    transaction.update(transactionRef, {
      status: "failed",
      providerReference: reference,
      failureReason,
      providerFailureCode: failureCode ?? null,
      ...(failureCode === "018"
        ? {
            providerOutcome: "insufficient_balance",
            providerOutcomeAt: updatedAt,
          }
        : {}),
      updatedAt,
    });
    if (alertRef && alertSnapshot && !alertSnapshot.exists) {
      transaction.create(alertRef, {
        type: "vtpass_wallet_insufficient_balance",
        transactionId,
        providerCode: "018",
        createdAt: FieldValue.serverTimestamp(),
        status: "open",
      });
    }
    return {
      response: transactionResponse(transactionId, {
        ...transactionData,
        status: "failed",
        providerReference: reference,
        failureReason,
        providerFailureCode: failureCode ?? null,
        ...(failureCode === "018"
          ? {
              providerOutcome: "insufficient_balance",
              providerOutcomeAt: updatedAt,
            }
          : {}),
        updatedAt,
      }),
    };
  });
  if (transition === null) return null;
  return transition.response;
}

async function applyProviderSuccess(
  transactionId: string,
  reference: string | null,
  providerToken?: string,
  providerUnits?: string,
): Promise<Record<string, unknown> | null> {
  const db = getFirestore();
  const transactionRef = db.collection("transactions").doc(transactionId);
  const transition = await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(transactionRef);
    if (!snapshot.exists) return null;
    const transactionData = snapshot.data() ?? {};
    if (transactionData.status !== "processing") {
      return { response: transactionResponse(transactionId, transactionData) };
    }
    const updatedAt = Timestamp.now();
    const updates = {
      status: "success",
      providerReference: reference,
      ...(providerToken ? { providerToken } : {}),
      ...(providerUnits ? { providerUnits } : {}),
      failureReason: null,
      updatedAt,
    };
    const uid = transactionData.uid;
    const amountKobo = transactionData.amountKobo;
    if (
      typeof uid !== "string" ||
      typeof amountKobo !== "number" ||
      !Number.isSafeInteger(amountKobo)
    ) {
      throw new HttpsError("data-loss", "Successful transaction data is invalid.");
    }
    transaction.update(transactionRef, updates);
    return {
      response: transactionResponse(transactionId, {
        ...transactionData,
        ...updates,
      }),
    };
  });
  if (transition === null) return null;
  return transition.response;
}

async function markProviderOutcomeUnknown(
  transactionId: string,
  uid?: string,
): Promise<void> {
  try {
    const db = getFirestore();
    const transactionRef = db.collection("transactions").doc(transactionId);
    await db.runTransaction(async (transaction) => {
      const snapshot = await transaction.get(transactionRef);
      if (!snapshot.exists || snapshot.get("status") !== "processing") return;
      transaction.update(transactionRef, {
        providerOutcome: "unknown",
        providerOutcomeAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      });
    });
  } catch (error) {
    logger.error("wallet_provider_unknown_outcome_record_failed", {
      transactionId,
      ...(uid
        ? {
            uidHash: createHash("sha256").update(uid).digest("hex").slice(0, 16),
          }
        : {}),
      outcome: "unknown",
      errorName: error instanceof Error ? error.name : "unknown",
    });
  }
}

function logTransactionOutcome(
  transactionId: string,
  uid: string,
  outcome: string,
  startedAt: number,
): void {
  logger.info("wallet_transaction_outcome", {
    transactionId,
    uidHash: createHash("sha256").update(uid).digest("hex").slice(0, 16),
    outcome,
    latencyMs: Math.max(0, Date.now() - startedAt),
  });
}

function providerRequestFromTransaction(
  transactionId: string,
  data: Record<string, unknown>,
): ProviderRequest {
  const service = data.service;
  const details = data.details;
  const catalog = data.catalogItem;
  if (
    typeof service !== "string" ||
    !supportedPurchaseServices.has(service) ||
    typeof details !== "object" ||
    details === null ||
    typeof catalog !== "object" ||
    catalog === null
  ) {
    throw new HttpsError("data-loss", "Transaction provider details are invalid.");
  }
  const catalogData = catalog as Record<string, unknown>;
  const providerRequestId = data.providerRequestId;
  if (
    providerRequestId !== undefined &&
    providerRequestId !== null &&
    typeof providerRequestId !== "string"
  ) {
    throw new HttpsError("data-loss", "Transaction provider reference is invalid.");
  }
  const normalizedDetails = { ...(details as Record<string, string>) };
  if (
    !normalizedDetails.phone &&
    typeof data.providerPhone === "string" &&
    data.providerPhone.length > 0
  ) {
    normalizedDetails.phone = data.providerPhone;
  }
  return {
    transactionId,
    providerRequestId: typeof providerRequestId === "string"
      ? providerRequestId
      : null,
    service: service as ProviderRequest["service"],
    amountKobo: data.amountKobo as number,
    details: normalizedDetails,
    catalogItem: {
      id: String(catalogData.id),
      network: typeof catalogData.network === "string"
        ? catalogData.network
        : null,
      planCode: String(catalogData.planCode),
      name: String(catalogData.name),
    },
  };
}

function normalizeProviderPhone(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const phone = value.replace(/\s+/g, "");
  if (/^0\d{10}$/.test(phone)) return phone;
  if (/^\+234\d{10}$/.test(phone)) return `0${phone.slice(4)}`;
  return null;
}

async function submitToProvider(
  adapter: ReturnType<typeof getProviderAdapter>,
  request: ProviderRequest,
) {
  if (request.service === "airtime") {
    return adapter.purchaseAirtime(request);
  }
  if (request.service === "data") {
    return adapter.purchaseData(request);
  }
  return adapter.payBill(request);
}

export const createPurchase = onCall(
  {
    enforceAppCheck,
    ...hotPathOptions(),
    secrets: [...vtpassSecrets, paystackSecretKey, paystackWebhookSigningSecret],
  },
  async (request) => {
    const uid = requireUid(request);
    const startedAt = Date.now();
    await environmentConsistencyStartup;
    await requireEnvironmentConsistency();
    const providerStatus = await getProviderStatus();
    if (!providerStatus.purchasesEnabled) {
      throw new HttpsError(
        "failed-precondition",
        "Service temporarily unavailable.",
      );
    }
    const service = request.data?.service;
    if (typeof service !== "string" || !supportedPurchaseServices.has(service)) {
      throw new HttpsError("invalid-argument", "Purchase service is invalid.");
    }
    const providerName = walletProvider.value();
    const providerBaseUrl =
      providerName === "vtpass" ? vtpassBaseUrl.value() : "";
    const details = validateDetails(
      request.data?.details,
      providerName,
      providerBaseUrl,
      service,
    );
    const catalogItemId = details.catalogItemId;
    const hasCatalogItem = catalogItemId !== undefined;
    const customAirtimeAmountKobo =
      service === "airtime" && !hasCatalogItem
        ? validateCustomAirtimeAmount(request.data?.amountKobo)
        : null;
    if (!hasCatalogItem && customAirtimeAmountKobo === null) {
      throw new HttpsError(
        "invalid-argument",
        "Choose an available catalog option.",
      );
    }
    const requestHash = hashNormalizedRequest({
      service,
      ...(details.catalogItemId === undefined
        ? { amountKobo: request.data?.amountKobo }
        : { catalogItemId: details.catalogItemId }),
      details: normalizeDetailsForHash(details),
    });
    if (service === "airtime" || service === "data") {
      if (!details.phone || !details.network) {
        throw new HttpsError(
          "invalid-argument",
          "A network and valid phone number are required.",
        );
      }
    } else if (service === "electricity") {
      if (!details.provider || !details.meterNumber || !details.meterType) {
        throw new HttpsError(
          "invalid-argument",
          "Provider, meter number, and meter type are required.",
        );
      }
    } else if (!details.provider || !details.smartcardNumber) {
      throw new HttpsError(
        "invalid-argument",
        "TV provider and smartcard number are required.",
      );
    }
    const idempotencyKey = validateIdempotencyKey(
      request.data?.idempotencyKey,
    );
    const providerAdapter = getConfiguredProviderAdapter();
    if (
      providerName === "vtpass" &&
      !isFunctionsEmulatorRuntime() &&
      (!vtpassSecretsConfigured(readVtpassConfig()) ||
        !paystackSecretsConfigured() ||
        readVtpassConfig().baseUrl !== "https://vtpass.com/api")
    ) {
      throw new HttpsError(
        "failed-precondition",
        "Production transactions are not fully configured.",
      );
    }
    await verifyPinForTransaction(uid, request.data?.pin);

    const db = getFirestore();
    const transactionRef = db.collection("transactions").doc(randomUUID());
    const ledgerRef = db.collection("ledgerEntries").doc(randomUUID());
    const idempotencyRef = db
      .collection("idempotencyKeys")
      .doc(idempotencyDocumentId(uid, idempotencyKey));
    const catalogRef = catalogItemId
      ? db.collection("catalog").doc(catalogItemId)
      : null;
    const activeAirtimeNetworksRef = customAirtimeAmountKobo !== null
      ? db.collection("catalogMeta").doc("airtimeNetworks")
      : null;
    const walletRef = db.collection("wallets").doc(uid);
    const limitsRef = db.collection("walletOperationLimits").doc(uid);
    const circuitRef = db.collection("systemStatus").doc("providers");

    const created = await runWithContentionRetry(
      db,
      async (firestoreTransaction) => {
      const idempotencySnapshot = await firestoreTransaction.get(idempotencyRef);
      if (idempotencySnapshot.exists) {
        const existingRequestHash = idempotencySnapshot.get("requestHash");
        if (existingRequestHash !== undefined) {
          if (typeof existingRequestHash !== "string") {
            throw new HttpsError(
              "data-loss",
              "Transaction key request hash is invalid.",
            );
          }
          if (existingRequestHash !== requestHash) {
            throw new HttpsError(
              "already-exists",
              "This transaction key was already used for a different request.",
            );
          }
        }
        const existingId = idempotencySnapshot.get("transactionId");
        if (typeof existingId !== "string") {
          throw new HttpsError("data-loss", "Transaction key record is invalid.");
        }
        const existing = await firestoreTransaction.get(
          db.collection("transactions").doc(existingId),
        );
        if (!existing.exists) {
          throw new HttpsError("data-loss", "Original transaction is missing.");
        }
        return {
          transactionId: existingId,
          duplicate: true,
          response: transactionResponse(existingId, existing.data() ?? {}),
        };
      }

      const providerRequestId = providerName === "vtpass"
        ? createVtpassRequestId()
        : null;
      const [
        catalogSnapshot,
        activeAirtimeNetworksSnapshot,
        walletSnapshot,
        limitsSnapshot,
        circuitSnapshot,
      ] =
        await Promise.all([
          catalogRef
            ? firestoreTransaction.get(catalogRef)
            : Promise.resolve(null),
          activeAirtimeNetworksRef
            ? firestoreTransaction.get(activeAirtimeNetworksRef)
            : Promise.resolve(null),
          firestoreTransaction.get(walletRef),
          firestoreTransaction.get(limitsRef),
          firestoreTransaction.get(circuitRef),
        ]);
      if (circuitSnapshot.get("purchasesEnabled") === false) {
        throw new HttpsError(
          "failed-precondition",
          "Service temporarily unavailable.",
        );
      }
      const userSnapshot = await firestoreTransaction.get(
        db.collection("users").doc(uid),
      );
      const walletTotals = await readWalletTotals(
        db,
        firestoreTransaction,
        uid,
        walletSnapshot,
      );
      if (customAirtimeAmountKobo !== null) {
        const activeNetworks = activeAirtimeNetworksSnapshot?.get(
          "activeNetworks",
        );
        const networkIsActive =
          Array.isArray(activeNetworks) &&
          activeNetworks.some((network) =>
            typeof network === "string" &&
            network.toLowerCase() === details.network?.toLowerCase()
          );
        if (!networkIsActive) {
          throw new HttpsError(
            "failed-precondition",
            "This airtime network is not currently available.",
          );
        }
      }
      const catalogData = catalogSnapshot?.data();
      const catalogItem: CatalogItemRecord = customAirtimeAmountKobo !== null
        ? {
            network: details.network?.toLowerCase() ?? null,
            service: "airtime",
            planCode: "custom-amount",
            name: `${details.network} custom airtime`,
            validity: "Instant",
            priceKobo: customAirtimeAmountKobo,
            active: true,
          }
        : validateCatalogItem(catalogData, service, details);
      const specialPrice = customAirtimeAmountKobo !== null
        ? {
            priceKobo: customAirtimeAmountKobo,
            specialPriceApplied: false,
          }
        : service === "data"
        ? effectiveDataPrice(
            catalogData ?? {},
            readSpecialAccountStatus(userSnapshot.get("isSpecialAccount")),
          )
        : { priceKobo: catalogItem.priceKobo, specialPriceApplied: false };
      const purchasePriceKobo = specialPrice.priceKobo;
      if (
        purchasePriceKobo > purchaseMaxAmountKobo.value()
      ) {
        throw new HttpsError(
          "failed-precondition",
          "The selected option exceeds the transaction limit.",
        );
      }

      const providerPhone = details.phone ??
        normalizeProviderPhone(
          userSnapshot.get("phoneNumber") ??
            request.auth?.token.phone_number,
        );
      const providerRequest: ProviderRequest = {
        transactionId: transactionRef.id,
        providerRequestId,
        service: service as ProviderRequest["service"],
        amountKobo: purchasePriceKobo,
        details: {
          ...details,
          ...(providerPhone ? { phone: providerPhone } : {}),
        },
        catalogItem: {
          id: details.catalogItemId ?? "custom-airtime",
          network: catalogItem.network,
          planCode: catalogItem.planCode,
          name: catalogItem.name,
        },
      };
      providerAdapter.validatePurchaseRequest(providerRequest);

      const walletBalance = walletSnapshot.exists
        ? walletSnapshot.get("balanceKobo")
        : 0;
      if (
        typeof walletBalance !== "number" ||
        !Number.isSafeInteger(walletBalance) ||
        walletBalance < 0
      ) {
        throw new HttpsError("data-loss", "Wallet balance is invalid.");
      }
      if (!walletSnapshot.exists) {
        firestoreTransaction.create(walletRef, {
          balanceKobo: 0,
          ...walletTotals,
          currency: "NGN",
          updatedAt: FieldValue.serverTimestamp(),
          },
        );
      }
      if (walletBalance < purchasePriceKobo) {
        return { insufficientBalance: true as const };
      }

      const nowMs = Date.now();
      const limits = readPurchaseLimits(
        limitsSnapshot.data(),
        purchasePriceKobo,
        nowMs,
      );
      const balanceAfterKobo = walletBalance - purchasePriceKobo;
      const totalsAfterDebit = incrementWalletTotals(
        walletTotals,
        "debit",
        purchasePriceKobo,
      );
      firestoreTransaction.update(walletRef, {
        balanceKobo: balanceAfterKobo,
        ...totalsAfterDebit,
        updatedAt: FieldValue.serverTimestamp(),
      });
      firestoreTransaction.create(ledgerRef, {
        uid,
        type: "debit",
        amountKobo: purchasePriceKobo,
        balanceAfterKobo,
        transactionId: transactionRef.id,
        reason: `${service}_purchase`,
        createdAt: FieldValue.serverTimestamp(),
      });
      const createdAt = Timestamp.now();
      const transactionData = {
        uid,
        service,
        status: "processing",
        amountKobo: purchasePriceKobo,
        feeKobo: 0,
        details,
        providerRequestId,
        ...(providerName === "vtpass" &&
            !details.phone &&
            providerPhone
          ? { providerPhone }
          : {}),
        catalogItem: {
          id: details.catalogItemId ?? "custom-airtime",
          network: catalogItem.network,
          planCode: catalogItem.planCode,
          name: catalogItem.name,
          priceKobo: purchasePriceKobo,
          specialPriceApplied: specialPrice.specialPriceApplied,
        },
        idempotencyKey,
        providerReference: null,
        failureReason: null,
        createdAt,
        updatedAt: createdAt,
      };
      firestoreTransaction.create(transactionRef, transactionData);
      firestoreTransaction.create(idempotencyRef, {
        uid,
        idempotencyKey,
        requestHash,
        transactionId: transactionRef.id,
        createdAt: FieldValue.serverTimestamp(),
      });
      firestoreTransaction.set(limitsRef, {
        ...limits,
        updatedAt: FieldValue.serverTimestamp(),
      });
      return {
        transactionId: transactionRef.id,
        duplicate: false,
        providerRequest,
        response: transactionResponse(transactionRef.id, transactionData),
      };
    });

    if ("insufficientBalance" in created) {
      throw new HttpsError(
        "failed-precondition",
        "Insufficient wallet balance.",
      );
    }
    let response = created.response;
    let outcome = String(response.status ?? "processing");
    if (created.providerRequest !== undefined) {
      try {
        const result = await submitToProvider(
          providerAdapter,
          created.providerRequest,
        );
        if (result.status === "success") {
          response = await applyProviderSuccess(
            created.transactionId,
            result.reference,
            result.providerToken,
            result.providerUnits,
          ) ?? response;
          outcome = "success";
        } else if (result.status === "failed") {
          response = await applyProviderFailureRefund(
            created.transactionId,
            result.failureReason ?? "The provider declined this transaction.",
            result.reference,
            result.failureCode,
          ) ?? response;
          outcome = "failed";
        } else {
          await markProviderOutcomeUnknown(created.transactionId, uid);
          outcome = "unknown";
        }
      } catch {
        await markProviderOutcomeUnknown(created.transactionId, uid);
        outcome = "unknown";
      }
    }
    logTransactionOutcome(created.transactionId, uid, outcome, startedAt);
    return response;
  },
);

function maskAccountName(fullName: unknown): string {
  if (typeof fullName !== "string" || fullName.trim().length === 0) {
    return "HSK-DATA user";
  }
  return fullName
    .trim()
    .split(/\s+/)
    .map((part) => `${Array.from(part)[0] ?? "*"}****`)
    .join(" ");
}

async function consumeProviderVerificationLimit(uid: string): Promise<void> {
  const db = getFirestore();
  const now = Date.now();
  const windowMillis = 60 * 60 * 1000;
  const limitRef = db.collection("providerVerificationRateLimits").doc(uid);
  await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(limitRef);
    const windowStart = snapshot.get("windowStartedAt");
    const previousCount = snapshot.get("count");
    const isCurrentWindow =
      windowStart instanceof Timestamp &&
      now - windowStart.toMillis() < windowMillis;
    const count =
      isCurrentWindow &&
      typeof previousCount === "number" &&
      Number.isSafeInteger(previousCount) &&
      previousCount >= 0
        ? previousCount
        : 0;
    if (count >= providerVerificationsPerHour.value()) {
      throw new HttpsError(
        "resource-exhausted",
        "Too many biller checks. Try again later.",
      );
    }
    transaction.set(limitRef, {
      windowStartedAt: isCurrentWindow
        ? windowStart
        : Timestamp.fromMillis(now),
      count: count + 1,
      updatedAt: FieldValue.serverTimestamp(),
    });
  });
}

export const verifyMeter = onCall(
  { enforceAppCheck, secrets: vtpassSecrets },
  async (request) => {
    const uid = requireUid(request);
    const details = validateDetails({
      provider: request.data?.provider,
      meterNumber: request.data?.meterNumber,
      meterType: request.data?.meterType,
    });
    await consumeProviderVerificationLimit(uid);
    let customerName: string | null;
    try {
      customerName = await getConfiguredProviderAdapter().verifyMeter({
        network: details.provider ?? "",
        billersCode: details.meterNumber ?? "",
        meterType: details.meterType as "Prepaid" | "Postpaid",
      });
    } catch (error) {
      if (error instanceof HttpsError) throw error;
      throw new HttpsError(
        "unavailable",
        "Meter verification is temporarily unavailable.",
      );
    }
    if (!customerName) {
      throw new HttpsError(
        "failed-precondition",
        "The meter number could not be verified.",
      );
    }
    return { maskedName: maskAccountName(customerName) };
  },
);

export const verifySmartcard = onCall(
  { enforceAppCheck, secrets: vtpassSecrets },
  async (request) => {
    const uid = requireUid(request);
    const details = validateDetails({
      provider: request.data?.provider,
      smartcardNumber: request.data?.smartcardNumber,
    });
    await consumeProviderVerificationLimit(uid);
    let customerName: string | null;
    try {
      customerName = await getConfiguredProviderAdapter().verifySmartcard({
        network: details.provider ?? "",
        billersCode: details.smartcardNumber ?? "",
      });
    } catch (error) {
      if (error instanceof HttpsError) throw error;
      throw new HttpsError(
        "unavailable",
        "Smartcard verification is temporarily unavailable.",
      );
    }
    if (!customerName) {
      throw new HttpsError(
        "failed-precondition",
        "The smartcard number could not be verified.",
      );
    }
    return { maskedName: maskAccountName(customerName) };
  },
);

export const lookupRecipient = onCall({ enforceAppCheck }, async (request) => {
  const uid = requireUid(request);
  const accountNumber = request.data?.accountNumber;
  if (typeof accountNumber !== "string" || !/^\d{10}$/.test(accountNumber)) {
    throw new HttpsError("invalid-argument", "Account number is invalid.");
  }

  const db = getFirestore();
  const now = Date.now();
  const windowMillis = 60 * 60 * 1000;
  const limitRef = db.collection("recipientLookupRateLimits").doc(uid);
  await db.runTransaction(async (transaction) => {
    const limitSnapshot = await transaction.get(limitRef);
    const windowStart = limitSnapshot.get("windowStartedAt");
    const previousCount = limitSnapshot.get("count");
    const isCurrentWindow =
      windowStart instanceof Timestamp &&
      now - windowStart.toMillis() < windowMillis;
    const count =
      isCurrentWindow &&
      typeof previousCount === "number" &&
      Number.isSafeInteger(previousCount) &&
      previousCount >= 0
        ? previousCount
        : 0;
    if (count >= 20) {
      throw new HttpsError(
        "resource-exhausted",
        "Recipient lookup limit reached. Try again later.",
      );
    }

    transaction.set(limitRef, {
      windowStartedAt: isCurrentWindow
        ? windowStart
        : Timestamp.fromMillis(now),
      count: count + 1,
      updatedAt: FieldValue.serverTimestamp(),
    });
  });
  const account = await db.collection("accountNumbers").doc(accountNumber).get();
  const recipientUid = account.get("uid");
  if (!account.exists || typeof recipientUid !== "string") {
    throw new HttpsError("not-found", "HSK-DATA account was not found.");
  }
  if (recipientUid === uid) {
    throw new HttpsError("failed-precondition", "You cannot transfer to yourself.");
  }
  const profile = await db.collection("users").doc(recipientUid).get();
  if (!profile.exists) {
    throw new HttpsError("not-found", "HSK-DATA account was not found.");
  }
  return { maskedName: maskAccountName(profile.get("fullName")) };
});

export const createTransfer = onCall(
  {
    enforceAppCheck,
    ...hotPathOptions(),
    secrets: [paystackSecretKey],
  },
  async (request) => {
    const uid = requireUid(request);
    await environmentConsistencyStartup;
    await requireEnvironmentConsistency();
    const recipientAccountNumber = request.data?.recipientAccountNumber;
    const amountKobo = request.data?.amountKobo;
    if (
      typeof recipientAccountNumber !== "string" ||
      !/^\d{10}$/.test(recipientAccountNumber)
    ) {
      throw new HttpsError("invalid-argument", "Recipient account number is invalid.");
    }
    if (
      typeof amountKobo !== "number" ||
      !Number.isSafeInteger(amountKobo) ||
      amountKobo <= 0 ||
      amountKobo > purchaseMaxAmountKobo.value()
    ) {
      throw new HttpsError("invalid-argument", "Transfer amount is invalid.");
    }
    const note = request.data?.note;
    if (
      note != null &&
      (typeof note !== "string" || note.trim().length > 80)
    ) {
      throw new HttpsError("invalid-argument", "Transfer note is invalid.");
    }
    const requestHash = hashNormalizedRequest({
      recipientAccountNumber,
      amountKobo,
      note: typeof note === "string" ? note.trim() : "",
    });
    const idempotencyKey = validateIdempotencyKey(
      request.data?.idempotencyKey,
    );
    await verifyPinForTransaction(uid, request.data?.pin);

    const db = getFirestore();
    const recipientAccountRef = db
      .collection("accountNumbers")
      .doc(recipientAccountNumber);
    const initialRecipientAccount = await recipientAccountRef.get();
    const recipientUid = initialRecipientAccount.get("uid");
    if (!initialRecipientAccount.exists || typeof recipientUid !== "string") {
      throw new HttpsError("not-found", "HSK-DATA account was not found.");
    }
    if (recipientUid === uid) {
      throw new HttpsError("failed-precondition", "You cannot transfer to yourself.");
    }

    const transferRef = db.collection("transactions").doc(randomUUID());
    const senderLedgerRef = db.collection("ledgerEntries").doc(randomUUID());
    const recipientLedgerRef = db.collection("ledgerEntries").doc(randomUUID());
    const idempotencyRef = db
      .collection("idempotencyKeys")
      .doc(idempotencyDocumentId(uid, idempotencyKey));
    const senderWalletRef = db.collection("wallets").doc(uid);
    const recipientWalletRef = db.collection("wallets").doc(recipientUid);
    const limitsRef = db.collection("walletOperationLimits").doc(uid);

    const transfer = await runWithContentionRetry(db, async (transaction) => {
      const idempotencySnapshot = await transaction.get(idempotencyRef);
      if (idempotencySnapshot.exists) {
        const existingRequestHash = idempotencySnapshot.get("requestHash");
        if (existingRequestHash !== undefined) {
          if (typeof existingRequestHash !== "string") {
            throw new HttpsError(
              "data-loss",
              "Transaction key request hash is invalid.",
            );
          }
          if (existingRequestHash !== requestHash) {
            throw new HttpsError(
              "already-exists",
              "This transaction key was already used for a different request.",
            );
          }
        }
        const existingId = idempotencySnapshot.get("transactionId");
        if (typeof existingId !== "string") {
          throw new HttpsError("data-loss", "Transaction key record is invalid.");
        }
        const existing = await transaction.get(
          db.collection("transactions").doc(existingId),
        );
        if (!existing.exists) {
          throw new HttpsError("data-loss", "Original transaction is missing.");
        }
        return {
          transactionId: existingId,
          duplicate: true,
          response: transactionResponse(existingId, existing.data() ?? {}),
        };
      }

      const accountSnapshot = await transaction.get(recipientAccountRef);
      if (!accountSnapshot.exists || accountSnapshot.get("uid") !== recipientUid) {
        throw new HttpsError("not-found", "HSK-DATA account was not found.");
      }
      const [senderWallet, recipientWallet, limitsSnapshot] = await Promise.all([
        transaction.get(senderWalletRef),
        transaction.get(recipientWalletRef),
        transaction.get(limitsRef),
      ]);
      const [senderTotals, recipientTotals] = await Promise.all([
        readWalletTotals(db, transaction, uid, senderWallet),
        readWalletTotals(db, transaction, recipientUid, recipientWallet),
      ]);
      const senderBalance = senderWallet.exists
        ? senderWallet.get("balanceKobo")
        : 0;
      const recipientBalance = recipientWallet.exists
        ? recipientWallet.get("balanceKobo")
        : 0;
      if (
        typeof senderBalance !== "number" ||
        !Number.isSafeInteger(senderBalance) ||
        senderBalance < 0 ||
        typeof recipientBalance !== "number" ||
        !Number.isSafeInteger(recipientBalance) ||
        recipientBalance < 0 ||
        !Number.isSafeInteger(recipientBalance + amountKobo)
      ) {
        throw new HttpsError("data-loss", "Wallet balance is invalid.");
      }
      if (!senderWallet.exists) {
        transaction.create(senderWalletRef, {
          balanceKobo: 0,
          ...senderTotals,
          currency: "NGN",
          updatedAt: FieldValue.serverTimestamp(),
        });
      }
      if (senderBalance < amountKobo) {
        return { insufficientBalance: true as const };
      }
      const limits = readPurchaseLimits(
        limitsSnapshot.data(),
        amountKobo,
        Date.now(),
      );
      const senderTotalsAfterDebit = incrementWalletTotals(
        senderTotals,
        "debit",
        amountKobo,
      );
      const recipientTotalsAfterCredit = incrementWalletTotals(
        recipientTotals,
        "credit",
        amountKobo,
      );

      transaction.update(senderWalletRef, {
        balanceKobo: senderBalance - amountKobo,
        ...senderTotalsAfterDebit,
        updatedAt: FieldValue.serverTimestamp(),
      });
      if (recipientWallet.exists) {
        transaction.update(recipientWalletRef, {
          balanceKobo: recipientBalance + amountKobo,
          ...recipientTotalsAfterCredit,
          updatedAt: FieldValue.serverTimestamp(),
        });
      } else {
        transaction.create(recipientWalletRef, {
          balanceKobo: amountKobo,
          ...recipientTotalsAfterCredit,
          currency: "NGN",
          updatedAt: FieldValue.serverTimestamp(),
        });
      }
      transaction.create(senderLedgerRef, {
        uid,
        type: "debit",
        amountKobo,
        balanceAfterKobo: senderBalance - amountKobo,
        transactionId: transferRef.id,
        reason: "internal_transfer_sent",
        createdAt: FieldValue.serverTimestamp(),
      });
      transaction.create(recipientLedgerRef, {
        uid: recipientUid,
        type: "credit",
        amountKobo,
        balanceAfterKobo: recipientBalance + amountKobo,
        transactionId: transferRef.id,
        reason: "internal_transfer_received",
        createdAt: FieldValue.serverTimestamp(),
      });
      const createdAt = Timestamp.now();
      const transferData = {
        uid,
        service: "transfer",
        status: "success",
        amountKobo,
        feeKobo: 0,
        details: {
          recipientAccountNumber,
          ...(typeof note === "string" && note.trim()
            ? { note: note.trim() }
            : {}),
        },
        idempotencyKey,
        providerReference: `transfer-${transferRef.id}`,
        failureReason: null,
        createdAt,
        updatedAt: createdAt,
      };
      transaction.create(transferRef, transferData);
      transaction.create(idempotencyRef, {
        uid,
        idempotencyKey,
        requestHash,
        transactionId: transferRef.id,
        createdAt: FieldValue.serverTimestamp(),
      });
      transaction.set(limitsRef, {
        ...limits,
        updatedAt: FieldValue.serverTimestamp(),
      });
      return {
        transactionId: transferRef.id,
        duplicate: false,
        response: transactionResponse(transferRef.id, transferData),
      };
    });

    if ("insufficientBalance" in transfer) {
      throw new HttpsError(
        "failed-precondition",
        "Insufficient wallet balance.",
      );
    }
    return transfer.response;
  },
);

export const devCreditWallet = onCall(
  { enforceAppCheck },
  async (request) => {
    // DEV ONLY: this callable is unavailable outside the Functions emulator.
    requireFunctionsEmulator(
      isFunctionsEmulatorRuntime(),
      "Test wallet funding is available only in the emulator.",
    );
    const uid = requireUid(request);
    if (request.data?.amountKobo !== devCreditAmountKobo) {
      throw new HttpsError(
        "invalid-argument",
        "Emulator test funding is fixed at ₦1,000.",
      );
    }

    const db = getFirestore();
    const walletRef = db.collection("wallets").doc(uid);
    const transactionRef = db.collection("transactions").doc(randomUUID());
    const ledgerRef = db.collection("ledgerEntries").doc(randomUUID());
    const balanceKobo = await runWithContentionRetry(db, async (transaction) => {
      const wallet = await transaction.get(walletRef);
      const walletTotals = await readWalletTotals(db, transaction, uid, wallet);
      const currentBalance = wallet.exists ? wallet.get("balanceKobo") : 0;
      if (
        typeof currentBalance !== "number" ||
        !Number.isSafeInteger(currentBalance) ||
        currentBalance < 0 ||
        !Number.isSafeInteger(currentBalance + devCreditAmountKobo)
      ) {
        throw new HttpsError("data-loss", "Wallet balance is invalid.");
      }
      const newBalance = currentBalance + devCreditAmountKobo;
      const totalsAfterCredit = incrementWalletTotals(
        walletTotals,
        "credit",
        devCreditAmountKobo,
      );
      if (wallet.exists) {
        transaction.update(walletRef, {
          balanceKobo: newBalance,
          ...totalsAfterCredit,
          currency: "NGN",
          updatedAt: FieldValue.serverTimestamp(),
        });
      } else {
        transaction.create(walletRef, {
          balanceKobo: newBalance,
          ...totalsAfterCredit,
          currency: "NGN",
          updatedAt: FieldValue.serverTimestamp(),
        });
      }
      transaction.create(ledgerRef, {
        uid,
        type: "credit",
        amountKobo: devCreditAmountKobo,
        balanceAfterKobo: newBalance,
        transactionId: transactionRef.id,
        reason: "emulator_test_funding",
        createdAt: FieldValue.serverTimestamp(),
      });
      transaction.create(transactionRef, {
        uid,
        service: "wallet_funding",
        status: "success",
        amountKobo: devCreditAmountKobo,
        feeKobo: 0,
        details: { source: "emulator_test_funding" },
        idempotencyKey: `dev-credit-${transactionRef.id}`,
        providerReference: `dev-credit-${transactionRef.id}`,
        failureReason: null,
        createdAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      });
      return newBalance;
    });
    return { balanceKobo };
  },
);

async function markTransactionNeedsReview(transactionId: string): Promise<void> {
  const db = getFirestore();
  const transactionRef = db.collection("transactions").doc(transactionId);
  const alertRef = db.collection("adminAlerts").doc(`transaction-${transactionId}`);
  await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(transactionRef);
    if (!snapshot.exists || snapshot.get("status") !== "processing") return;
    const createdAt = snapshot.get("createdAt");
    if (!(createdAt instanceof Timestamp) ||
        Date.now() - createdAt.toMillis() < 24 * 60 * 60 * 1000) {
      return;
    }
    const alert = await transaction.get(alertRef);
    transaction.update(transactionRef, {
      status: "needs_review",
      failureReason: "Provider status remained unknown for more than 24 hours.",
      providerOutcome: "unknown",
      providerOutcomeAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
    if (!alert.exists) {
      transaction.create(alertRef, {
        type: "wallet_transaction_needs_review",
        transactionId,
        uid: snapshot.get("uid"),
        amountKobo: snapshot.get("amountKobo"),
        createdAt: FieldValue.serverTimestamp(),
        status: "open",
      });
    }
  });
}

export const reconcileProcessingTransactions = onSchedule(
  {
    schedule: "every 5 minutes",
    ...runtimeOptions({
      maxInstances: functionScheduledMaxInstances.value(),
      timeoutSeconds: reconciliationTimeoutSeconds.value(),
    }),
    secrets: vtpassSecrets,
  },
  async () => {
    const startedAt = Date.now();
    const db = getFirestore();
    const cutoff = Timestamp.fromMillis(Date.now() - 2 * 60 * 1000);
    const pending = await db
      .collection("transactions")
      .where("status", "==", "processing")
      .where("updatedAt", "<=", cutoff)
      .orderBy("updatedAt", "asc")
      .limit(500)
      .get();

    const counts = await processBounded(
      pending.docs,
      {
        concurrency: 10,
        timeBudgetMs: Math.max(0, 240_000 - (Date.now() - startedAt)),
      },
      async (snapshot) => {
      try {
        const providerRequest = providerRequestFromTransaction(
          snapshot.id,
          snapshot.data(),
        );
        const result = await getConfiguredProviderAdapter().checkStatus(
          providerRequest,
        );
        if (result.status === "success") {
          await applyProviderSuccess(
            snapshot.id,
            result.reference,
            result.providerToken,
            result.providerUnits,
          );
        } else if (result.status === "failed") {
          await applyProviderFailureRefund(
            snapshot.id,
            result.failureReason ?? "The provider confirmed a failed transaction.",
            result.reference,
            result.failureCode,
          );
        } else {
          const transactionUid = snapshot.get("uid");
          await markProviderOutcomeUnknown(
            snapshot.id,
            typeof transactionUid === "string" ? transactionUid : undefined,
          );
          await markTransactionNeedsReview(snapshot.id);
        }
        return true;
      } catch (error) {
        try {
          await markTransactionNeedsReview(snapshot.id);
        } catch (reviewError) {
          console.error("Could not mark wallet transaction for review.", {
            transactionId: snapshot.id,
            errorName: reviewError instanceof Error
              ? reviewError.name
              : "unknown",
          });
        }
        throw error;
      }
      },
      (snapshot, error) => {
        console.error("Could not reconcile wallet transaction.", {
          transactionId: snapshot.id,
          errorName: error instanceof Error ? error.name : "unknown",
        });
      },
    );
    console.info("Wallet transaction reconciliation completed.", counts);
  },
);

export const reconcileFundingIntents = onSchedule(
  {
    schedule: "every 10 minutes",
    ...runtimeOptions({
      maxInstances: functionScheduledMaxInstances.value(),
      timeoutSeconds: reconciliationTimeoutSeconds.value(),
    }),
    secrets: [paystackSecretKey],
  },
  async () => paystackFunding.reconcile(),
);

export const reconcileProviderCircuitBreaker = onSchedule(
  {
    schedule: "every 5 minutes",
    ...runtimeOptions({
      maxInstances: functionScheduledMaxInstances.value(),
      timeoutSeconds: monitorTimeoutSeconds.value(),
    }),
  },
  async () => {
    const db = getFirestore();
    const cutoff = Timestamp.fromMillis(Date.now() - providerCircuitWindowMs);
    const limit = providerOutcomeThreshold.value() + 1;
    const [unknown, insufficientBalance] = await Promise.all([
      db.collection("transactions")
        .where("providerOutcome", "==", "unknown")
        .where("providerOutcomeAt", ">=", cutoff)
        .limit(limit)
        .get(),
      db.collection("transactions")
        .where("providerOutcome", "==", "insufficient_balance")
        .where("providerOutcomeAt", ">=", cutoff)
        .limit(limit)
        .get(),
    ]);
    const outcomes = unknown.size + insufficientBalance.size;
    logger.info("provider_circuit_window_checked", {
      unknownOutcomes: unknown.size,
      insufficientBalanceOutcomes: insufficientBalance.size,
      threshold: providerOutcomeThreshold.value(),
    });
    if (
      walletProvider.value() === "vtpass" &&
      shouldOpenPurchasesCircuit(outcomes, providerOutcomeThreshold.value())
    ) {
      await openPurchasesCircuit("provider_outcomes", {
        outcomeCount: outcomes,
        threshold: providerOutcomeThreshold.value(),
      });
    }
  },
);

export const monitorVtpassWalletBalance = onSchedule(
  {
    schedule: "every 15 minutes",
    ...runtimeOptions({
      maxInstances: functionScheduledMaxInstances.value(),
      timeoutSeconds: monitorTimeoutSeconds.value(),
    }),
    secrets: vtpassSecrets,
  },
  async () => {
    if (walletProvider.value() !== "vtpass") return;
    if (!validVtpassBalanceThresholds(
      vtpassMinBalanceKobo.value(),
      vtpassHardFloorKobo.value(),
    )) {
      throw new Error("VTpass balance thresholds are invalid.");
    }
    try {
      const balanceKobo = await new VtpassProvider(
        readVtpassConfig(),
      ).getBalanceKobo();
      logger.info("vtpass_wallet_balance_checked", {
        balanceKobo,
        alertThresholdKobo: vtpassMinBalanceKobo.value(),
        hardFloorKobo: vtpassHardFloorKobo.value(),
      });
      const state = vtpassBalanceState(
        balanceKobo,
        vtpassMinBalanceKobo.value(),
        vtpassHardFloorKobo.value(),
      );
      if (state.alert) {
        await writeHourlyProviderAlert("vtpass_wallet_low_balance", {
          balanceKobo,
          alertThresholdKobo: vtpassMinBalanceKobo.value(),
        });
      }
      if (state.openCircuit) {
        await openPurchasesCircuit("vtpass_balance_hard_floor", {
          balanceKobo,
          hardFloorKobo: vtpassHardFloorKobo.value(),
        });
      }
    } catch (error) {
      logger.error("vtpass_wallet_balance_check_failed", {
        errorName: error instanceof Error ? error.name : "unknown",
      });
    }
  },
);

export const hasTransactionPinStored = onCall(
  { enforceAppCheck },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError(
        "unauthenticated",
        "Sign in before checking your transaction PIN.",
      );
    }
    return { hasPin: await hasTransactionPin(transactionPinStore, uid) };
  },
);

export const verifyTransactionPin = onCall(
  { enforceAppCheck, ...hotPathOptions() },
  async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Sign in before verifying your PIN.");
  }

  const pin = validateTransactionPin(request.data?.pin);
  return verifyTransactionPinData(transactionPinStore, uid, pin);
  },
);

export const changeTransactionPin = onCall(
  { enforceAppCheck },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError(
        "unauthenticated",
        "Sign in before changing your PIN.",
      );
    }

    const currentPin = validateTransactionPin(request.data?.currentPin);
    const newPin = validateTransactionPin(request.data?.newPin);
    const result = await changeTransactionPinData(
      transactionPinStore,
      uid,
      currentPin,
      newPin,
    );
    if (!result.valid) {
      throw new HttpsError("permission-denied", "Current PIN is incorrect.");
    }
    return { changed: true };
  },
);

export const deleteAccount = onCall({ enforceAppCheck }, async (request) => {
  // When transactions or ledger records are added, revisit retention.
  // Financial records may need to be kept for a legally required period.
  // Do not delete them in this function without a reviewed policy.
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Sign in before deleting your account.");
  }

  const db = getFirestore();
  const profileRef = db.collection("users").doc(uid);
  const deletionRef = db.collection("pendingAccountDeletions").doc(uid);
  const walletRef = db.collection("wallets").doc(uid);
  const credentialsRef = db.collection("customerCredentials").doc(uid);

  try {
    await db.runTransaction(async (transaction) => {
      const deletion = await transaction.get(deletionRef);
      const profile = await transaction.get(profileRef);
      const wallet = await transaction.get(walletRef);
      const processingTransactions = await transaction.get(
        db
          .collection("transactions")
          .where("uid", "==", uid)
          .where("status", "==", "processing")
          .limit(1),
      );
      const walletBalance = wallet.exists ? wallet.get("balanceKobo") : 0;
      if (
        typeof walletBalance !== "number" ||
        !Number.isSafeInteger(walletBalance) ||
        walletBalance < 0
      ) {
        throw new HttpsError("data-loss", "Wallet balance is invalid.");
      }
      if (walletBalance > 0) {
        throw new HttpsError(
          "failed-precondition",
          "Spend or transfer your remaining wallet balance before deleting your account.",
        );
      }
      if (!processingTransactions.empty) {
        throw new HttpsError(
          "failed-precondition",
          "Wait for your pending transaction to finish before deleting your account.",
        );
      }
      if (!deletion.exists) {
        const authTime = request.auth?.token?.auth_time;
        if (
          typeof authTime !== "number" ||
          Date.now() / 1000 - authTime > 5 * 60
        ) {
          throw new HttpsError(
            "failed-precondition",
            "Please re-verify your sign-in before deleting your account.",
          );
        }
      }

      const accountNumber =
        typeof profile.get("accountNumber") === "string"
          ? profile.get("accountNumber")
          : null;
      const accountNumberRef = accountNumber
        ? db.collection("accountNumbers").doc(accountNumber)
        : null;
      const reservedNumber = accountNumberRef
        ? await transaction.get(accountNumberRef)
        : null;

      if (profile.exists) {
        transaction.delete(profileRef);
      }
      transaction.delete(credentialsRef);

      if (accountNumberRef && reservedNumber?.exists) {
        transaction.update(accountNumberRef, {
          status: "retired",
          retiredAt: FieldValue.serverTimestamp(),
          uid: FieldValue.delete(),
        });
      }

      if (!deletion.exists) {
        transaction.create(deletionRef, {
          status: "auth_deletion_pending",
          requestedAt: FieldValue.serverTimestamp(),
        });
      }
    });
  } catch (error) {
    if (error instanceof HttpsError) throw error;
    throw new HttpsError(
      "internal",
      "Account deletion could not be completed. Please try again.",
    );
  }

  const userTokens = await db.collection("fcmTokens").where("uid", "==", uid).get();
  if (!userTokens.empty) {
    const batch = db.batch();
    for (const token of userTokens.docs) batch.delete(token.ref);
    await batch.commit();
  }

  let alreadyDeleted = false;
  try {
    await getAuth().deleteUser(uid);
  } catch (error) {
    const code = (error as { code?: string })?.code;
    if (code === "auth/user-not-found") {
      alreadyDeleted = true;
    } else {
      throw new HttpsError(
        "internal",
        "Could not delete the authenticated user account. Retry account deletion to finish.",
      );
    }
  }

  try {
    await db.collection("auditEvents").add({
      event: "account_deleted",
      result: alreadyDeleted ? "already_deleted" : "success",
      timestamp: FieldValue.serverTimestamp(),
    });
  } catch (error) {
    console.error("Could not write account-deletion audit event.", error);
  }
  try {
    await deletionRef.delete();
  } catch (error) {
    console.error("Could not clear completed account-deletion marker.", error);
  }

  return { deleted: true, alreadyDeleted };
});

const profileDataStore: ProfileDataStore = {
  async get(uid) {
    const snapshot = await getFirestore().collection("users").doc(uid).get();
    return snapshot.data();
  },
  async merge(uid, profile, audit) {
    const db = getFirestore();
    const profileRef = db.collection("users").doc(uid);
    const auditRef = db.collection("auditEvents").doc();
    await db.runTransaction(async (transaction) => {
      transaction.set(
        profileRef,
        { ...profile, updatedAt: FieldValue.serverTimestamp() },
        { merge: true },
      );
      transaction.create(auditRef, {
        ...audit,
        timestamp: FieldValue.serverTimestamp(),
      });
    });
  },
};

export const getProfile = onCall({ enforceAppCheck }, async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Sign in before viewing your profile.");
  }

  return getProfileData(
    profileDataStore,
    uid,
    request.auth?.token.phone_number,
  );
});

export const updateProfile = onCall({ enforceAppCheck }, async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Sign in before updating your profile.");
  }

  return updateProfileData(
    profileDataStore,
    uid,
    request.auth?.token.phone_number,
    request.data,
  );
});
