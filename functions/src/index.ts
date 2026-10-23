import { getAuth } from "firebase-admin/auth";
import { initializeApp } from "firebase-admin/app";
import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { randomInt } from "node:crypto";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { resolveAccountProfilePhone } from "./account-profile-phone.js";
import {
  getProfileData,
  updateProfileData,
  type ProfileDataStore,
} from "./profile-store.js";
import {
  hasTransactionPin,
  makeTransactionPinRecord,
  verifyTransactionPinData,
  type TransactionPinStore,
} from "./transaction-pin.js";

initializeApp();

const enforceAppCheck = process.env.FUNCTIONS_EMULATOR !== "true";

export const getPaymentSetupStatus = onCall(
  { enforceAppCheck },
  (request) => {
    if (!request.auth) {
      throw new HttpsError(
        "unauthenticated",
        "Sign in before checking payment setup.",
      );
    }

    return {
      transactionsEnabled: false,
      providers: {
        airtimeAndBills: "not_configured",
        paymentCollection: "not_configured",
      },
      message:
        "Payments remain disabled until provider sandbox credentials, " +
        "transaction handling, and verification are configured.",
    };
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
      process.env.FUNCTIONS_EMULATOR,
    );

    const db = getFirestore();
    const profileRef = db.collection("users").doc(uid);

    for (let attempt = 0; attempt < 10; attempt += 1) {
      const accountNumber = randomInt(1_000_000_000, 10_000_000_000).toString();
      const accountNumberRef = db
        .collection("accountNumbers")
        .doc(accountNumber);

      const result = await db.runTransaction(async (transaction) => {
        const profile = await transaction.get(profileRef);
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
  const transactionPin = makeTransactionPinRecord(pin);

  await getFirestore()
    .collection("users")
    .doc(uid)
    .set(
      {
        transactionPin: {
          ...transactionPin,
          updatedAt: FieldValue.serverTimestamp(),
        },
      },
      { merge: true },
    );

  return { stored: true };
});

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
          firestoreTransaction.set(userRefFor(uid), values, { merge: true });
        },
      }),
    );
  },
};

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

export const verifyTransactionPin = onCall({ enforceAppCheck }, async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Sign in before verifying your PIN.");
  }

  const pin = validateTransactionPin(request.data?.pin);
  return verifyTransactionPinData(transactionPinStore, uid, pin);
});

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

  try {
    await db.runTransaction(async (transaction) => {
      const deletion = await transaction.get(deletionRef);
      const profile = await transaction.get(profileRef);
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
    await deletionRef.delete();
  } catch (error) {
    console.error("Could not clear completed account-deletion marker.", error);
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

  return { deleted: true, alreadyDeleted };
});

const profileDataStore: ProfileDataStore = {
  async get(uid) {
    const snapshot = await getFirestore().collection("users").doc(uid).get();
    return snapshot.data();
  },
  async merge(uid, profile) {
    await getFirestore()
      .collection("users")
      .doc(uid)
      .set(
        { ...profile, updatedAt: FieldValue.serverTimestamp() },
        { merge: true },
      );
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
