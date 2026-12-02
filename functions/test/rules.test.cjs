const assert = require("node:assert/strict");
const { readFileSync } = require("node:fs");
const path = require("node:path");
const { after, test } = require("node:test");
const {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} = require("@firebase/rules-unit-testing");
const {
  deleteDoc,
  doc,
  getDoc,
  setDoc,
  updateDoc,
} = require("firebase/firestore");
const {
  deleteObject,
  getMetadata,
  ref,
  uploadBytes,
} = require("firebase/storage");

const firestoreEmulator = process.env.FIRESTORE_EMULATOR_HOST;
const emulatorsConfigured = Boolean(firestoreEmulator);
const [firestoreHost = "127.0.0.1", firestorePort = "8080"] =
  firestoreEmulator?.split(":") ?? [];

const environmentPromise = emulatorsConfigured
  ? initializeTestEnvironment({
    projectId: "demo-hsk-data",
    firestore: {
      host: firestoreHost,
      port: Number(firestorePort),
      rules: readFileSync(path.join(__dirname, "../../firestore.rules"), "utf8"),
    },
    storage: {
      host: "127.0.0.1",
      port: 9199,
      rules: readFileSync(path.join(__dirname, "../../storage.rules"), "utf8"),
    },
  })
  : Promise.resolve(undefined);

after(async () => {
  const environment = await environmentPromise;
  await environment?.cleanup();
});

test("Firestore denies client reads and writes", { skip: !emulatorsConfigured }, async () => {
  const environment = await environmentPromise;
  const firestore = environment.authenticatedContext("customer-a").firestore();
  await assertFails(getDoc(doc(firestore, "users/customer-a")));
  await assertFails(setDoc(doc(firestore, "users/customer-a"), { name: "A" }));
});

test("Firestore denies client access to balances, transactions, roles, and PIN data", {
  skip: !emulatorsConfigured,
}, async () => {
  const environment = await environmentPromise;
  const firestore = environment.authenticatedContext("customer-a").firestore();
  const protectedDocuments = [
    ["wallets/customer-a", { uid: "customer-a", balanceKobo: 100000 }],
    ["transactions/transaction-a", { uid: "customer-a", amountKobo: 10000 }],
    ["roles/customer-a", { uid: "customer-a", role: "admin" }],
    ["users/customer-a", {
      uid: "customer-a",
      transactionPin: { salt: "test", hash: "test" },
    }],
    ["customerCredentials/customer-a", {
      uid: "customer-a",
      passwordHash: "test",
    }],
  ];

  for (const [path, data] of protectedDocuments) {
    const reference = doc(firestore, path);
    await assertFails(setDoc(reference, data));
  }

  await environment.withSecurityRulesDisabled(async (context) => {
    const adminFirestore = context.firestore();
    for (const [path, data] of protectedDocuments) {
      await setDoc(doc(adminFirestore, path), data);
    }
  });

  for (const [path] of protectedDocuments) {
    const reference = doc(firestore, path);
    await assertFails(getDoc(reference));
    await assertFails(updateDoc(reference, { clientWrite: true }));
    await assertFails(deleteDoc(reference));
  }
});

test("Storage limits profile images to their authenticated owner", { skip: !emulatorsConfigured }, async () => {
  const environment = await environmentPromise;
  const ownerStorage = environment.authenticatedContext("customer-a").storage();
  const ownerImage = ref(ownerStorage, "users/customer-a/profile/avatar");
  await assertSucceeds(
    uploadBytes(ownerImage, new Uint8Array([1, 2, 3]), {
      contentType: "image/jpeg",
    }),
  );
  await assertSucceeds(getMetadata(ownerImage));

  const otherStorage = environment.authenticatedContext("customer-b").storage();
  await assertFails(
    getMetadata(ref(otherStorage, "users/customer-a/profile/avatar")),
  );
  await assertFails(
    uploadBytes(
      ref(otherStorage, "users/customer-a/profile/avatar"),
      new Uint8Array([1]),
      { contentType: "image/jpeg" },
    ),
  );
  await assertSucceeds(deleteObject(ownerImage));
});

test("Storage denies unauthenticated and non-avatar access", {
  skip: !emulatorsConfigured,
}, async () => {
  const environment = await environmentPromise;
  const ownerStorage = environment.authenticatedContext("customer-a").storage();
  const otherObject = ref(ownerStorage, "users/customer-a/profile/other");
  await assertFails(getMetadata(otherObject));
  await assertFails(
    uploadBytes(otherObject, new Uint8Array([1]), {
      contentType: "image/jpeg",
    }),
  );

  const unauthenticatedStorage = environment.unauthenticatedContext().storage();
  const ownerImage = ref(
    unauthenticatedStorage,
    "users/customer-a/profile/avatar",
  );
  await assertFails(getMetadata(ownerImage));
  await assertFails(
    uploadBytes(ownerImage, new Uint8Array([1]), {
      contentType: "image/jpeg",
    }),
  );
});

test("Storage rejects oversized and non-image profile uploads", { skip: !emulatorsConfigured }, async () => {
  const environment = await environmentPromise;
  const storage = environment.authenticatedContext("customer-a").storage();
  const image = ref(storage, "users/customer-a/profile/avatar");
  await assertFails(
    uploadBytes(image, new Uint8Array(5 * 1024 * 1024 + 1), {
      contentType: "image/jpeg",
    }),
  );
  await assertFails(
    uploadBytes(image, new Uint8Array([1, 2, 3]), {
      contentType: "text/plain",
    }),
  );
});
