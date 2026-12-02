import type {
  ProviderAdapter,
  ProviderRequest,
  ProviderResult,
} from "./provider-adapter.js";

export class MockProvider implements ProviderAdapter {
  validatePurchaseRequest(): void {}

  async purchaseAirtime(request: ProviderRequest): Promise<ProviderResult> {
    return this.process(request);
  }

  async purchaseData(request: ProviderRequest): Promise<ProviderResult> {
    return this.process(request);
  }

  async payBill(request: ProviderRequest): Promise<ProviderResult> {
    return this.process(request);
  }

  async checkStatus(request: ProviderRequest): Promise<ProviderResult> {
    return this.process(request);
  }

  async verifyMeter(): Promise<string | null> {
    return "Emulator Meter Customer";
  }

  async verifySmartcard(): Promise<string | null> {
    return "Emulator TV Customer";
  }

  private process(request: ProviderRequest): ProviderResult {
    const destination =
      request.details.phone ??
      request.details.meterNumber ??
      request.details.smartcardNumber ??
      "";
    if (destination.endsWith("0000")) {
      return {
        status: "failed",
        reference: `mock-failed-${request.transactionId}`,
        failureReason: "The mock provider declined this test destination.",
      };
    }
    if (destination.endsWith("9999")) {
      return { status: "pending", reference: null, failureReason: null };
    }
    return {
      status: "success",
      reference: `mock-${request.service}-${request.transactionId}`,
      failureReason: null,
    };
  }
}
