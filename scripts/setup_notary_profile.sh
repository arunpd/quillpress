#!/usr/bin/env bash
set -euo pipefail

# One-time setup to store your Apple Notary Service credentials securely in macOS Keychain.
# Usage:
#   ./scripts/setup_notary_profile.sh <apple-id-email> <team-id> <app-specific-password>
#
# Get your Team ID at https://developer.apple.com/account (Membership details -> Team ID)
# Create an App-Specific Password at https://account.apple.com -> Sign-In and Security -> App-Specific Passwords

APPLE_ID="${1:-}"
TEAM_ID="${2:-}"
APP_PASSWORD="${3:-}"
PROFILE_NAME="${NOTARY_PROFILE:-QuillPressNotary}"

if [[ -z "$APPLE_ID" || -z "$TEAM_ID" || -z "$APP_PASSWORD" ]]; then
  echo "Usage: $0 <apple-id-email> <team-id> <app-specific-password>"
  exit 1
fi

xcrun notarytool store-credentials "$PROFILE_NAME" \
  --apple-id "$APPLE_ID" \
  --team-id "$TEAM_ID" \
  --password "$APP_PASSWORD"

echo "Saved Apple Notary Keychain profile '${PROFILE_NAME}'."
echo "Now run: ./scripts/build_app_bundle.sh pro && ./scripts/build_app_bundle.sh core"
