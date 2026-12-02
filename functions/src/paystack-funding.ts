import {
  createHash,
  createHmac,
  randomUUID,
  timingSafeEqual,
} from "node:crypto";
import {
  FieldValue,
  Timestamp,
  type Firestore,
} from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";
import { idempotencyDocumentId } from "./transaction-idempotency.js";
import { isNonNegativeKobo } from "./wallet-model.js";
import { processBounded } from "./bounded-reconciliation.js";
import {
  incrementWalletTotals,
  readWalletTotals,
} from "./wallet-totals.js";
import { runWithContentionRetry } from "./firestore-contention-retry.js";
import { retryWithBackoff } from "./provider-retry.js";

const PAYSTACK_API_URL = "https://api.paystack.co";
export const PAYSTACK_CUSTOMER_EMAIL_DOMAIN = "example.com";
const WEBHOOK_TIMESTAMP_TOLERANCE_SECONDS = 5 * 60;

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null;
}

export interface PaystackInitializeRequest {
  amount: number;
  currency: "NGN";
  reference: string;
  email: string;
}

export interface PaystackInitialization {
  authorizationUrl: string;
  accessCode: string;
}

export interface PaystackVerification {
  status: string;
  amount: number;
  currency: string;
}

export interface PaystackClient {
  initializeTransaction(
    secretKey: string,
    request: PaystackInitializeRequest,
  ): Promise<PaystackInitialization>;
  verifyTransaction(
    secretKey: string,
    reference: string,
  ): Promise<PaystackVerification>;
}

export class HttpPaystackClient implements PaystackClient {
  async initializeTransaction(
    secretKey: string,
    request: PaystackInitializeRequest,
  ): Promise<PaystackInitialization> {
    const response = await fetch(`${PAYSTACK_API_URL}/transaction/initialize`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${secretKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(request),
      signal: AbortSignal.timeout(20_000),
    });
    const payload = await readPaystackResponse(response);
    const data = payload.data;
    if (
      !isRecord(data) ||
      typeof data.authorization_url !== "string" ||
      typeof data.access_code !== "string"
    ) {
      throw new Error("Paystack returned an invalid initialization response.");
    }
    return {
      authorizationUrl: data.authorization_url,
      accessCode: data.access_code,
    };
  }

  async verifyTransaction(
    secretKey: string,
    reference: string,
  ): Promise<PaystackVerification> {
    return retryWithBackoff(
      async () => {
        const response = await fetch(
          `${PAYSTACK_API_URL}/transaction/verify/${encodeURIComponent(reference)}`,
          {
            headers: { Authorization: `Bearer ${secretKey}` },
            signal: AbortSignal.timeout(20_000),
          },
        );
        const payload = await readPaystackResponse(response);
        const data = payload.data;
        if (
          !isRecord(data) ||
          typeof data.status !== "string" ||
          typeof data.amount !== "number" ||
          typeof data.currency !== "string"
        ) {
          throw new Error("Paystack returned an invalid verification response.");
        }
        return {
          status: data.status,
          amount: data.amount,
          currency: data.currency,
        };
      },
      () => true,
      2,
    );
  }
}

async function readPaystackResponse(
  response: Response,
): Promise<{ data?: unknown; status?: unknown }> {
  if (!response.ok) {
    throw new Error("Paystack request failed.");
  }
  const payload: unknown = await response.json();
  if (
    !isRecord(payload) ||
    !("status" in payload) ||
    payload.status !== true
  ) {
    throw new Error("Paystack request was not successful.");
  }
  return payload;
}

export function verifyPaystackWebhookSignature(
  rawBody: Buffer,
  paystackSignature: string | undefined,
  legacySignature: string | undefined,
  signingSecret: string,
  secretKey: string,
  nowMs = Date.now(),
): boolean {
  if (paystackSignature !== undefined) {
    let timestamp: string | undefined;
    const signatures: string[] = [];
    for (const part of paystackSignature.split(/[;,]/)) {
      const separator = part.indexOf("=");
      if (separator <= 0) continue;
      const name = part.slice(0, separator).trim();
      const value = part.slice(separator + 1).trim();
      if (name === "t") {
        if (timestamp !== undefined) return false;
        timestamp = value;
      } else if (name === "v1") {
        signatures.push(value);
      }
    }
    if (
      timestamp === undefined ||
      !/^\d+$/.test(timestamp) ||
      signatures.length === 0
    ) {
      return false;
    }
    const timestampSeconds = Number(timestamp);
    if (
      !Number.isSafeInteger(timestampSeconds) ||
      Math.abs(Math.floor(nowMs / 1000) - timestampSeconds) >
        WEBHOOK_TIMESTAMP_TOLERANCE_SECONDS
    ) {
      return false;
    }
    const expected = createHmac("sha512", signingSecret)
      .update(`${timestamp}.`)
      .update(rawBody)
      .digest();
    return signatures.some((signature) => {
      const signatureSeparator = signature.indexOf(":");
      if (signatureSeparator <= 0) return false;
      const keyId = signature.slice(0, signatureSeparator);
      const digest = signature.slice(signatureSeparator + 1);
      if (!/^whk_[A-Za-z0-9_-]+$/.test(keyId)) return false;
      return timingSafeHexEqual(digest, expected);
    });
  }

  if (legacySignature === undefined) return false;
  const expected = createHmac("sha512", secretKey).update(rawBody).digest();
  return timingSafeHexEqual(legacySignature, expected);
}

function timingSafeHexEqual(candidate: string, expected: Buffer): boolean {
  if (!/^[a-f0-9]+$/i.test(candidate) || candidate.length !== expected.length * 2) {
    return false;
  }
  return timingSafeEqual(Buffer.from(candidate, "hex"), expected);
}

interface FundingIntent {
  uid: string;
  amountKobo: number;
  status: "pending" | "credited" | "needs_review" | "expired";
  createdAt: unknown;
  idempotencyKey: string;
  authorizationUrl?: string;
  accessCode?: string;
}

export interface PaystackFundingServiceOptions {
  db: Firestore;
  client: PaystackClient;
  getSecretKey: () => string;
  getSigningSecret: () => string;
  minAmountKobo: number;
  maxAmountKobo: number;
  customerEmailDomain?: string;
  now?: () => number;
  newReference?: () => string;
}

export interface FundingInitializationInput {
  amountKobo: number;
  idempotencyKey: string;
}

export interface FundingInitializationResult extends PaystackInitialization {
  reference: string;
}

export function createPaystackFundingService(
  options: PaystackFundingServiceOptions,
) {
  const now = options.now ?? Date.now;
  const newReference = options.newReference ?? randomUUID;

  async function initialize(
    uid: string,
    input: FundingInitializationInput,
  ): Promise<FundingInitializationResult> {
    if (
      !Number.isSafeInteger(input.amountKobo) ||
      input.amountKobo < options.minAmountKobo ||
      input.amountKobo > options.maxAmountKobo
    ) {
      throw new HttpsError(
        "invalid-argument",
        "Funding amount must be between ₦100 and the allowed maximum.",
      );
    }
    const requestHash = createHash("sha256")
      .update(JSON.stringify({ amountKobo: input.amountKobo }))
      .digest("hex");
    const idempotencyRef = options.db
      .collection("fundingIdempotencyKeys")
      .doc(idempotencyDocumentId(uid, input.idempotencyKey));
    const reference = newReference();
    const intentRef = options.db.collection("fundingIntents").doc(reference);

    const intent = await options.db.runTransaction(async (transaction) => {
      const idempotencySnapshot = await transaction.get(idempotencyRef);
      if (idempotencySnapshot.exists) {
        const existingHash = idempotencySnapshot.get("requestHash");
        if (existingHash !== undefined && existingHash !== requestHash) {
          throw new HttpsError(
            "already-exists",
            "This transaction key was already used for a different request.",
          );
        }
        const existingReference = idempotencySnapshot.get("reference");
        if (typeof existingReference !== "string") {
          throw new HttpsError("internal", "Funding request could not be loaded.");
        }
        const existingIntentRef = options.db
          .collection("fundingIntents")
          .doc(existingReference);
        const existingIntent = await transaction.get(existingIntentRef);
        if (!existingIntent.exists) {
          throw new HttpsError("internal", "Funding request could not be loaded.");
        }
        return {
          reference: existingReference,
          data: existingIntent.data() as FundingIntent,
        };
      }

      transaction.create(intentRef, {
        uid,
        amountKobo: input.amountKobo,
        status: "pending",
        createdAt: FieldValue.serverTimestamp(),
        idempotencyKey: input.idempotencyKey,
      });
      transaction.create(idempotencyRef, {
        uid,
        idempotencyKey: input.idempotencyKey,
        requestHash,
        reference,
        createdAt: FieldValue.serverTimestamp(),
      });
      return {
        reference,
        data: {
          uid,
          amountKobo: input.amountKobo,
          status: "pending",
          idempotencyKey: input.idempotencyKey,
        } as FundingIntent,
      };
    });

    if (intent.data.authorizationUrl && intent.data.accessCode) {
      return {
        reference: intent.reference,
        authorizationUrl: intent.data.authorizationUrl,
        accessCode: intent.data.accessCode,
      };
    }

    const emailLocalPart = createHash("sha256").update(uid).digest("hex");
    let initialization: PaystackInitialization;
    try {
      initialization = await options.client.initializeTransaction(
        options.getSecretKey(),
        {
          amount: intent.data.amountKobo,
          currency: "NGN",
          reference: intent.reference,
          email: `${emailLocalPart}@${
            options.customerEmailDomain ?? PAYSTACK_CUSTOMER_EMAIL_DOMAIN
          }`,
        },
      );
    } catch {
      throw new HttpsError(
        "unavailable",
        "Could not initialize wallet funding. Please try again.",
      );
    }

    const persisted = await options.db.runTransaction(async (transaction) => {
      const snapshot = await transaction.get(
        options.db.collection("fundingIntents").doc(intent.reference),
      );
      if (!snapshot.exists) {
        throw new HttpsError("internal", "Funding request could not be loaded.");
      }
      const existingUrl = snapshot.get("authorizationUrl");
      const existingAccessCode = snapshot.get("accessCode");
      if (
        typeof existingUrl === "string" &&
        typeof existingAccessCode === "string"
      ) {
        return { authorizationUrl: existingUrl, accessCode: existingAccessCode };
      }
      transaction.update(snapshot.ref, {
        authorizationUrl: initialization.authorizationUrl,
        accessCode: initialization.accessCode,
      });
      return initialization;
    });
    return { reference: intent.reference, ...persisted };
  }

  async function creditFundingIntent(reference: string): Promise<boolean> {
    const intentRef = options.db.collection("fundingIntents").doc(reference);
    const initialIntent = await intentRef.get();
    if (!initialIntent.exists || initialIntent.get("status") !== "pending") {
      return false;
    }

    const verification = await options.client.verifyTransaction(
      options.getSecretKey(),
      reference,
    );
    if (verification.status !== "success") return false;

    const alertRef = options.db
      .collection("adminAlerts")
      .doc(`funding-${reference}`);
    const transactionRef = options.db.collection("transactions").doc();
    const ledgerRef = options.db.collection("ledgerEntries").doc();
    const auditRef = options.db.collection("auditEvents").doc();

    return runWithContentionRetry(options.db, async (transaction) => {
      const currentIntent = await transaction.get(intentRef);
      if (
        !currentIntent.exists ||
        currentIntent.get("status") !== "pending"
      ) {
        return false;
      }
      const expectedAmount = currentIntent.get("amountKobo");
      const amountMismatch =
        typeof expectedAmount !== "number" ||
        verification.amount !== expectedAmount;
      const currencyMismatch = verification.currency !== "NGN";
      if (amountMismatch || currencyMismatch) {
        const alert = await transaction.get(alertRef);
        const uid = currentIntent.get("uid");
        transaction.update(intentRef, {
          status: "needs_review",
          reviewReason: amountMismatch ? "amount_mismatch" : "currency_mismatch",
          updatedAt: FieldValue.serverTimestamp(),
        });
        if (!alert.exists) {
          transaction.create(alertRef, {
            type: "wallet_funding_needs_review",
            fundingReference: reference,
            uid: currentIntent.get("uid"),
            expectedAmountKobo: expectedAmount,
            actualAmountKobo: verification.amount,
            actualCurrency: verification.currency,
            createdAt: FieldValue.serverTimestamp(),
            status: "open",
          });
        }
        transaction.create(auditRef, {
          event: "wallet_funding_needs_review",
          actorUid: typeof uid === "string" ? uid : null,
          uid: typeof uid === "string" ? uid : null,
          fundingReference: reference,
          expectedAmountKobo: expectedAmount,
          actualAmountKobo: verification.amount,
          actualCurrency: verification.currency,
          timestamp: FieldValue.serverTimestamp(),
        });
        return false;
      }
      const uid = currentIntent.get("uid");
      if (typeof uid !== "string" || uid.length === 0) {
        throw new HttpsError("failed-precondition", "Funding owner is invalid.");
      }
      const walletRef = options.db.collection("wallets").doc(uid);
      const walletSnapshot = await transaction.get(walletRef);
      const walletTotals = await readWalletTotals(
        options.db,
        transaction,
        uid,
        walletSnapshot,
      );
      const currentBalance = walletSnapshot.exists
        ? walletSnapshot.get("balanceKobo")
        : 0;
      if (!isNonNegativeKobo(currentBalance)) {
        throw new HttpsError("failed-precondition", "Wallet balance is invalid.");
      }
      const amountKobo = currentIntent.get("amountKobo");
      if (
        !Number.isSafeInteger(amountKobo) ||
        typeof amountKobo !== "number" ||
        amountKobo <= 0
      ) {
        throw new HttpsError("failed-precondition", "Funding amount is invalid.");
      }
      const balanceAfterKobo = currentBalance + amountKobo;
      if (!Number.isSafeInteger(balanceAfterKobo)) {
        throw new HttpsError("failed-precondition", "Wallet balance is invalid.");
      }
      const totalsAfterCredit = incrementWalletTotals(
        walletTotals,
        "credit",
        amountKobo,
      );
      transaction.set(
        walletRef,
        {
          balanceKobo: balanceAfterKobo,
          ...totalsAfterCredit,
          currency: "NGN",
          updatedAt: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
      transaction.create(ledgerRef, {
        uid,
        type: "credit",
        amountKobo,
        balanceAfterKobo,
        transactionId: transactionRef.id,
        reason: "paystack_funding",
        createdAt: FieldValue.serverTimestamp(),
      });
      transaction.create(transactionRef, {
        uid,
        service: "wallet_funding",
        status: "success",
        amountKobo,
        feeKobo: 0,
        details: { source: "paystack" },
        idempotencyKey: `paystack-${reference}`,
        providerReference: reference,
        failureReason: null,
        createdAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      });
      transaction.update(intentRef, {
        status: "credited",
        transactionId: transactionRef.id,
        creditedAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      });
      transaction.create(auditRef, {
        event: "wallet_funding_credited",
        actorUid: uid,
        uid,
        transactionId: transactionRef.id,
        providerReference: reference,
        amountKobo,
        timestamp: FieldValue.serverTimestamp(),
      });
      return true;
    });
  }

  async function verify(uid: string, reference: string): Promise<boolean> {
    const intentRef = options.db.collection("fundingIntents").doc(reference);
    const intent = await intentRef.get();
    if (!intent.exists || intent.get("uid") !== uid) {
      throw new HttpsError("permission-denied", "Funding reference is not available.");
    }
    return creditFundingIntent(reference);
  }

  async function expireIfStillPending(reference: string): Promise<void> {
    const intentRef = options.db.collection("fundingIntents").doc(reference);
    await options.db.runTransaction(async (transaction) => {
      const intent = await transaction.get(intentRef);
      if (!intent.exists || intent.get("status") !== "pending") return;
      const createdAt = intent.get("createdAt");
      if (
        !(createdAt instanceof Timestamp) ||
        now() - createdAt.toMillis() < 24 * 60 * 60 * 1000
      ) {
        return;
      }
      transaction.update(intentRef, {
        status: "expired",
        updatedAt: FieldValue.serverTimestamp(),
      });
    });
  }

  async function reconcile(): Promise<void> {
    const startedAt = Date.now();
    const cutoff = Timestamp.fromMillis(now() - 5 * 60 * 1000);
    const pending = await options.db
      .collection("fundingIntents")
      .where("status", "==", "pending")
      .where("createdAt", "<=", cutoff)
      .orderBy("createdAt", "asc")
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
          await creditFundingIntent(snapshot.id);
          await expireIfStillPending(snapshot.id);
          return true;
        } catch (error) {
          console.error("Could not reconcile wallet funding intent.", {
            reference: snapshot.id,
            errorName: error instanceof Error ? error.name : "unknown",
          });
          return false;
        }
      },
      (snapshot, error) => {
        console.error("Could not reconcile wallet funding intent.", {
          reference: snapshot.id,
          errorName: error instanceof Error ? error.name : "unknown",
        });
      },
    );
    console.info("Wallet funding reconciliation completed.", counts);
  }

  async function handleWebhook(
    rawBody: Buffer,
    paystackSignature: string | undefined,
    legacySignature: string | undefined,
  ): Promise<number> {
    const validSignature = verifyPaystackWebhookSignature(
      rawBody,
      paystackSignature,
      legacySignature,
      options.getSigningSecret(),
      options.getSecretKey(),
      now(),
    );
    if (!validSignature) return 401;

    let payload: unknown;
    try {
      payload = JSON.parse(rawBody.toString("utf8"));
    } catch {
      return 400;
    }
    if (!isRecord(payload) || payload.event !== "charge.success") {
      return 200;
    }
    const data = payload.data;
    const reference =
      isRecord(data) && typeof data.reference === "string"
        ? data.reference
        : undefined;
    if (
      reference === undefined ||
      reference.length > 128 ||
      !/^[A-Za-z0-9_-]+$/.test(reference)
    ) {
      return 200;
    }
    const intent = await options.db
      .collection("fundingIntents")
      .doc(reference)
      .get();
    if (!intent.exists) return 200;
    await creditFundingIntent(reference);
    return 200;
  }

  return {
    initialize,
    creditFundingIntent,
    verify,
    reconcile,
    handleWebhook,
  };
}
