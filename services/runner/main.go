package main

import (
	"context"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"strings"
	"time"
)

type appConfig struct {
	serviceName string
	peerURL     string
}

func main() {
	cfg := appConfig{
		serviceName: getenvDefault("SERVICE_NAME", "unnamed-service"),
		peerURL:     strings.TrimSpace(os.Getenv("PEER_URL")),
	}

	port := getenvDefault("PORT", "8080")
	addr := ":" + port
	log.Printf("starting %s on %s", cfg.serviceName, addr)
	if err := http.ListenAndServe(addr, newHandler(cfg)); err != nil {
		log.Fatalf("server stopped: %v", err)
	}
}

func newHandler(cfg appConfig) http.Handler {
	mux := http.NewServeMux()

	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		_, _ = fmt.Fprintf(
			w,
			`{"service":"%s","path":"%s","method":"%s","peer_url":"%s"}`+"\n",
			cfg.serviceName,
			r.URL.Path,
			r.Method,
			cfg.peerURL,
		)
	})

	mux.HandleFunc("/healthz", func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("ok\n"))
	})

	mux.HandleFunc("/call-peer", func(w http.ResponseWriter, r *http.Request) {
		if cfg.peerURL == "" {
			http.Error(w, "PEER_URL is empty", http.StatusBadRequest)
			return
		}

		statusCode, body, err := callPeer(r.Context(), cfg.peerURL)
		if err != nil {
			http.Error(w, fmt.Sprintf("peer request failed: %v", err), http.StatusBadGateway)
			return
		}

		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusOK)
		_, _ = fmt.Fprintf(
			w,
			`{"caller":"%s","peer_url":"%s","peer_status":%d,"peer_body":%q}`+"\n",
			cfg.serviceName,
			cfg.peerURL,
			statusCode,
			body,
		)
	})

	return mux
}

func callPeer(ctx context.Context, peerURL string) (int, string, error) {
	ctx, cancel := context.WithTimeout(ctx, 10*time.Second)
	defer cancel()

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, peerURL, nil)
	if err != nil {
		return 0, "", fmt.Errorf("failed to build request: %w", err)
	}

	client := &http.Client{Timeout: 10 * time.Second}
	resp, err := client.Do(req)
	if err != nil {
		return 0, "", err
	}
	defer func() {
		_ = resp.Body.Close()
	}()

	body, err := io.ReadAll(io.LimitReader(resp.Body, 4096))
	if err != nil {
		return 0, "", fmt.Errorf("failed to read peer response: %w", err)
	}

	return resp.StatusCode, string(body), nil
}

func getenvDefault(name, fallback string) string {
	if value := strings.TrimSpace(os.Getenv(name)); value != "" {
		return value
	}
	return fallback
}
