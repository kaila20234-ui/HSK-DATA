import { Rate } from "k6/metrics";
import crypto from "k6/crypto";
import http from "k6/http";
import { targetBaseUrl } from "./common.js";

const errors = new Rate("webhook_errors");
const baseUrl = targetBaseUrl();
const localEmulator = __ENV.LOAD_TEST_MODE === "local";
const signingSecret = __ENV.PAYSTACK_WEBHOOK_SIGNING_SECRET;
if (!signingSecret) {
  throw new Error("Set PAYSTACK_WEBHOOK_SIGNING_SECRET in the environment.");
}

export const options = {
  vus: localEmulator ? 5 : 50,
  duration: localEmulator ? "10s" : "1m",
  thresholds: {
    ...(!localEmulator && {
      "http_req_duration{operation:paystack_webhook}": ["p(95)<4000"],
    }),
    webhook_errors: ["rate<0.01"],
  },
};

export default function () {
  const timestamp = Math.floor(Date.now() / 1000);
  const reference = `k6-unknown-${__VU}-${__ITER}-${Math.random().toString(36).slice(2)}`;
  const body = JSON.stringify({
    event: "charge.success",
    data: { reference },
  });
  const digest = crypto.hmac(
    "sha512",
    signingSecret,
    `${timestamp}.${body}`,
    "hex",
  );
  const response = http.post(`${baseUrl}/paystackWebhook`, body, {
    headers: {
      "Content-Type": "application/json",
      "Paystack-Signature": `t=${timestamp},v1=whk_loadtest:${digest}`,
    },
    tags: { operation: "paystack_webhook" },
  });
  const passed = response.status === 200 && response.body === "OK";
  errors.add(!passed);
}
