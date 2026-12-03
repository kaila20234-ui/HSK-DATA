import { Rate } from "k6/metrics";
import { callable, loadToken, targetBaseUrl, assertAppCheckToken } from "./common.js";

const errors = new Rate("read_errors");
const baseUrl = targetBaseUrl();
assertAppCheckToken();
const localEmulator = __ENV.LOAD_TEST_MODE === "local";

export const options = {
  ...(localEmulator
    ? {
        scenarios: {
          local_smoke: {
            executor: "constant-vus",
            vus: 3,
            duration: "60s",
          },
        },
      }
    : {
        stages: [
        { duration: "5m", target: 1000 },
        { duration: "1m", target: 1000 },
        { duration: "15s", target: 0 },
        ],
    }),
  thresholds: {
    ...(!localEmulator && {
      "http_req_duration{operation:wallet_summary}": ["p(95)<1500"],
      "http_req_duration{operation:list_transactions}": ["p(95)<1500"],
    }),
    read_errors: ["rate<0.01"],
  },
};

let fixture;

export default function () {
  if (!fixture) fixture = loadToken(__VU);
  const token = fixture.idToken;

  const summary = callable(
    baseUrl,
    "getWalletSummary",
    {},
    token,
    "wallet_summary",
  );
  errors.add(!summary.passed, { operation: "wallet_summary" });

  const transactions = callable(
    baseUrl,
    "listTransactions",
    { limit: 20 },
    token,
    "list_transactions",
  );
  errors.add(!transactions.passed, { operation: "list_transactions" });
}
