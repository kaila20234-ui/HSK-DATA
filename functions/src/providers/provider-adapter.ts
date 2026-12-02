export type ProviderResultStatus = "success" | "failed" | "pending";

export interface ProviderRequest {
  transactionId: string;
  providerRequestId: string | null;
  service: "airtime" | "data" | "electricity" | "tv";
  amountKobo: number;
  details: Record<string, string>;
  catalogItem: {
    id: string;
    network: string | null;
    planCode: string;
    name: string;
  };
}

export interface ProviderResult {
  status: ProviderResultStatus;
  reference: string | null;
  failureReason: string | null;
  failureCode?: string;
  providerToken?: string;
  providerUnits?: string;
}

export interface ProviderVerificationRequest {
  network: string;
  billersCode: string;
  meterType?: "Prepaid" | "Postpaid";
}

export interface ProviderAdapter {
  validatePurchaseRequest(request: ProviderRequest): void;
  purchaseAirtime(request: ProviderRequest): Promise<ProviderResult>;
  purchaseData(request: ProviderRequest): Promise<ProviderResult>;
  payBill(request: ProviderRequest): Promise<ProviderResult>;
  checkStatus(request: ProviderRequest): Promise<ProviderResult>;
  verifyMeter(request: ProviderVerificationRequest): Promise<string | null>;
  verifySmartcard(request: ProviderVerificationRequest): Promise<string | null>;
}
