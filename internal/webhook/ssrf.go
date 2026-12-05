package webhook

import (
	"context"
	"errors"
	"fmt"
	"net"
	"net/http"
	"net/netip"
	"net/url"
	"strings"
	"time"
)

var (
	// ErrBlockedAddress indicates a webhook target resolved to a disallowed
	// loopback, private, link-local, multicast, unspecified, or metadata IP.
	ErrBlockedAddress = errors.New("webhook target address is not allowed")

	// ErrDisallowedURL indicates a webhook URL failed scheme, syntax, or host
	// validation before any network connection is attempted.
	ErrDisallowedURL = errors.New("webhook URL must use http or https with a public host")
)

var disallowedPrefixes = []netip.Prefix{
	netip.MustParsePrefix("100.64.0.0/10"),   // CGNAT / cloud metadata (e.g. 100.100.100.200)
	netip.MustParsePrefix("192.0.0.0/24"),    // IETF protocol assignments
	netip.MustParsePrefix("192.0.2.0/24"),    // TEST-NET-1
	netip.MustParsePrefix("198.18.0.0/15"),   // Network interconnect device benchmark
	netip.MustParsePrefix("198.51.100.0/24"), // TEST-NET-2
	netip.MustParsePrefix("203.0.113.0/24"),  // TEST-NET-3
	netip.MustParsePrefix("240.0.0.0/4"),     // Reserved and broadcast (255.255.255.255)
	netip.MustParsePrefix("100::/64"),        // IPv6 discard-only
	netip.MustParsePrefix("2001:db8::/32"),   // IPv6 documentation
}

type ipLookupFunc func(ctx context.Context, host string) ([]net.IP, error)

func defaultLookupIPs(ctx context.Context, host string) ([]net.IP, error) {
	addrs, err := net.DefaultResolver.LookupIPAddr(ctx, host)
	if err != nil {
		return nil, err
	}
	ips := make([]net.IP, 0, len(addrs))
	for _, a := range addrs {
		if a.IP != nil {
			ips = append(ips, a.IP)
		}
	}
	return ips, nil
}

// IsDisallowedIP reports whether ip belongs to a non-public range that webhook
// requests are prohibited from reaching, including loopback, private networks,
// link-local and cloud metadata addresses, multicast, unspecified, and reserved
// ranges. IPv4-mapped IPv6 addresses are unmapped before evaluation.
func IsDisallowedIP(ip net.IP) bool {
	addr, ok := netip.AddrFromSlice(ip)
	if !ok {
		return true
	}
	addr = addr.Unmap()
	if !addr.IsValid() {
		return true
	}
	if addr.IsLoopback() ||
		addr.IsPrivate() ||
		addr.IsLinkLocalUnicast() ||
		addr.IsLinkLocalMulticast() ||
		addr.IsInterfaceLocalMulticast() ||
		addr.IsMulticast() ||
		addr.IsUnspecified() {
		return true
	}
	for _, prefix := range disallowedPrefixes {
		if prefix.Contains(addr) {
			return true
		}
	}
	return false
}

// ValidateEndpointURL validates a tenant webhook URL at configuration time. It
// enforces http/https schemes without embedded credentials, rejects local or
// cloud metadata hostnames, and resolves DNS to verify that every target IP is
// publicly routable.
func ValidateEndpointURL(ctx context.Context, rawURL string) error {
	return validateEndpointURLWithLookup(ctx, rawURL, defaultLookupIPs)
}

func validateEndpointURLWithLookup(ctx context.Context, rawURL string, lookup ipLookupFunc) error {
	trimmed := strings.TrimSpace(rawURL)
	if trimmed == "" || len(trimmed) > 2048 {
		return ErrDisallowedURL
	}
	parsed, err := url.Parse(trimmed)
	if err != nil {
		return ErrDisallowedURL
	}
	scheme := strings.ToLower(parsed.Scheme)
	if (scheme != "http" && scheme != "https") || parsed.User != nil {
		return ErrDisallowedURL
	}
	host := strings.TrimSpace(parsed.Hostname())
	if host == "" {
		return ErrDisallowedURL
	}
	if isDisallowedHostname(host) {
		return ErrBlockedAddress
	}
	if ip := net.ParseIP(host); ip != nil {
		if IsDisallowedIP(ip) {
			return ErrBlockedAddress
		}
		return nil
	}

	resolveCtx := ctx
	var cancel context.CancelFunc
	if _, hasDeadline := ctx.Deadline(); !hasDeadline {
		resolveCtx, cancel = context.WithTimeout(ctx, 5*time.Second)
		defer cancel()
	}
	ips, err := lookup(resolveCtx, host)
	if err != nil || len(ips) == 0 {
		return fmt.Errorf("%w: host resolution failed", ErrBlockedAddress)
	}
	for _, ip := range ips {
		if IsDisallowedIP(ip) {
			return ErrBlockedAddress
		}
	}
	return nil
}

func isDisallowedHostname(host string) bool {
	lower := strings.ToLower(strings.TrimSuffix(host, "."))
	if lower == "localhost" ||
		strings.HasSuffix(lower, ".localhost") ||
		lower == "metadata.google.internal" ||
		lower == "metadata.goog" ||
		strings.HasSuffix(lower, ".local") {
		return true
	}
	return false
}

// safeDialContext resolves the target host at dial time, rejects any disallowed
// IP address to mitigate DNS rebinding, and dials the verified IP directly.
func safeDialContext(dialer *net.Dialer, lookup ipLookupFunc) func(ctx context.Context, network, addr string) (net.Conn, error) {
	if dialer == nil {
		dialer = &net.Dialer{Timeout: 5 * time.Second, KeepAlive: 30 * time.Second}
	}
	if lookup == nil {
		lookup = defaultLookupIPs
	}
	return func(ctx context.Context, network, addr string) (net.Conn, error) {
		host, port, err := net.SplitHostPort(addr)
		if err != nil {
			return nil, fmt.Errorf("%w: invalid address", ErrBlockedAddress)
		}
		if isDisallowedHostname(host) {
			return nil, ErrBlockedAddress
		}
		var ips []net.IP
		if literal := net.ParseIP(host); literal != nil {
			ips = []net.IP{literal}
		} else {
			ips, err = lookup(ctx, host)
			if err != nil || len(ips) == 0 {
				return nil, fmt.Errorf("%w: resolve %s failed", ErrBlockedAddress, host)
			}
		}
		for _, ip := range ips {
			if IsDisallowedIP(ip) {
				return nil, fmt.Errorf("%w: %s", ErrBlockedAddress, ip.String())
			}
		}
		var lastErr error
		for _, ip := range ips {
			conn, dialErr := dialer.DialContext(ctx, network, net.JoinHostPort(ip.String(), port))
			if dialErr == nil {
				return conn, nil
			}
			lastErr = dialErr
		}
		return nil, lastErr
	}
}

// newSafeHTTPClient builds an HTTP client with dial-time SSRF protection and
// redirects disabled so 3xx responses cannot bounce into internal addresses.
func newSafeHTTPClient(timeout time.Duration) *http.Client {
	if timeout <= 0 {
		timeout = 10 * time.Second
	}
	dialer := &net.Dialer{
		Timeout:   5 * time.Second,
		KeepAlive: 30 * time.Second,
	}
	transport := &http.Transport{
		DialContext:           safeDialContext(dialer, defaultLookupIPs),
		ForceAttemptHTTP2:     true,
		MaxIdleConns:          64,
		MaxIdleConnsPerHost:   8,
		IdleConnTimeout:       60 * time.Second,
		TLSHandshakeTimeout:   5 * time.Second,
		ExpectContinueTimeout: 1 * time.Second,
	}
	return &http.Client{
		Timeout:   timeout,
		Transport: transport,
		CheckRedirect: func(*http.Request, []*http.Request) error {
			return http.ErrUseLastResponse
		},
	}
}
