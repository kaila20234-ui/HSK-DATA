import { Rate } from "k6/metrics";
import { callable, loadToken, targetBaseUrl, assertAppCheckToken } from "./common.js";

const errors = new Rate("money_errors");
const baseUrl = targetBaseUrl();
assertAppCheckToken();
const localEmulator = __ENV.LOAD_TEST_MODE === "local";

export const options = {
  scenarios: {
    staging_money_operations: {
      executor: "per-vu-iterations",
      vus: localEmulator ? Math.min(Number(__ENV.LOAD_TEST_USERS), 3) : 200,
      iterations: 1,
      maxDuration: "2m",
    },
  },
  thresholds: {
    ...(!localEmulator && {
      "http_req_duration{operation:purchase}": ["p(95)<4000"],
      "http_req_duration{operation:transfer}": ["p(95)<4000"],
    }),
    money_errors: ["rate<0.01"],
  },
};

let fixture;

export default function () {
  if (!fixture) fixture = loadToken(__VU);
  const sender = fixture;
  const recipientIndex = (__VU % Number(__ENV.LOAD_TEST_USERS));
  const recipient = loadToken(recipientIndex + 1);
  const unique = `${Date.now()}-${__VU}-${__ITER}-${Math.random().toString(36).slice(2)}`;

  const transfer = callable(
    baseUrl,
    "createTransfer",
    {
      recipientAccountNumber: recipient.accountNumber,
      amountKobo: 10_000,
      note: "staging load test",
      pin: "2468",
      idempotencyKey: `k6-transfer-${unique}`,
    },
    sender.idToken,
    "transfer",
  );
  errors.add(!transfer.passed, { operation: "transfer" });

  const purchase = callable(
    baseUrl,
    "createPurchase",
    {
      service: "airtime",
      details: {
        network: "mtn",
        phone: localEmulator ? "08012345678" : "08011111111",
      },
      amountKobo: 10_000,
      pin: "2468",
      idempotencyKey: `k6-purchase-${unique}`,
    },
    sender.idToken,
    "purchase",
  );
  errors.add(!purchase.passed, { operation: "purchase" });
}
