#!/usr/bin/env node
"use strict";

import { createRequire } from "node:module";
import { randomInt, randomUUID } from "node:crypto";
import { existsSync } from "node:fs";
import { createServer } from "node:http";
import { spawn, spawnSync } from "node:child_process";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.dirname(fileURLToPath(import.meta.url));
const require = createRequire(path.join(root, "../functions/package.json"));
const { applicationDefault, initializeApp, getApps } =
  require("firebase-admin/app");
const { getAuth } = require("firebase-admin/auth");
const { FieldValue, getFirestore } = require("firebase-admin/firestore");

const localWebhookSigningSecret = "emulator-webhook-signing-secret";

function assertStagingTarget() {
  const target = process.env.TARGET_BASE_URL;
  const stagingProjectId = process.env.STAGING_PROJECT_ID;
  const productionProjectId = process.env.PRODUCTION_PROJECT_ID;
  const region = process.env.FUNCTIONS_REGION;
  if (!target || !stagingProjectId || !productionProjectId || !region) {
    throw new Error(
      "Set TARGET_BASE_URL, STAGING_PROJECT_ID, PRODUCTION_PROJECT_ID, and FUNCTIONS_REGION.",
    );
  }
  if (target.toLowerCase().includes(productionProjectId.toLowerCase())) {
    throw new Error("Refusing to send load to the configured production project.");
  }
  const url = new URL(target);
  const expectedHost = `${region}-${stagingProjectId}.cloudfunctions.net`;
  if (
    url.protocol !== "https:" ||
    url.hostname.toLowerCase() !== expectedHost.toLowerCase() ||
    (url.pathname !== "" && url.pathname !== "/") ||
    url.search ||
    url.hash
  ) {
    throw new Error("TARGET_BASE_URL must be the configured staging Functions host.");
  }
  if (stagingProjectId === productionProjectId) {
    throw new Error("Staging and production project IDs must be different.");
  }
  return target.replace(/\/+$/, "");
}

function assertLocalEmulatorTarget() {
  const projectId = "demo-hsk-data";
  const region = process.env.FUNCTIONS_REGION ?? "us-central1";
  const functionsHost = process.env.FUNCTIONS_EMULATOR_HOST ?? "127.0.0.1:5001";
  if (!/^(127\.0\.0\.1|localhost):\d+$/.test(functionsHost)) {
    throw new Error("Local load tests require a loopback Functions emulator.");
  }
  return {
    projectId,
    region,
    baseUrl: `http://${functionsHost}/${projectId}/${region}`,
  };
}

function parseArgs(args) {
  const localEmulator = args.includes("--local-emulator");
  const userIndex = args.indexOf("--users");
  if (
    userIndex < 0 ||
    userIndex + 1 >= args.length ||
    !/^[1-9]\d*$/.test(args[userIndex + 1]) ||
    args.some((argument, index) =>
      !["--local-emulator", "--users"].includes(argument) &&
      index !== userIndex + 1
    )
  ) {
    throw new Error(
      "Usage: set LOAD_TEST_SCRIPT and pass --users <N> [--local-emulator].",
    );
  }
  const count = Number(args[userIndex + 1]);
  if (!Number.isSafeInteger(count) || count > 1000) {
    throw new Error("User count must be between 1 and 1000.");
  }
  return { count, localEmulator };
}

async function exchangeDebugToken(projectId, appId, apiKey, debugToken) {
  const endpoint =
    `https://firebaseappcheck.googleapis.com/v1/projects/${projectId}` +
    `/apps/${appId}:exchangeDebugToken?key=${encodeURIComponent(apiKey)}`;
  const response = await fetch(endpoint, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ debugToken, limitedUse: false }),
  });
  const result = await response.json();
  if (!response.ok || typeof result.token !== "string") {
    throw new Error("Could not exchange the registered App Check debug token.");
  }
  return result.token;
}

async function mintIdToken(auth, apiKey, localEmulator) {
  const uid = `k6-${randomUUID()}`;
  const user = await auth.createUser({
    uid,
    email: `${uid}@hskdata-load.invalid`,
    displayName: "Staging load-test user",
  });
  const customToken = await auth.createCustomToken(user.uid);
  const authEmulatorHost = process.env.FIREBASE_AUTH_EMULATOR_HOST ??
    "127.0.0.1:9099";
  const identityToolkitUrl = localEmulator
    ? `http://${authEmulatorHost}/identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken`
    : "https://identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken";
  const response = await fetch(
    `${identityToolkitUrl}?key=${encodeURIComponent(apiKey)}`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ token: customToken, returnSecureToken: true }),
    },
  );
  const result = await response.json();
  if (!response.ok || typeof result.idToken !== "string") {
    throw new Error("Could not mint a staging test-user ID token.");
  }
  return { uid: user.uid, idToken: result.idToken };
}

async function postCallable(baseUrl, name, data, token, appCheckToken) {
  const response = await fetch(`${baseUrl}/${name}`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${token}`,
      "X-Firebase-AppCheck": appCheckToken,
    },
    body: JSON.stringify({ data }),
  });
  const body = await response.json();
  if (!response.ok || body.error) {
    throw new Error(`Staging fixture initialization failed at ${name}.`);
  }
  return body.result;
}

async function createFixtures(count, baseUrl, projectId, localEmulator) {
  const apiKey = localEmulator
    ? "emulator-api-key"
    : process.env.FIREBASE_API_KEY;
  const appId = process.env.FIREBASE_APP_ID;
  const startingBalance = Number(
    process.env.LOAD_TEST_STARTING_BALANCE_KOBO ?? "20000",
  );
  if ((!localEmulator && (!apiKey || !appId)) ||
      !Number.isSafeInteger(startingBalance) ||
      startingBalance < 20_000) {
    throw new Error(
      "Set staging Firebase app settings and a starting balance of at least 20000 kobo.",
    );
  }
  const firebaseApp = getApps().find((app) => app.name === "load-test-admin") ??
    initializeApp(
      localEmulator
        ? { projectId }
        : { credential: applicationDefault(), projectId },
      "load-test-admin",
    );
  const auth = getAuth(firebaseApp);
  const db = getFirestore(firebaseApp);
  const users = [];
  if (localEmulator) {
    await db.collection("catalogMeta").doc("airtimeNetworks").set({
      activeNetworks: ["mtn"],
      updatedAt: FieldValue.serverTimestamp(),
    });
  }
  const appCheckToken = localEmulator
    ? [
        Buffer.from(JSON.stringify({ alg: "none", typ: "JWT" })).toString("base64url"),
        Buffer.from(JSON.stringify({ sub: "emulator-test-app" })).toString("base64url"),
        "emulator-only",
      ].join(".")
    : await exchangeDebugToken(
        projectId,
        appId,
        apiKey,
        process.env.APP_CHECK_DEBUG_TOKEN ?? "",
      );

  for (let offset = 0; offset < count; offset += 10) {
    const batch = [];
    for (let index = offset; index < Math.min(offset + 10, count); index += 1) {
      batch.push((async () => {
        const identity = await mintIdToken(auth, apiKey, localEmulator);
        let accountNumber;
        for (let attempt = 0; attempt < 10; attempt += 1) {
          accountNumber = String(randomInt(1_000_000_000, 10_000_000_000));
          try {
            await db.collection("accountNumbers").doc(accountNumber).create({
              uid: identity.uid,
              createdAt: FieldValue.serverTimestamp(),
            });
            break;
          } catch (error) {
            if (attempt === 9) throw error;
            accountNumber = undefined;
          }
        }
        if (!accountNumber) throw new Error("Could not reserve a load-test account.");

        await db.collection("users").doc(identity.uid).create({
          fullName: "Staging Load Test",
          phoneNumber: `+23480${String(index).padStart(8, "0")}`,
          accountNumber,
          createdAt: FieldValue.serverTimestamp(),
          updatedAt: FieldValue.serverTimestamp(),
        });
        await db.collection("wallets").doc(identity.uid).create({
          balanceKobo: startingBalance,
          totalInKobo: startingBalance,
          totalOutKobo: 0,
          currency: "NGN",
          updatedAt: FieldValue.serverTimestamp(),
        });
        await postCallable(
          baseUrl,
          "storeTransactionPin",
          { pin: "2468" },
          identity.idToken,
          appCheckToken,
        );
        users.push({
          idToken: identity.idToken,
          accountNumber,
        });
      })());
    }
    await Promise.all(batch);
  }
  return { users, appCheckToken };
}

async function run() {
  const { count, localEmulator } = parseArgs(process.argv.slice(2));
  const target = localEmulator
    ? assertLocalEmulatorTarget()
    : {
        projectId: process.env.STAGING_PROJECT_ID,
        region: process.env.FUNCTIONS_REGION,
        baseUrl: assertStagingTarget(),
      };
  const { baseUrl, projectId } = target;
  const script = process.env.LOAD_TEST_SCRIPT;
  if (!["read-load.js", "money-load.js", "paystack-webhook.js"].includes(script ?? "")) {
    throw new Error("Set LOAD_TEST_SCRIPT to a load-test script.");
  }
  if (!localEmulator && script !== "paystack-webhook.js" &&
      !process.env.APP_CHECK_DEBUG_TOKEN) {
    throw new Error("Set APP_CHECK_DEBUG_TOKEN from Firebase Console's registered staging debug token.");
  }
  if (!localEmulator && script === "money-load.js" && count < 200) {
    throw new Error("Provision at least 200 users for money-load.js.");
  }
  if (!localEmulator && script === "read-load.js" && count < 1000) {
    throw new Error("Provision 1000 users for the 1000-VU read load test.");
  }
  if (localEmulator && script === "read-load.js" && count < 10) {
    throw new Error("Provision at least 10 users for the local read smoke test.");
  }
  if (localEmulator && script === "money-load.js" && count < 2) {
    throw new Error("Provision at least two users for the local money smoke test.");
  }
  const installedK6Path = "C:\\Program Files\\k6\\k6.exe";
  const k6Path = process.env.K6_BIN ??
    (process.platform === "win32" && existsSync(installedK6Path)
      ? installedK6Path
      : "k6");
  const k6Version = spawnSync(k6Path, ["version"], { stdio: "ignore" });
  if (k6Version.error || k6Version.status !== 0) {
    throw new Error("Install k6 or set K6_BIN before provisioning test users.");
  }

  const { users, appCheckToken } = script === "paystack-webhook.js"
    ? { users: [], appCheckToken: "" }
    : await createFixtures(count, baseUrl, projectId, localEmulator);
  const brokerToken = randomUUID();
  const server = createServer((request, response) => {
    const loopback = request.socket.remoteAddress === "127.0.0.1" ||
      request.socket.remoteAddress === "::1" ||
      request.socket.remoteAddress === "::ffff:127.0.0.1";
    if (
      !loopback ||
      !/^\/tokens\/\d+$/.test(request.url ?? "") ||
      request.headers.authorization !== `Bearer ${brokerToken}`
    ) {
      response.writeHead(404).end();
      return;
    }
    const userIndex = Number(request.url.split("/")[2]) - 1;
    if (userIndex < 0 || userIndex >= users.length) {
      response.writeHead(404).end();
      return;
    }
    response.writeHead(200, {
      "Content-Type": "application/json",
      "Cache-Control": "no-store",
    });
    response.end(JSON.stringify(users[userIndex]));
  });
  let brokerUrl = "";
  if (users.length > 0) {
    await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
    const address = server.address();
    brokerUrl = `http://127.0.0.1:${address.port}`;
  }
  const child = spawn(
    k6Path,
    ["run", path.join(root, script)],
    {
      stdio: "inherit",
      env: {
        ...process.env,
        TARGET_BASE_URL: baseUrl,
        FUNCTIONS_REGION: target.region,
        APP_CHECK_TOKEN: appCheckToken,
        LOAD_TEST_MODE: localEmulator ? "local" : "staging",
        LOAD_TEST_BROKER_URL: brokerUrl,
        LOAD_TEST_BROKER_TOKEN: brokerToken,
        LOAD_TEST_USERS: String(count),
        PAYSTACK_WEBHOOK_SIGNING_SECRET: localEmulator
          ? localWebhookSigningSecret
          : process.env.PAYSTACK_WEBHOOK_SIGNING_SECRET,
      },
    },
  );
  const childResult = await new Promise((resolve) => {
    child.once("error", (error) => resolve({ error }));
    child.once("close", (status, signal) => resolve({ status, signal }));
  });
  if (server.listening) await new Promise((resolve) => server.close(resolve));
  if (childResult.error) throw new Error("Could not launch k6.");
  if (childResult.signal) {
    throw new Error(`k6 stopped by ${childResult.signal}.`);
  }
  process.exitCode = childResult.status ?? 1;
}

run().catch((error) => {
  console.error(`Load test setup failed: ${error.message}`);
  process.exitCode = 1;
});
