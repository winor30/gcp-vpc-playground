package main

import (
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
)

func TestGetenvDefault(t *testing.T) {
	t.Setenv("TEST_ENV_VALUE", "configured")
	if got := getenvDefault("TEST_ENV_VALUE", "fallback"); got != "configured" {
		t.Fatalf("getenvDefault() got %q, want %q", got, "configured")
	}

	_ = os.Unsetenv("MISSING_ENV_VALUE")
	if got := getenvDefault("MISSING_ENV_VALUE", "fallback"); got != "fallback" {
		t.Fatalf("getenvDefault() got %q, want %q", got, "fallback")
	}
}

func TestRootHandler(t *testing.T) {
	h := newHandler(appConfig{serviceName: "svc-a", peerURL: "https://peer.example"})
	req := httptest.NewRequest(http.MethodGet, "/", nil)
	rr := httptest.NewRecorder()

	h.ServeHTTP(rr, req)

	if rr.Code != http.StatusOK {
		t.Fatalf("status got %d, want %d", rr.Code, http.StatusOK)
	}

	body := rr.Body.String()
	if !strings.Contains(body, `"service":"svc-a"`) {
		t.Fatalf("response body missing service name: %s", body)
	}
	if !strings.Contains(body, `"peer_url":"https://peer.example"`) {
		t.Fatalf("response body missing peer URL: %s", body)
	}
}

func TestCallPeerHandlerWithoutPeerURL(t *testing.T) {
	h := newHandler(appConfig{serviceName: "svc-a", peerURL: ""})
	req := httptest.NewRequest(http.MethodGet, "/call-peer", nil)
	rr := httptest.NewRecorder()

	h.ServeHTTP(rr, req)

	if rr.Code != http.StatusBadRequest {
		t.Fatalf("status got %d, want %d", rr.Code, http.StatusBadRequest)
	}
}

func TestCallPeerHandlerSuccess(t *testing.T) {
	peerServer := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusCreated)
		_, _ = w.Write([]byte("peer-ok"))
	}))
	t.Cleanup(peerServer.Close)

	h := newHandler(appConfig{serviceName: "svc-a", peerURL: peerServer.URL})
	req := httptest.NewRequest(http.MethodGet, "/call-peer", nil)
	rr := httptest.NewRecorder()

	h.ServeHTTP(rr, req)

	if rr.Code != http.StatusOK {
		t.Fatalf("status got %d, want %d", rr.Code, http.StatusOK)
	}

	body := rr.Body.String()
	if !strings.Contains(body, `"peer_status":201`) {
		t.Fatalf("response body missing peer status: %s", body)
	}
	if !strings.Contains(body, "peer-ok") {
		t.Fatalf("response body missing peer payload: %s", body)
	}
}
