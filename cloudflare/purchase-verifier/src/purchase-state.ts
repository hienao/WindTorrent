export type VerificationState = "active" | "inactive" | "unknown";

export interface VerificationResult {
  state: VerificationState;
  reason: string;
}

interface ProductLineItem {
  productId?: string;
}

export interface GoogleProductPurchaseV2 {
  purchaseStateContext?: {
    purchaseState?: string;
  };
  productLineItem?: ProductLineItem[];
}

export function evaluatePurchase(
  purchase: GoogleProductPurchaseV2,
  expectedProductId: string,
): VerificationResult {
  const purchaseState = purchase.purchaseStateContext?.purchaseState;

  if (purchaseState === "PURCHASED") {
    const hasExpectedProduct = purchase.productLineItem?.some(
      (lineItem) => lineItem.productId === expectedProductId,
    );
    return hasExpectedProduct
      ? { state: "active", reason: "purchased" }
      : { state: "inactive", reason: "product_mismatch" };
  }

  if (purchaseState === "CANCELLED") {
    return { state: "inactive", reason: "cancelled" };
  }

  if (purchaseState === "PENDING") {
    return { state: "inactive", reason: "pending" };
  }

  return { state: "unknown", reason: "unknown_purchase_state" };
}
