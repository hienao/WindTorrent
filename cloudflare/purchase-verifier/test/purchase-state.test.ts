import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { evaluatePurchase } from "../src/purchase-state.ts";

describe("evaluatePurchase", () => {
  it("keeps entitlement while Google reports PURCHASED", () => {
    assert.deepEqual(
      evaluatePurchase(
        {
          purchaseStateContext: { purchaseState: "PURCHASED" },
          productLineItem: [{ productId: "remove_ads" }],
        },
        "remove_ads",
      ),
      { state: "active", reason: "purchased" },
    );
  });

  it("rejects a token for another product", () => {
    assert.deepEqual(
      evaluatePurchase(
        {
          purchaseStateContext: { purchaseState: "PURCHASED" },
          productLineItem: [{ productId: "another_product" }],
        },
        "remove_ads",
      ),
      { state: "inactive", reason: "product_mismatch" },
    );
  });

  it("removes entitlement after cancellation or revocation", () => {
    assert.deepEqual(
      evaluatePurchase(
        { purchaseStateContext: { purchaseState: "CANCELLED" } },
        "remove_ads",
      ),
      { state: "inactive", reason: "cancelled" },
    );
  });

  it("does not grant entitlement for a pending purchase", () => {
    assert.deepEqual(
      evaluatePurchase(
        { purchaseStateContext: { purchaseState: "PENDING" } },
        "remove_ads",
      ),
      { state: "inactive", reason: "pending" },
    );
  });

  it("does not guess when Google returns an unknown state", () => {
    assert.deepEqual(
      evaluatePurchase(
        { purchaseStateContext: { purchaseState: "UNSPECIFIED" } },
        "remove_ads",
      ),
      { state: "unknown", reason: "unknown_purchase_state" },
    );
  });
});
