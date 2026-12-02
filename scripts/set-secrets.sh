#!/usr/bin/env bash
set +x
set -euo pipefail

usage() {
  printf 'Usage: %s --project PROJECT_ID\n' "$0" >&2
  exit 2
}

project=""
while (($#)); do
  case "$1" in
    --project)
      (($# >= 2)) || usage
      project="$2"
      shift 2
      ;;
    *)
      usage
      ;;
  esac
done

[[ "$project" =~ ^[a-z][a-z0-9-]{4,28}[a-z0-9]$ ]] || usage
command -v firebase >/dev/null 2>&1 || {
  printf 'Firebase CLI is not installed or is not on PATH.\n' >&2
  exit 1
}

secret_names=(
  PAYSTACK_SECRET_KEY
  PAYSTACK_WEBHOOK_SIGNING_SECRET
  VTPASS_API_KEY
  VTPASS_SECRET_KEY
  VTPASS_PUBLIC_KEY
  ADMIN_OTP_HASH_SECRET
  ADMIN_SMTP_HOST
  ADMIN_SMTP_PORT
  ADMIN_SMTP_USER
  ADMIN_SMTP_PASSWORD
  ADMIN_SMTP_FROM
)

for name in "${secret_names[@]}"; do
  value=""
  read -r -s -p "Enter ${name} (blank generates OTP secret): " value
  printf '\n' >&2
  if [[ "$name" == "ADMIN_OTP_HASH_SECRET" && -z "$value" ]]; then
    value="$(openssl rand -base64 48)"
  fi
  if [[ -z "$value" ]]; then
    printf '%s cannot be blank.\n' "$name" >&2
    exit 1
  fi
  if ! printf '%s' "$value" |
    firebase functions:secrets:set "$name" --data-file - --project "$project" \
      >/dev/null 2>&1; then
    unset value
    printf 'Firebase CLI could not set %s.\n' "$name" >&2
    exit 1
  fi
  unset value
  printf 'Set %s.\n' "$name"
done
