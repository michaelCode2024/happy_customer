package server

import (
	"testing"
	"time"
)

// TestCheckoutCatalogDefaults verifies that the default self-service checkout catalog
// exposes Starter, Growth, and Enterprise tiers with expected baseline USD pricing.
func TestCheckoutCatalogDefaults(t *testing.T) {
	a := &API{}
	catalog := a.checkoutCatalog()
	if len(catalog) != 3 {
		t.Fatalf("expected 3 catalog items, got %d", len(catalog))
	}
	want := map[string]string{
		"STARTER":    "19",
		"GROWTH":     "49",
		"ENTERPRISE": "129",
	}
	for _, item := range catalog {
		if want[item.Plan] != item.PriceUSD {
			t.Errorf("plan %s price = %q, want %q", item.Plan, item.PriceUSD, want[item.Plan])
		}
	}
}

// TestMergeCheckoutOrders verifies that checkout.created and checkout.paid audit rows
// are deduplicated by merchant order number, preserve amount and txHash, and sort newest first.
func TestMergeCheckoutOrders(t *testing.T) {
	t0 := time.Date(2026, 12, 1, 8, 0, 0, 0, time.UTC)
	t1 := t0.Add(3 * time.Minute)
	t2 := t0.Add(10 * time.Minute)

	rows := []checkoutAuditRow{
		{
			Action:    "checkout.created",
			Detail:    []byte(`{"orderNo":"PK-2","mchOrderNo":"TY_ENTERPRISE_12M_abc_2","plan":"ENTERPRISE","months":12,"amountUsd":"1315.8"}`),
			CreatedAt: t2,
		},
		{
			Action:    "checkout.paid",
			Detail:    []byte(`{"orderNo":"PK-1","mchOrderNo":"TY_GROWTH_1M_abc_1","plan":"GROWTH","months":1,"txHash":"0xdeadbeef"}`),
			CreatedAt: t1,
		},
		{
			Action:    "checkout.created",
			Detail:    []byte(`{"orderNo":"PK-1","mchOrderNo":"TY_GROWTH_1M_abc_1","plan":"GROWTH","months":1,"amountUsd":"49"}`),
			CreatedAt: t0,
		},
	}

	orders := mergeCheckoutOrders(rows, 20)
	if len(orders) != 2 {
		t.Fatalf("expected 2 merged orders, got %d", len(orders))
	}
	if orders[0].MchOrderNo != "TY_ENTERPRISE_12M_abc_2" || orders[0].Status != "PENDING" || orders[0].AmountUSD != "1315.8" {
		t.Fatalf("unexpected first order: %+v", orders[0])
	}
	if orders[1].MchOrderNo != "TY_GROWTH_1M_abc_1" || orders[1].Status != "PAID" || orders[1].AmountUSD != "49" || orders[1].TxHash != "0xdeadbeef" || orders[1].PaidAt == nil {
		t.Fatalf("unexpected second order: %+v", orders[1])
	}
}
