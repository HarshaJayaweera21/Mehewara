#!/usr/bin/env bash
# Stores Mehewara's secrets in SSM Parameter Store (SecureString) once.
# Existing parameters are skipped; use --overwrite NAME to replace one.
# Usage: infra/scripts/put-secrets.sh [--overwrite NAME]
set -euo pipefail
# Git Bash on Windows rewrites "/mehewara/..." into a Windows path for aws.exe; turn that off.
export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL="*"

REGION="${AWS_REGION:-ap-south-1}"
PREFIX="/mehewara"
OVERWRITE="${2:-}"
[[ "${1:-}" == "--overwrite" && -z "$OVERWRITE" ]] && { echo "usage: $0 --overwrite NAME" >&2; exit 1; }
# Restored DB snapshots keep the password they were created with; changing it would lock the app out.
[[ "$OVERWRITE" == "db-password" ]] && { echo "refusing to overwrite db-password" >&2; exit 1; }

exists() { aws ssm get-parameter --region "$REGION" --name "$PREFIX/$1" >/dev/null 2>&1; }

put() { # name value
  aws ssm put-parameter --region "$REGION" --name "$PREFIX/$1" --type SecureString \
    --value "$2" --overwrite >/dev/null
  echo "stored $PREFIX/$1"
}

rand() { openssl rand -base64 96 | tr -dc 'A-Za-z0-9' | head -c "$1"; }

want() { [[ "$OVERWRITE" == "$1" ]] || ! exists "$1"; }

ask() { # name prompt [default]
  local v
  read -r -s -p "$2: " v; echo
  [[ -z "$v" && -n "${3:-}" ]] && v="$3"
  [[ -z "$v" ]] && { echo "$1 cannot be empty" >&2; exit 1; }
  put "$1" "$v"
}

want db-password         && put db-password "$(rand 32)"
want jwt-key             && put jwt-key "$(rand 64)"
want internal-ai-api-key && put internal-ai-api-key "$(rand 48)"

want gemini-api-key        && ask gemini-api-key "Gemini API key (Enter to skip for now)" PLACEHOLDER
want google-client-id      && ask google-client-id "Google OAuth client ID (Enter to skip: Google sign-in stays off)" PLACEHOLDER
want cloudinary-cloud-name && ask cloudinary-cloud-name "Cloudinary cloud name"
want cloudinary-api-key    && ask cloudinary-api-key "Cloudinary API key"
want cloudinary-api-secret && ask cloudinary-api-secret "Cloudinary API secret"

echo "done"
