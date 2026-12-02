const assert = require("node:assert/strict");
const { test } = require("node:test");
const {
  VtpassProvider,
  vtpassServiceIds,
} = require("../lib/providers/vtpass.js");

const config = {
  baseUrl: "https://sandbox.vtpass.com/api",
  apiKey: "sandbox-api-key",
  secretKey: "sandbox-secret-key",
  publicKey: "sandbox-public-key",
};

function providerWith(responses) {
  const requests = [];
  const provider = new VtpassProvider({
    ...config,
    httpClient: {
      async request(url, options) {
        requests.push({ url, options });
        const response = responses.shift();
        if (response instanceof Error) throw response;
        return response;
      },
    },
  });
  return { provider, requests };
}

function request(service = "airtime", overrides = {}) {
  return {
    transactionId: "transaction-123",
    providerRequestId: "202612021020request123",
    service,
    amountKobo: 25000,
    details: {
      phone: "08011111111",
      provider: "ikeja",
      meterNumber: "1111111111111",
      meterType: "Prepaid",
      smartcardNumber: "1212121212",
    },
    catalogItem: {
      id: "catalog-item",
      network: "mtn",
      planCode: "mtn-100mb-1000",
      name: "MTN data plan",
    },
    ...overrides,
  };
}

function providerResponse(code, status = "delivered", extra = {}) {
  return {
    status: 200,
    body: {
      code,
      requestId: "202612021020request123",
      content: { transactions: { status, transactionId: "vtpass-ref-1" } },
      ...extra,
    },
  };
}

test("maps the catalog networks and services to documented VTpass service IDs", () => {
  assert.deepEqual(vtpassServiceIds, {
    airtime: {
      mtn: "mtn",
      airtel: "airtel",
      glo: "glo",
      "9mobile": "etisalat",
    },
    data: {
      mtn: "mtn-data",
      airtel: "airtel-data",
      glo: "glo-data",
      "9mobile": "etisalat-data",
    },
    electricity: {
      eko: "eko-electric",
      ikeja: "ikeja-electric",
      abuja: "abuja-electric",
    },
    tv: {
      dstv: "dstv",
      gotv: "gotv",
      startimes: "startimes",
    },
  });
});

test("purchase sends an authenticated VTpass pay request with a stable request ID", async () => {
  const { provider, requests } = providerWith([
    providerResponse("000"),
  ]);
  const result = await provider.purchaseAirtime(request());

  assert.equal(result.status, "success");
  assert.equal(result.reference, "vtpass-ref-1");
  assert.equal(requests[0].url, "https://sandbox.vtpass.com/api/pay");
  assert.equal(requests[0].options.method, "POST");
  assert.equal(requests[0].options.headers["api-key"], config.apiKey);
  assert.equal(requests[0].options.headers["secret-key"], config.secretKey);
  assert.deepEqual(JSON.parse(requests[0].options.body), {
    request_id: "202612021020request123",
    serviceID: "mtn",
    amount: 250,
    phone: "08011111111",
  });
});

test("data, electricity, and TV use their documented biller fields", async () => {
  const { provider, requests } = providerWith([
    providerResponse("000"),
    providerResponse("000"),
    providerResponse("000"),
  ]);
  await provider.purchaseData(request("data", {
    catalogItem: { id: "data", network: "9mobile", planCode: "eti-100" },
  }));
  await provider.payBill(request("electricity", {
    catalogItem: { id: "electricity", network: "abuja", planCode: "unused" },
  }));
  await provider.payBill(request("tv", {
    catalogItem: { id: "tv", network: "dstv", planCode: "dstv-padi" },
  }));

  assert.deepEqual(
    requests.map(({ options }) => JSON.parse(options.body)),
    [
      {
        request_id: "202612021020request123",
        serviceID: "etisalat-data",
        amount: 250,
        phone: "08011111111",
        billersCode: "08011111111",
        variation_code: "eti-100",
      },
      {
        request_id: "202612021020request123",
        serviceID: "abuja-electric",
        amount: 250,
        phone: "08011111111",
        billersCode: "1111111111111",
        variation_code: "prepaid",
      },
      {
        request_id: "202612021020request123",
        serviceID: "dstv",
        amount: 250,
        phone: "08011111111",
        billersCode: "1212121212",
        variation_code: "dstv-padi",
        subscription_type: "change",
      },
    ],
  );
});

test("only code 000 with delivered status is successful and stores electricity tokens", async () => {
  const { provider } = providerWith([
    {
      status: 200,
      body: {
        code: "000",
        content: { transactions: { status: "delivered" } },
        Token: "prepaid-secret-token",
        PurchasedUnits: "13.3",
      },
    },
  ]);
  const result = await provider.payBill(request("electricity", {
    catalogItem: { id: "electricity", network: "ikeja", planCode: "unused" },
  }));

  assert.equal(result.status, "success");
  assert.equal(result.providerToken, "prepaid-secret-token");
  assert.equal(result.providerUnits, "13.3");
});

test("initiated, pending, and undocumented status values stay pending", async () => {
  for (const status of [
    "initiated",
    "pending",
    "processing",
    "failed",
    "reversed",
  ]) {
    const { provider } = providerWith([providerResponse("000", status)]);
    assert.equal(
      (await provider.purchaseAirtime(request())).status,
      "pending",
      `status ${status}`,
    );
  }
});

test("documented failure codes fail and low provider balance is distinguished", async () => {
  for (const code of ["016", "040", "091"]) {
    const { provider } = providerWith([providerResponse(code)]);
    const result = await provider.purchaseAirtime(request());
    assert.equal(result.status, "failed");
    assert.equal(result.failureCode, code);
  }

  const { provider } = providerWith([providerResponse("018")]);
  assert.deepEqual(await provider.purchaseAirtime(request()), {
    status: "failed",
    reference: "vtpass-ref-1",
    failureReason: "Service temporarily unavailable",
    failureCode: "018",
  });
});

test("unknown response codes and non-200/invalid responses remain pending", async () => {
  for (const response of [
    providerResponse("010"),
    providerResponse("099"),
    { status: 503, body: providerResponse("000").body },
    { status: 200, body: null },
  ]) {
    const { provider } = providerWith([response]);
    assert.equal((await provider.purchaseAirtime(request())).status, "pending");
  }
});

test("timeouts remain pending without retrying pay", async () => {
  const { provider, requests } = providerWith([new Error("request timed out")]);
  const result = await provider.purchaseAirtime(request());
  assert.equal(result.status, "pending");
  assert.equal(requests.length, 1);
});

test("requery reuses the saved request ID and uses POST credentials", async () => {
  const { provider, requests } = providerWith([providerResponse("099", "pending")]);
  const result = await provider.checkStatus(request("airtime"));

  assert.equal(result.status, "pending");
  assert.equal(requests[0].url, "https://sandbox.vtpass.com/api/requery");
  assert.equal(requests[0].options.method, "POST");
  assert.equal(requests[0].options.headers["api-key"], config.apiKey);
  assert.equal(requests[0].options.headers["secret-key"], config.secretKey);
  assert.deepEqual(JSON.parse(requests[0].options.body), {
    request_id: "202612021020request123",
  });
});

test("merchant verification posts only biller identity fields and returns name internally", async () => {
  const { provider, requests } = providerWith([
    {
      status: 200,
      body: { code: "020", content: { Customer_Name: "Test Customer" } },
    },
    {
      status: 200,
      body: { code: "000", content: { Customer_Name: "Decoder Owner" } },
    },
  ]);
  assert.equal(
    await provider.verifyMeter({
      network: "ikeja",
      billersCode: "1111111111111",
      meterType: "Prepaid",
    }),
    "Test Customer",
  );
  assert.equal(
    await provider.verifySmartcard({
      network: "gotv",
      billersCode: "1212121212",
    }),
    "Decoder Owner",
  );
  assert.equal(requests[0].url, "https://sandbox.vtpass.com/api/merchant-verify");
  assert.deepEqual(
    requests.map(({ options }) => JSON.parse(options.body)),
    [
      {
        billersCode: "1111111111111",
        serviceID: "ikeja-electric",
        type: "prepaid",
      },
      { billersCode: "1212121212", serviceID: "gotv" },
    ],
  );
  assert.equal(requests[0].options.headers["secret-key"], config.secretKey);
});

test("valid biller verification without a name returns a placeholder", async () => {
  const { provider } = providerWith([
    { status: 200, body: { code: "000", content: {} } },
    {
      status: 200,
      body: { code: "020", content: { WrongBillersCode: false } },
    },
    {
      status: 200,
      body: { code: "020", content: { WrongBillersCode: true } },
    },
  ]);
  assert.equal(
    await provider.verifyMeter({
      network: "ikeja",
      billersCode: "1111111111111",
      meterType: "Prepaid",
    }),
    "Verified customer",
  );
  assert.equal(
    await provider.verifySmartcard({
      network: "gotv",
      billersCode: "1212121212",
    }),
    "Verified customer",
  );
  assert.equal(
    await provider.verifyMeter({
      network: "ikeja",
      billersCode: "1111111111111",
      meterType: "Prepaid",
    }),
    null,
  );
});

test("service variations use the GET API key and public key authentication", async () => {
  const { provider, requests } = providerWith([
    {
      status: 200,
      body: {
        response_description: "000",
        content: {
          variations: [
            {
              variation_code: "mtn-10mb-100",
              name: "MTN 10 MB",
              variation_amount: "100.00",
            },
          ],
        },
      },
    },
  ]);
  const variations = await provider.getServiceVariations("data", "mtn");

  assert.deepEqual(variations, [
    {
      variationCode: "mtn-10mb-100",
      name: "MTN 10 MB",
      amount: "100.00",
    },
  ]);
  assert.equal(
    requests[0].url,
    "https://sandbox.vtpass.com/api/service-variations?serviceID=mtn-data",
  );
  assert.equal(requests[0].options.method, "GET");
  assert.equal(requests[0].options.headers["api-key"], config.apiKey);
  assert.equal(requests[0].options.headers["public-key"], config.publicKey);
  assert.equal(requests[0].options.headers["secret-key"], undefined);
});

test("balance endpoint uses documented GET credentials and returns kobo", async () => {
  const { provider, requests } = providerWith([
    {
      status: 200,
      body: { code: 1, contents: { balance: 1234.56 } },
    },
  ]);
  assert.equal(await provider.getBalanceKobo(), 123456);
  assert.equal(requests[0].url, "https://sandbox.vtpass.com/api/balance");
  assert.equal(requests[0].options.method, "GET");
  assert.equal(requests[0].options.headers["api-key"], config.apiKey);
  assert.equal(requests[0].options.headers["public-key"], config.publicKey);
  assert.equal(requests[0].options.headers["secret-key"], undefined);
});

test("balance endpoint rejects malformed and unsafe balances", async () => {
  for (const body of [
    { code: 0, contents: { balance: 500 } },
    { code: 1, contents: { balance: -1 } },
    { code: 1, contents: { balance: Number.MAX_SAFE_INTEGER } },
  ]) {
    const { provider } = providerWith([{ status: 200, body }]);
    await assert.rejects(provider.getBalanceKobo(), /balance response/);
  }
});

test("status requery retries transient failures at most twice", async () => {
  const { provider, requests } = providerWith([
    new Error("temporary network failure"),
    new Error("temporary network failure"),
    providerResponse("000"),
  ]);
  const result = await provider.checkStatus(request());
  assert.equal(result.status, "success");
  assert.equal(requests.length, 3);
});
