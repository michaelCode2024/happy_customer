package checkout

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"sort"
	"strconv"
	"strings"
	"time"
)

// Config configures integration with your self-hosted NexaVault / VaultPay multi-chain checkout.
type Config struct {
	BaseURL         string
	MerchantKey     string
	MerchantSecret  string
	ProSourceURL    string
	StarterPriceUSD string
	GrowthPriceUSD  string
	EntPriceUSD     string
}

// Client speaks the exact NexaVault Merchant Gateway protocol (HMAC-SHA256 sorted key=value).
type Client struct {
	cfg  Config
	http *http.Client
}

func NewClient(cfg Config) *Client {
	cfg.BaseURL = strings.TrimRight(strings.TrimSpace(cfg.BaseURL), "/")
	return &Client{
		cfg:  cfg,
		http: &http.Client{Timeout: 15 * time.Second},
	}
}

func (c *Client) Enabled() bool {
	return c != nil && c.cfg.BaseURL != "" && c.cfg.MerchantKey != "" && c.cfg.MerchantSecret != ""
}

func (c *Client) Config() Config {
	return c.cfg
}

// CreateOrderInput carries the parameters required to create a NexaVault deposit order.
type CreateOrderInput struct {
	MchOrderNo string
	UserID     string
	ChainKey   string // tron | arb | bsc | base | polygon | solana | eth (default: tron)
	Coin       string // USDT (default) | USDC
	AmountUSD  string
	Title      string
	NotifyURL  string
	ReturnURL  string
	Lang       string // "zh" or "en"
}

// CreatedOrder represents the order fields returned by NexaVault deposit creation.
type CreatedOrder struct {
	OrderNo        string `json:"orderNo"`
	MchOrderNo     string `json:"mchOrderNo"`
	CheckoutURL    string `json:"checkoutUrl"`
	PayAddress     string `json:"payAddress"`
	DeepLink       string `json:"deepLink"`
	QRContent      string `json:"qrContent"`
	ChainKey       string `json:"chainKey"`
	Coin           string `json:"coin"`
	Amount         string `json:"amount"`
	ExpectedAmount string `json:"expectedAmount"`
	ActualAmount   string `json:"actualAmount"`
	Status         string `json:"status"`
}

// UnmarshalJSON parses both "expectedAmount" and "amount" from the gateway payload
// so collision-free decimal amounts returned by SpaceIAX are never lost.
func (o *CreatedOrder) UnmarshalJSON(data []byte) error {
	type alias CreatedOrder
	var raw struct {
		alias
		AmountRaw         json.RawMessage `json:"amount"`
		ExpectedAmountRaw json.RawMessage `json:"expectedAmount"`
	}
	if err := json.Unmarshal(data, &raw); err != nil {
		return err
	}
	*o = CreatedOrder(raw.alias)
	expected := decodeAmountToken(raw.ExpectedAmountRaw)
	amount := decodeAmountToken(raw.AmountRaw)
	if expected != "" {
		o.ExpectedAmount = expected
		o.Amount = expected
	} else if amount != "" {
		o.Amount = amount
		o.ExpectedAmount = amount
	}
	return nil
}

// decodeAmountToken extracts a trimmed string representation from either a JSON string or number token.
func decodeAmountToken(tok json.RawMessage) string {
	trimmed := bytes.TrimSpace(tok)
	if len(trimmed) == 0 || bytes.Equal(trimmed, []byte("null")) {
		return ""
	}
	var s string
	if err := json.Unmarshal(trimmed, &s); err == nil {
		return strings.TrimSpace(s)
	}
	var num json.Number
	if err := json.Unmarshal(trimmed, &num); err == nil {
		return strings.TrimSpace(num.String())
	}
	return ""
}

// NormalizeChainKey maps raw chain identifiers to one of the 7 unified keys, defaulting to "tron".
func NormalizeChainKey(raw string) string {
	switch strings.ToLower(strings.TrimSpace(raw)) {
	case "tron", "trc20", "trc-20":
		return "tron"
	case "arb", "arbitrum", "arbitrum one":
		return "arb"
	case "bsc", "bep20", "bep-20":
		return "bsc"
	case "base":
		return "base"
	case "polygon", "matic":
		return "polygon"
	case "solana", "sol", "spl":
		return "solana"
	case "eth", "erc20", "erc-20", "ethereum":
		return "eth"
	default:
		return "tron"
	}
}

// NormalizeCoin normalizes settlement stablecoin selection to USDT (default) or USDC.
func NormalizeCoin(raw string) string {
	if strings.EqualFold(strings.TrimSpace(raw), "USDC") {
		return "USDC"
	}
	return "USDT"
}

// CreateDeposit creates an order on NexaVault Merchant Gateway (`/api/v1/merchant/deposit/create`).
func (c *Client) CreateDeposit(ctx context.Context, in CreateOrderInput) (CreatedOrder, error) {
	if !c.Enabled() {
		return CreatedOrder{}, errors.New("checkout gateway is not configured")
	}

	timestamp := strconv.FormatInt(time.Now().UnixMilli(), 10)
	nonceBytes := make([]byte, 8)
	_, _ = rand.Read(nonceBytes)
	nonce := hex.EncodeToString(nonceBytes)

	chainKey := NormalizeChainKey(in.ChainKey)
	coin := NormalizeCoin(in.Coin)
	bodyMap := map[string]any{
		"mchOrderNo":       in.MchOrderNo,
		"userId":           in.UserID,
		"chainKey":         chainKey,
		"coin":             coin,
		"amount":           in.AmountUSD,
		"title":            in.Title,
		"allowChainSwitch": true,
	}
	if strings.TrimSpace(in.NotifyURL) != "" {
		bodyMap["notifyUrl"] = strings.TrimSpace(in.NotifyURL)
	}
	if strings.TrimSpace(in.ReturnURL) != "" {
		bodyMap["returnUrl"] = strings.TrimSpace(in.ReturnURL)
	}

	signStr := BuildSignString(bodyMap, timestamp, nonce)
	signature := Sign(signStr, c.cfg.MerchantSecret)

	rawBody, err := json.Marshal(bodyMap)
	if err != nil {
		return CreatedOrder{}, err
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.cfg.BaseURL+"/api/v1/merchant/deposit/create", bytes.NewReader(rawBody))
	if err != nil {
		return CreatedOrder{}, err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("X-Merchant-Key", c.cfg.MerchantKey)
	req.Header.Set("X-Timestamp", timestamp)
	req.Header.Set("X-Nonce", nonce)
	req.Header.Set("X-Signature", signature)

	resp, err := c.http.Do(req)
	if err != nil {
		return CreatedOrder{}, err
	}
	defer resp.Body.Close()

	respBytes, err := io.ReadAll(io.LimitReader(resp.Body, 2<<20))
	if err != nil {
		return CreatedOrder{}, err
	}
	if resp.StatusCode >= 300 {
		return CreatedOrder{}, fmt.Errorf("checkout HTTP %d: %s", resp.StatusCode, string(respBytes))
	}

	var envelope struct {
		Code int          `json:"code"`
		Msg  string       `json:"msg"`
		Data CreatedOrder `json:"data"`
	}
	if err := json.Unmarshal(respBytes, &envelope); err != nil {
		return CreatedOrder{}, err
	}
	if envelope.Code != 0 {
		return CreatedOrder{}, fmt.Errorf("checkout error: %s", envelope.Msg)
	}
	if envelope.Data.CheckoutURL == "" && envelope.Data.OrderNo != "" {
		envelope.Data.CheckoutURL = c.cfg.BaseURL + "/checkout/" + envelope.Data.OrderNo
	}
	if lang := normalizeNexaVaultLang(in.Lang); lang != "" {
		sep := "?"
		if strings.Contains(envelope.Data.CheckoutURL, "?") {
			sep = "&"
		}
		envelope.Data.CheckoutURL += sep + "lang=" + lang
	}
	return envelope.Data, nil
}

// QueriedOrder represents the latest order state returned by NexaVault deposit query API.
type QueriedOrder struct {
	OrderNo        string `json:"orderNo"`
	MchOrderNo     string `json:"mchOrderNo"`
	Status         string `json:"status"`
	ChainKey       string `json:"chainKey"`
	Coin           string `json:"coin"`
	ExpectedAmount string `json:"expectedAmount"`
	ActualAmount   string `json:"actualAmount"`
	TxHash         string `json:"txHash"`
}

// QueryDeposit queries the latest order status from NexaVault Merchant Gateway (`/api/v1/merchant/deposit/query`).
func (c *Client) QueryDeposit(ctx context.Context, mchOrderNo string) (QueriedOrder, error) {
	if !c.Enabled() {
		return QueriedOrder{}, errors.New("checkout gateway is not configured")
	}
	cleanNo := strings.TrimSpace(mchOrderNo)
	if cleanNo == "" {
		return QueriedOrder{}, errors.New("mchOrderNo is required")
	}

	timestamp := strconv.FormatInt(time.Now().UnixMilli(), 10)
	nonceBytes := make([]byte, 8)
	_, _ = rand.Read(nonceBytes)
	nonce := hex.EncodeToString(nonceBytes)

	signStr := BuildSignString(map[string]any{"mchOrderNo": cleanNo}, timestamp, nonce)
	signature := Sign(signStr, c.cfg.MerchantSecret)

	target := c.cfg.BaseURL + "/api/v1/merchant/deposit/query?mchOrderNo=" + url.QueryEscape(cleanNo)
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, target, nil)
	if err != nil {
		return QueriedOrder{}, err
	}
	req.Header.Set("Accept", "application/json")
	req.Header.Set("X-Merchant-Key", c.cfg.MerchantKey)
	req.Header.Set("X-Timestamp", timestamp)
	req.Header.Set("X-Nonce", nonce)
	req.Header.Set("X-Signature", signature)

	resp, err := c.http.Do(req)
	if err != nil {
		return QueriedOrder{}, err
	}
	defer resp.Body.Close()

	respBytes, err := io.ReadAll(io.LimitReader(resp.Body, 2<<20))
	if err != nil {
		return QueriedOrder{}, err
	}
	if resp.StatusCode >= 300 {
		return QueriedOrder{}, fmt.Errorf("checkout query HTTP %d: %s", resp.StatusCode, string(respBytes))
	}

	var envelope struct {
		Code int          `json:"code"`
		Msg  string       `json:"msg"`
		Data QueriedOrder `json:"data"`
	}
	if err := json.Unmarshal(respBytes, &envelope); err != nil {
		return QueriedOrder{}, err
	}
	if envelope.Code != 0 {
		return QueriedOrder{}, fmt.Errorf("checkout query error: %s", envelope.Msg)
	}
	return envelope.Data, nil
}

// VerifyWebhook verifies a DEPOSIT_CONFIRMED webhook payload signed by NexaVault,
// enforcing HMAC-SHA256 signature integrity and a ±5 minute replay window on timestamp.
func (c *Client) VerifyWebhook(payload map[string]any) bool {
	if c == nil || strings.TrimSpace(c.cfg.MerchantSecret) == "" {
		return false
	}
	tsRaw := strings.TrimSpace(stringifyValue(payload["timestamp"]))
	tsMs, err := strconv.ParseInt(tsRaw, 10, 64)
	if err != nil || tsMs <= 0 {
		return false
	}
	diff := time.Now().UnixMilli() - tsMs
	if diff < 0 {
		diff = -diff
	}
	if diff > 5*60*1000 {
		return false
	}
	signVal, _ := payload["sign"].(string)
	if signVal == "" {
		signVal, _ = payload["signature"].(string)
	}
	signVal = strings.ToLower(strings.TrimSpace(signVal))
	if len(signVal) != 64 {
		return false
	}
	signStr := BuildSignString(payload, "", "")
	expected := Sign(signStr, c.cfg.MerchantSecret)
	return subtle.ConstantTimeCompare([]byte(expected), []byte(signVal)) == 1
}

// BuildSignString matches NexaVault MerchantSignUtil.buildSignString byte-for-byte:
// ASCII-sorted non-empty keys (excluding sign/signature), formatted as k=v&...&timestamp=...&nonce=...
func BuildSignString(params map[string]any, timestamp, nonce string) string {
	keys := make([]string, 0, len(params))
	for k, v := range params {
		if k == "sign" || k == "signature" || v == nil {
			continue
		}
		strVal := stringifyValue(v)
		if strings.TrimSpace(strVal) == "" {
			continue
		}
		keys = append(keys, k)
	}
	sort.Strings(keys)

	pairs := make([]string, 0, len(keys)+2)
	for _, k := range keys {
		pairs = append(pairs, k+"="+stringifyValue(params[k]))
	}
	if strings.TrimSpace(timestamp) != "" {
		pairs = append(pairs, "timestamp="+strings.TrimSpace(timestamp))
	}
	if strings.TrimSpace(nonce) != "" {
		pairs = append(pairs, "nonce="+strings.TrimSpace(nonce))
	}
	return strings.Join(pairs, "&")
}

func stringifyValue(v any) string {
	switch val := v.(type) {
	case string:
		return val
	case bool:
		if val {
			return "true"
		}
		return "false"
	case float64:
		if val == float64(int64(val)) {
			return strconv.FormatInt(int64(val), 10)
		}
		return strconv.FormatFloat(val, 'f', -1, 64)
	case int:
		return strconv.Itoa(val)
	case int64:
		return strconv.FormatInt(val, 10)
	case json.Number:
		return val.String()
	default:
		raw, err := json.Marshal(val)
		if err != nil {
			return fmt.Sprint(val)
		}
		return string(raw)
	}
}

func Sign(payloadString, secret string) string {
	mac := hmac.New(sha256.New, []byte(secret))
	mac.Write([]byte(payloadString))
	return hex.EncodeToString(mac.Sum(nil))
}

// normalizeNexaVaultLang 归一化跳转星汇收银台的语种参数，支持 6 种国际语言透传。
func normalizeNexaVaultLang(raw string) string {
	s := strings.ToLower(strings.TrimSpace(raw))
	switch {
	case s == "":
		return ""
	case strings.HasPrefix(s, "zh") || s == "cn":
		return "zh"
	case strings.HasPrefix(s, "en") || s == "us":
		return "en"
	case strings.HasPrefix(s, "es"):
		return "es"
	case strings.HasPrefix(s, "ja") || s == "jp":
		return "ja"
	case strings.HasPrefix(s, "ko") || s == "kr":
		return "ko"
	case strings.HasPrefix(s, "pt") || s == "br":
		return "pt"
	default:
		return ""
	}
}
