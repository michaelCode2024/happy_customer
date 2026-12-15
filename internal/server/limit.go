package server

import (
	"net"
	"net/http"
	"strings"

	"github.com/tongyu/tongyu/internal/ratelimit"
)

// limit wraps a public handler with a per-IP token bucket. Callers are keyed
// strictly by their verified client IP so unauthenticated callers cannot bypass
// limits or flood memory with arbitrary header/query token strings.
func (a *API) limit(limiter *ratelimit.Limiter, next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if limiter == nil || limiter.Allow(rateKey(r)) {
			next(w, r)
			return
		}
		w.Header().Set("Retry-After", "60")
		failCode(w, 429, "RATE_LIMITED", "请求过于频繁，请稍后再试")
	}
}

// rateKey derives the rate-limit bucket key strictly from the client IP address.
// Unverified bearer tokens, query tokens, and marketplace API keys are excluded
// so callers cannot fabricate unbounded keys.
func rateKey(r *http.Request) string {
	return "ip:" + clientIP(r)
}

// clientIP extracts the client IP address for rate limiting. It prefers a valid
// CF-Connecting-IP header only when the direct peer (RemoteAddr) is a trusted
// loopback or private proxy, and otherwise falls back to the socket RemoteAddr,
// ignoring spoofable X-Forwarded-For and X-Real-IP headers.
func clientIP(r *http.Request) string {
	if r == nil {
		return ""
	}
	if isTrustedProxyRemoteAddr(r.RemoteAddr) {
		if cfIP := strings.TrimSpace(r.Header.Get("CF-Connecting-IP")); cfIP != "" {
			if ip := net.ParseIP(cfIP); ip != nil {
				return ip.String()
			}
		}
	}
	remote := strings.TrimSpace(r.RemoteAddr)
	host, _, err := net.SplitHostPort(remote)
	if err != nil {
		host = strings.Trim(remote, "[]")
	}
	if ip := net.ParseIP(strings.TrimSpace(host)); ip != nil {
		return ip.String()
	}
	return host
}
