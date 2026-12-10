#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

PS4='+ ${BASH_SOURCE##*/}:${LINENO}: '
set -x

OWNER="mikethi"
REPO="husky-ufs-workbench"
FULL="$OWNER/$REPO"
DESCRIPTION="Pixel 8 Pro Husky / Tensor G3 UFS integration workbench, scripts, audits, tests and evidence."
LOG="$HOME/create-husky-ufs-workbench-$(date -u +%Y%m%dT%H%M%SZ).txt"

exec > >(tee -a "$LOG") 2>&1

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

echo "=================================================="
echo "CREATE PUBLIC GITHUB REPOSITORY"
echo "=================================================="
echo "Repository: $FULL"
echo "Visibility: PUBLIC"
echo "Contents: EMPTY"
echo "No source uploads or commits in this operation."

command -v gh >/dev/null 2>&1 ||
    fail "GitHub CLI (gh) is not installed."

command -v git >/dev/null 2>&1 ||
    fail "Git is not installed."

echo
echo "=== VERIFY GITHUB AUTHENTICATION ==="
gh auth status ||
    fail "GitHub CLI is not authenticated."

ACCOUNT="$(gh api user --jq '.login')"
echo "Authenticated account: $ACCOUNT"

[[ "$ACCOUNT" == "$OWNER" ]] ||
    fail "Expected account $OWNER, authenticated as $ACCOUNT."

echo
echo "=== CHECK WHETHER REPOSITORY ALREADY EXISTS ==="
if gh repo view "$FULL" >/dev/null 2>&1; then
    echo "Repository already exists:"
    gh repo view "$FULL" \
        --json nameWithOwner,url,visibility,isPrivate \
        --jq '"\(.nameWithOwner) | \(.visibility) | \(.url)"'
    fail "Refusing to overwrite or modify an existing repository."
fi

echo
echo "=== CREATE EMPTY PUBLIC REPOSITORY ==="
gh repo create "$FULL" \
    --public \
    --description "$DESCRIPTION"

echo
echo "=== VERIFY CREATED REPOSITORY ==="
gh repo view "$FULL" \
    --json nameWithOwner,url,visibility,isPrivate \
    --jq '"Name: \(.nameWithOwner)\nURL: \(.url)\nVisibility: \(.visibility)\nPrivate: \(.isPrivate)"'

IS_PRIVATE="$(gh repo view "$FULL" --json isPrivate --jq '.isPrivate')"
[[ "$IS_PRIVATE" == "false" ]] ||
    fail "Repository was not verified as public."

echo
echo "=================================================="
echo "REPOSITORY CREATED AND VERIFIED"
echo "=================================================="
echo "URL: https://github.com/$FULL"
echo "Log: $LOG"
echo "No files uploaded."
echo "No workbench content committed."
