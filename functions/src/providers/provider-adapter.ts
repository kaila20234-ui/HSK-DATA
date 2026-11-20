export type ProviderResultStatus = "success" | "failed" | "pending";

export interface ProviderRequest {
  transactionId: string;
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
}

export interface ProviderAdapter {
  purchaseAirtime(request: ProviderRequest): Promise<ProviderResult>;
  purchaseData(request: ProviderRequest): Promise<ProviderResult>;
  payBill(request: ProviderRequest): Promise<ProviderResult>;
  checkStatus(request: ProviderRequest): Promise<ProviderResult>;
}
