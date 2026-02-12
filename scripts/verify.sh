#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "${ROOT_DIR}/scripts/lib.sh"

require_cmd curl grep

STATE_FILE="${STATE_FILE:-${ROOT_DIR}/artifacts/state.env}"

usage() {
  cat <<'USAGE'
Usage: scripts/verify.sh [--state-file <path>]

Options:
  --state-file <path>  Path to state.env (default: artifacts/state.env)
USAGE
}

while (($# > 0)); do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --state-file)
      shift
      [[ -n "${1:-}" ]] || fatal "--state-file requires a value"
      STATE_FILE="$1"
      ;;
    *)
      fatal "unknown argument: $1"
      ;;
  esac
  shift
done

[[ -f "${STATE_FILE}" ]] || fatal "state file not found: ${STATE_FILE}"

# shellcheck disable=SC1090
source "${STATE_FILE}"

require_env REGION SVCA_LB_IP SVCB_LB_IP SVCA_SERVICE_NAME SVCB_SERVICE_NAME

fetch_or_fail() {
  local url="${1:?url required}"
  local label="${2:?label required}"

  local response
  response="$(curl -fsS --max-time 30 "${url}")" || fatal "request failed: ${label} (${url})"
  printf '%s' "${response}"
}

assert_contains() {
  local text="${1:?text required}"
  local pattern="${2:?pattern required}"
  local label="${3:?label required}"

  if ! grep -q "${pattern}" <<<"${text}"; then
    fatal "assertion failed for ${label}: pattern '${pattern}' not found in '${text}'"
  fi
}

wait_http_ready() {
  local url="${1:?url required}"
  local label="${2:?label required}"

  retry 30 10 curl -fsS --max-time 10 "${url}" >/dev/null
  log "ready: ${label} (${url})"
}

main() {
  local svca_root="http://${SVCA_LB_IP}/"
  local svcb_root="http://${SVCB_LB_IP}/"
  local svca_call_peer="http://${SVCA_LB_IP}/call-peer"
  local svcb_call_peer="http://${SVCB_LB_IP}/call-peer"

  wait_http_ready "${svca_root}" "Service A external LB"
  wait_http_ready "${svcb_root}" "Service B external LB"

  local a_root_resp b_root_resp a_peer_resp b_peer_resp
  a_root_resp="$(fetch_or_fail "${svca_root}" "Service A root")"
  b_root_resp="$(fetch_or_fail "${svcb_root}" "Service B root")"
  a_peer_resp="$(fetch_or_fail "${svca_call_peer}" "Service A call-peer")"
  b_peer_resp="$(fetch_or_fail "${svcb_call_peer}" "Service B call-peer")"

  assert_contains "${a_root_resp}" "\"service\":\"${SVCA_SERVICE_NAME}\"" "A root service name"
  assert_contains "${b_root_resp}" "\"service\":\"${SVCB_SERVICE_NAME}\"" "B root service name"
  assert_contains "${a_peer_resp}" "\"peer_status\":200" "A -> B peer status"
  assert_contains "${b_peer_resp}" "\"peer_status\":200" "B -> A peer status"

  log "verification succeeded"
  printf 'Service A root: %s\n' "${a_root_resp}"
  printf 'Service B root: %s\n' "${b_root_resp}"
  printf 'Service A call-peer: %s\n' "${a_peer_resp}"
  printf 'Service B call-peer: %s\n' "${b_peer_resp}"
}

main "$@"
