#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "${ROOT_DIR}/scripts/lib.sh"

require_cmd gcloud

STATE_FILE="${STATE_FILE:-${ROOT_DIR}/artifacts/state.env}"

usage() {
  cat <<'USAGE'
Usage: scripts/cleanup.sh [--state-file <path>]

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

require_env REGION SVCA_PROJECT_ID SVCB_PROJECT_ID SVCA_SERVICE_NAME SVCB_SERVICE_NAME

safe_delete_lb_stack() {
  local project_id="${1:?project id required}"
  local lb_prefix="${2:?lb prefix required}"

  local neg_name="${lb_prefix}-neg"
  local backend_name="${lb_prefix}-backend"
  local urlmap_name="${lb_prefix}-urlmap"
  local proxy_name="${lb_prefix}-proxy"
  local fwd_name="${lb_prefix}-fwd"
  local ip_name="${lb_prefix}-ip"

  log "deleting external LB stack in ${project_id} (${lb_prefix})"

  safe_gcloud_delete gcloud compute forwarding-rules delete "${fwd_name}" \
    --project="${project_id}" --global --quiet

  safe_gcloud_delete gcloud compute target-http-proxies delete "${proxy_name}" \
    --project="${project_id}" --global --quiet

  safe_gcloud_delete gcloud compute url-maps delete "${urlmap_name}" \
    --project="${project_id}" --global --quiet

  safe_gcloud_delete gcloud compute backend-services delete "${backend_name}" \
    --project="${project_id}" --global --quiet

  safe_gcloud_delete gcloud compute network-endpoint-groups delete "${neg_name}" \
    --project="${project_id}" --region="${REGION}" --quiet

  safe_gcloud_delete gcloud compute addresses delete "${ip_name}" \
    --project="${project_id}" --global --quiet
}

safe_delete_cloud_run() {
  local project_id="${1:?project id required}"
  local service_name="${2:?service name required}"

  log "deleting Cloud Run service ${service_name} in ${project_id}"
  safe_gcloud_delete gcloud run services delete "${service_name}" \
    --project="${project_id}" \
    --region="${REGION}" \
    --quiet
}

safe_delete_runtime_sa() {
  local sa_email="${1:?service account email required}"

  log "deleting runtime service account ${sa_email}"
  safe_gcloud_delete gcloud iam service-accounts delete "${sa_email}" --quiet
}

main() {
  safe_delete_lb_stack "${SVCA_PROJECT_ID}" "${SVCA_SERVICE_NAME}"
  safe_delete_lb_stack "${SVCB_PROJECT_ID}" "${SVCB_SERVICE_NAME}"

  safe_delete_cloud_run "${SVCA_PROJECT_ID}" "${SVCA_SERVICE_NAME}"
  safe_delete_cloud_run "${SVCB_PROJECT_ID}" "${SVCB_SERVICE_NAME}"

  if [[ -n "${SVCA_RUNTIME_SA_EMAIL:-}" ]]; then
    safe_delete_runtime_sa "${SVCA_RUNTIME_SA_EMAIL}"
  fi
  if [[ -n "${SVCB_RUNTIME_SA_EMAIL:-}" ]]; then
    safe_delete_runtime_sa "${SVCB_RUNTIME_SA_EMAIL}"
  fi

  log "cleanup completed (projects and enabled APIs were intentionally preserved)"
}

main "$@"
