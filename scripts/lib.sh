#!/usr/bin/env bash

# shellcheck shell=bash

log() {
  printf '[%s] %s\n' "$(date +'%Y-%m-%dT%H:%M:%S%z')" "$*"
}

warn() {
  printf '[%s] WARN: %s\n' "$(date +'%Y-%m-%dT%H:%M:%S%z')" "$*" >&2
}

error() {
  printf '[%s] ERROR: %s\n' "$(date +'%Y-%m-%dT%H:%M:%S%z')" "$*" >&2
}

fatal() {
  error "$*"
  exit 1
}

require_cmd() {
  local cmd
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || fatal "missing required command: ${cmd}"
  done
}

require_env() {
  local v
  for v in "$@"; do
    [[ -n "${!v:-}" ]] || fatal "required env var is not set: ${v}"
  done
}

retry() {
  local max_attempts="${1:?max attempts required}"
  local sleep_seconds="${2:?sleep seconds required}"
  shift 2

  local attempt=1
  until "$@"; do
    if (( attempt >= max_attempts )); then
      return 1
    fi
    warn "command failed (attempt ${attempt}/${max_attempts}), retrying in ${sleep_seconds}s: $*"
    sleep "${sleep_seconds}"
    attempt=$((attempt + 1))
  done
}

project_exists() {
  local project_id="${1:?project id required}"
  gcloud projects describe "${project_id}" >/dev/null 2>&1
}

state_set() {
  local state_file="${1:?state file required}"
  local key="${2:?key required}"
  local value="${3:?value required}"

  mkdir -p "$(dirname "${state_file}")"
  touch "${state_file}"

  if grep -qE "^${key}=" "${state_file}"; then
    sed -i.bak "s#^${key}=.*#${key}=${value}#" "${state_file}"
    rm -f "${state_file}.bak"
  else
    printf '%s=%s\n' "${key}" "${value}" >>"${state_file}"
  fi
}

state_get() {
  local state_file="${1:?state file required}"
  local key="${2:?key required}"
  grep -E "^${key}=" "${state_file}" | tail -n1 | cut -d'=' -f2-
}

safe_gcloud_delete() {
  if "$@"; then
    return 0
  fi
  warn "ignored delete failure: $*"
  return 0
}

