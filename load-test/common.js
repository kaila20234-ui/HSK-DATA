import { check } from "k6";
import http from "k6/http";

export function targetBaseUrl() {
  const target = __ENV.TARGET_BASE_URL;
  const localEmulator = __ENV.LOAD_TEST_MODE === "local";
  const stagingProjectId = __ENV.STAGING_PROJECT_ID;
  const productionProjectId = __ENV.PRODUCTION_PROJECT_ID;
  const region = __ENV.FUNCTIONS_REGION;
  if (!target || !region || (!localEmulator && (!stagingProjectId || !productionProjectId))) {
    throw new Error(
      "Set TARGET_BASE_URL, STAGING_PROJECT_ID, PRODUCTION_PROJECT_ID, and FUNCTIONS_REGION.",
    );
  }
  if (
    productionProjectId &&
    target.toLowerCase().includes(productionProjectId.toLowerCase())
  ) {
    throw new Error("Refusing to send load to the configured production project.");
  }
  const parsed = target.match(
    /^([a-z][a-z0-9+.-]*):\/\/([^/?#]+)([^?#]*)(\?[^#]*)?(#.*)?$/i,
  );
  if (!parsed || parsed[2].includes("@")) {
    throw new Error(
      localEmulator
        ? "TARGET_BASE_URL must be an absolute local emulator URL."
        : "TARGET_BASE_URL must be an absolute HTTPS URL.",
    );
  }
  const protocol = `${parsed[1].toLowerCase()}:`;
  const authority = parsed[2].toLowerCase();
  const pathname = parsed[3] || "";
  const hostname = authority.replace(/:\d+$/, "");
  if (localEmulator) {
    const isLoopback = ["127.0.0.1", "localhost"].includes(hostname);
    if (
      protocol !== "http:" ||
      !isLoopback ||
      pathname !== `/demo-hsk-data/${region}` ||
      parsed[4] ||
      parsed[5]
    ) {
      throw new Error("Local load tests must target the demo Firebase Functions emulator.");
    }
  } else {
    const expectedHost = `${region}-${stagingProjectId}.cloudfunctions.net`;
    if (
      protocol !== "https:" ||
      authority !== expectedHost.toLowerCase() ||
      (pathname !== "" && pathname !== "/") ||
      parsed[4] ||
      parsed[5]
    ) {
      throw new Error("TARGET_BASE_URL must be the configured staging Functions host.");
    }
  }
  return target.replace(/\/+$/, "");
}

export function loadToken(vuNumber) {
  const response = http.get(
    `${__ENV.LOAD_TEST_BROKER_URL}/tokens/${vuNumber}`,
    {
      headers: {
        Authorization: `Bearer ${__ENV.LOAD_TEST_BROKER_TOKEN}`,
      },
      tags: { operation: "fixture_setup" },
    },
  );
  if (response.status !== 200) {
    throw new Error("Could not retrieve in-memory staging test tokens.");
  }
  const token = response.json();
  if (!token || typeof token.idToken !== "string") {
    throw new Error("The staging test-user token is missing.");
  }
  return token;
}

export function callable(baseUrl, name, data, token, operation) {
  const response = http.post(
    `${baseUrl}/${name}`,
    JSON.stringify({ data }),
    {
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${token}`,
        "X-Firebase-AppCheck": __ENV.APP_CHECK_TOKEN,
      },
      tags: { operation },
    },
  );
  let body;
  try {
    body = response.json();
  } catch {
    body = null;
  }
  const passed = check(response, {
    [`${operation} returned callable success`]: (result) =>
      result.status === 200 &&
      body !== null &&
      body.error === undefined &&
      body.result !== undefined,
  });
  if (!passed) {
    const errorCode = body?.error?.status ?? body?.error?.code ?? "unknown";
    console.error(`${operation} callable failed (HTTP ${response.status}, ${errorCode}).`);
  }
  return { response, body, passed };
}

export function assertAppCheckToken() {
  if (!__ENV.APP_CHECK_TOKEN) {
    throw new Error(
      "APP_CHECK_TOKEN must contain an App Check token exchanged from the registered debug token.",
    );
  }
}
