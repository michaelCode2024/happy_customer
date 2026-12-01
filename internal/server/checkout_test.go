package server

import (
	"testing"
	"time"
)

// TestCheckoutCatalogDefaults verifies that the default self-service checkout catalog
// exposes Starter ($399/mo), Growth ($3,999/yr), and Enterprise ($9,999/yr) tiers aligned with KitSpry.
func TestCheckoutCatalogDefaults(t *testing.T) {
	a := &API{}
	catalog := a.checkoutCatalog()
	if len(catalog) != 3 {
		t.Fatalf("expected 3 catalog items, got %d", len(catalog))
	}
	wantPrice := map[string]string{
		"STARTER":    "399",
		"GROWTH":     "3999",
		"ENTERPRISE": "9999",
	}
	wantCycle := map[string]string{
		"STARTER":    "monthly",
		"GROWTH":     "annual",
		"ENTERPRISE": "annual",
	}
	for _, item := range catalog {
		if wantPrice[item.Plan] != item.PriceUSD {
			t.Errorf("plan %s price = %q, want %q", item.Plan, item.PriceUSD, wantPrice[item.Plan])
		}
		if wantCycle[item.Plan] != item.BillingCycle {
			t.Errorf("plan %s billingCycle = %q, want %q", item.Plan, item.BillingCycle, wantCycle[item.Plan])
		}
	}

	if m, total, err := calculateCheckoutAmount(catalog[0], 1); err != nil || m != 1 || total != 399 {
		t.Fatalf("starter 1m = (%d, %v, %v), want (1, 399, nil)", m, total, err)
	}
	if m, total, err := calculateCheckoutAmount(catalog[1], 1); err != nil || m != 12 || total != 3999 {
		t.Fatalf("growth annual normalization = (%d, %v, %v), want (12, 3999, nil)", m, total, err)
	}
	if m, total, err := calculateCheckoutAmount(catalog[2], 12); err != nil || m != 12 || total != 9999 {
		t.Fatalf("enterprise 1y = (%d, %v, %v), want (12, 9999, nil)", m, total, err)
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
