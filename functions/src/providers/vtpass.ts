import { HttpsError } from "firebase-functions/v2/https";
import { retryWithBackoff } from "../provider-retry.js";
import type {
  ProviderAdapter,
  ProviderRequest,
  ProviderResult,
  ProviderVerificationRequest,
} from "./provider-adapter.js";

export const vtpassServiceIds = {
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
} as const;

export interface VtpassHttpResponse {
  status: number;
  body: unknown;
}

export interface VtpassHttpClient {
  request(
    url: string,
    options: {
      method: "GET" | "POST";
      headers: Record<string, string>;
      body?: string;
      signal?: AbortSignal;
    },
  ): Promise<VtpassHttpResponse>;
}

export interface VtpassProviderConfig {
  baseUrl: string;
  apiKey: string;
  secretKey: string;
  publicKey: string;
  httpClient?: VtpassHttpClient;
}

export interface VtpassServiceVariation {
  variationCode: string;
  name: string;
  amount: string;
}

export class FetchVtpassHttpClient implements VtpassHttpClient {
  async request(
    url: string,
    options: {
      method: "GET" | "POST";
      headers: Record<string, string>;
      body?: string;
      signal?: AbortSignal;
    },
  ): Promise<VtpassHttpResponse> {
    const response = await fetch(url, {
      ...options,
      signal: options.signal ?? AbortSignal.timeout(20_000),
    });
    let body: unknown = null;
    try {
      body = await response.json();
    } catch {
      body = null;
    }
    return { status: response.status, body };
  }
}

type VtpassService = ProviderRequest["service"];

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function text(value: unknown): string | null {
  if (typeof value === "string" && value.trim().length > 0) return value.trim();
  if (typeof value === "number" && Number.isFinite(value)) return String(value);
  return null;
}

function resolveServiceId(service: VtpassService, network: string): string {
  const normalized = network.trim().toLowerCase();
  const serviceIds = vtpassServiceIds[service] as Record<string, string>;
  const serviceId = serviceIds[normalized];
  if (!serviceId) {
    throw new HttpsError(
      "failed-precondition",
      "This service provider is not supported by VTpass.",
    );
  }
  return serviceId;
}

function pendingResult(): ProviderResult {
  return { status: "pending", reference: null, failureReason: null };
}

function transactionContent(body: unknown): Record<string, unknown> | null {
  if (!isRecord(body)) return null;
  const content = body.content;
  if (!isRecord(content)) return null;
  const transactions = content.transactions;
  return isRecord(transactions) ? transactions : null;
}

function providerResult(
  response: VtpassHttpResponse,
  service: VtpassService,
  request: ProviderRequest,
): ProviderResult {
  if (response.status >= 500 || !isRecord(response.body)) {
    return pendingResult();
  }
  const body = response.body;
  const code = text(body.code);
  if (!code) return pendingResult();

  const reference = text(transactionContent(body)?.transactionId) ??
    text(body.requestId) ??
    request.providerRequestId;
  if (code === "018") {
    return {
      status: "failed",
      reference,
      failureReason: "Service temporarily unavailable",
      failureCode: code,
    };
  }
  if (["016", "040", "091"].includes(code)) {
    return {
      status: "failed",
      reference,
      failureReason: "The provider confirmed this transaction failed.",
      failureCode: code,
    };
  }
  if (
    code !== "000" ||
    text(transactionContent(body)?.status)?.toLowerCase() !== "delivered"
  ) {
    return pendingResult();
  }

  const result: ProviderResult = {
    status: "success",
    reference,
    failureReason: null,
  };
  if (
    service === "electricity" &&
    request.details.meterType?.toLowerCase() === "prepaid"
  ) {
    const token = text(body.token) ??
      text(body.Token) ??
      text(body.mainToken) ??
      text(body.purchased_code);
    const units = text(body.units) ??
      text(body.Units) ??
      text(body.PurchasedUnits) ??
      text(body.mainTokenUnits);
    if (token) result.providerToken = token;
    if (units) result.providerUnits = units;
  }
  return result;
}

export class VtpassProvider implements ProviderAdapter {
  private readonly baseUrl: string;
  private readonly httpClient: VtpassHttpClient;

  constructor(private readonly config: VtpassProviderConfig) {
    this.baseUrl = validateBaseUrl(config.baseUrl);
    if (
      !config.apiKey.trim() ||
      !config.secretKey.trim() ||
      !config.publicKey.trim()
    ) {
      throw new HttpsError(
        "failed-precondition",
        "VTpass credentials are not configured.",
      );
    }
    this.httpClient = config.httpClient ?? new FetchVtpassHttpClient();
  }

  validatePurchaseRequest(request: ProviderRequest): void {
    resolveServiceId(request.service, request.catalogItem.network ?? "");
    if (!request.providerRequestId) {
      throw new HttpsError(
        "failed-precondition",
        "The VTpass request reference is missing.",
      );
    }
    if (request.service === "airtime" && !request.details.phone) {
      throw new HttpsError("invalid-argument", "A phone number is required.");
    }
    if (request.service === "data") {
      if (!request.details.phone || !request.catalogItem.planCode.trim()) {
        throw new HttpsError("invalid-argument", "The data plan is invalid.");
      }
    }
    if (
      request.service === "electricity" &&
      (!request.details.meterNumber || !request.details.meterType ||
        !request.details.phone)
    ) {
      throw new HttpsError(
        "invalid-argument",
        "The meter payment details are incomplete.",
      );
    }
    if (
      request.service === "tv" &&
      (!request.details.smartcardNumber || !request.details.phone ||
        !request.catalogItem.planCode.trim())
    ) {
      throw new HttpsError(
        "invalid-argument",
        "The TV subscription details are incomplete.",
      );
    }
  }

  purchaseAirtime(request: ProviderRequest): Promise<ProviderResult> {
    return this.purchase(request);
  }

  purchaseData(request: ProviderRequest): Promise<ProviderResult> {
    return this.purchase(request);
  }

  payBill(request: ProviderRequest): Promise<ProviderResult> {
    return this.purchase(request);
  }

  async checkStatus(request: ProviderRequest): Promise<ProviderResult> {
    if (!request.providerRequestId) return pendingResult();
    try {
      return await retryWithBackoff(
        async () => {
          const response = await this.post("requery", {
            request_id: request.providerRequestId!,
          });
          if (response.status >= 500) {
            throw new Error("VTpass requery returned a server error.");
          }
          return providerResult(response, request.service, request);
        },
        () => true,
        2,
      );
    } catch {
      return pendingResult();
    }
  }

  async getBalanceKobo(): Promise<number> {
    const url = this.url("balance");
    const response = await this.httpClient.request(url, {
      method: "GET",
      headers: {
        "api-key": this.config.apiKey,
        "public-key": this.config.publicKey,
      },
      signal: AbortSignal.timeout(20_000),
    });
    if (
      response.status < 200 ||
      response.status >= 300 ||
      !isRecord(response.body) ||
      response.body.code !== 1 ||
      !isRecord(response.body.contents) ||
      typeof response.body.contents.balance !== "number" ||
      !Number.isFinite(response.body.contents.balance) ||
      response.body.contents.balance < 0
    ) {
      throw new Error("VTpass balance response was invalid.");
    }
    const balanceKobo = Math.round(response.body.contents.balance * 100);
    if (!Number.isSafeInteger(balanceKobo)) {
      throw new Error("VTpass balance response exceeded safe currency bounds.");
    }
    return balanceKobo;
  }

  async verifyMeter(
    request: ProviderVerificationRequest,
  ): Promise<string | null> {
    if (!request.meterType) return null;
    const response = await this.post("merchant-verify", {
      billersCode: request.billersCode,
      serviceID: resolveServiceId("electricity", request.network),
      type: request.meterType.toLowerCase(),
    });
    return verifiedCustomerName(response);
  }

  async verifySmartcard(
    request: ProviderVerificationRequest,
  ): Promise<string | null> {
    const response = await this.post("merchant-verify", {
      billersCode: request.billersCode,
      serviceID: resolveServiceId("tv", request.network),
    });
    return verifiedCustomerName(response);
  }

  async getServiceVariations(
    service: VtpassService,
    network: string,
  ): Promise<VtpassServiceVariation[]> {
    const url = new URL(this.url("service-variations"));
    url.searchParams.set(
      "serviceID",
      resolveServiceId(service, network),
    );
    const response = await this.httpClient.request(url.toString(), {
      method: "GET",
      headers: {
        "api-key": this.config.apiKey,
        "public-key": this.config.publicKey,
      },
      signal: AbortSignal.timeout(20_000),
    });
    if (response.status >= 500 || !isRecord(response.body)) {
      throw new HttpsError(
        "unavailable",
        "VTpass service variations are temporarily unavailable.",
      );
    }
    const content = response.body.content;
    const description = text(response.body.response_description);
    if (
      description !== "000" ||
      !isRecord(content) ||
      !Array.isArray(content.variations)
    ) {
      throw new HttpsError(
        "unavailable",
        "VTpass service variations are temporarily unavailable.",
      );
    }
    return content.variations.flatMap((variation) => {
      if (!isRecord(variation)) return [];
      const variationCode = text(variation.variation_code);
      const name = text(variation.name);
      const amount = text(variation.variation_amount);
      return variationCode && name && amount
        ? [{ variationCode, name, amount }]
        : [];
    });
  }

  private async purchase(request: ProviderRequest): Promise<ProviderResult> {
    if (!request.providerRequestId) return pendingResult();
    this.validatePurchaseRequest(request);
    let payload: Record<string, string | number>;
    const serviceID = resolveServiceId(
      request.service,
      request.catalogItem.network ?? "",
    );
    const amount = request.amountKobo / 100;
    const common = {
      request_id: request.providerRequestId,
      serviceID,
      amount,
      phone: request.details.phone,
    };
    if (request.service === "airtime") {
      payload = common;
    } else if (request.service === "data") {
      payload = {
        ...common,
        billersCode: request.details.phone ?? "",
        variation_code: request.catalogItem.planCode,
      };
    } else if (request.service === "electricity") {
      payload = {
        ...common,
        billersCode: request.details.meterNumber ?? "",
        variation_code: request.details.meterType?.toLowerCase() ?? "",
      };
    } else {
      payload = {
        ...common,
        billersCode: request.details.smartcardNumber ?? "",
        variation_code: request.catalogItem.planCode,
        subscription_type: "change",
      };
    }
    try {
      const response = await this.post("pay", payload);
      return providerResult(response, request.service, request);
    } catch {
      return pendingResult();
    }
  }

  private async post(
    endpoint: string,
    payload: Record<string, string | number>,
  ): Promise<VtpassHttpResponse> {
    return this.httpClient.request(this.url(endpoint), {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "api-key": this.config.apiKey,
        "secret-key": this.config.secretKey,
      },
      body: JSON.stringify(payload),
      signal: AbortSignal.timeout(20_000),
    });
  }

  private url(endpoint: string): string {
    return new URL(endpoint, `${this.baseUrl}/`).toString();
  }
}

function verifiedCustomerName(response: VtpassHttpResponse): string | null {
  if (response.status >= 500 || !isRecord(response.body)) {
    throw new Error("VTpass verification response was unavailable.");
  }
  const code = text(response.body.code);
  if (code !== "000" && code !== "020") {
    if (["011", "012", "030"].includes(code ?? "")) return null;
    throw new Error("VTpass verification response was not recognized.");
  }
  const content = isRecord(response.body.content)
    ? response.body.content
    : null;
  if (content?.WrongBillersCode === true) return null;
  return text(content?.Customer_Name) ??
    text(response.body.CustomerName) ??
    text(response.body.Name) ??
    "Verified customer";
}

export function validateBaseUrl(value: string): string {
  let url: URL;
  try {
    url = new URL(value);
  } catch {
    throw new HttpsError(
      "failed-precondition",
      "VTpass base URL is invalid.",
    );
  }
  if (
    url.protocol !== "https:" ||
    !["vtpass.com", "sandbox.vtpass.com"].includes(url.hostname) ||
    url.pathname.replace(/\/+$/, "") !== "/api" ||
    url.username ||
    url.password ||
    url.search ||
    url.hash
  ) {
    throw new HttpsError(
      "failed-precondition",
      "VTpass base URL must be the official sandbox or live API URL.",
    );
  }
  return url.toString().replace(/\/+$/, "");
}
