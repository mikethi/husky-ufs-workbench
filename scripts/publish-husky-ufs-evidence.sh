#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

WORKSPACE="$HOME/husky-ufs-online-20261210T081133Z"
PUB="$HOME/husky-ufs-workbench-publication"
BRANCH="workbench/initial-public-release"
EXPECTED_REMOTE="mikethi/husky-ufs-workbench"
UTC="$(date -u +%Y%m%dT%H%M%SZ)"
REPORT="$WORKSPACE/publication-$UTC.txt"

cd "$WORKSPACE"
mkdir -p evidence scripts

exec > >(tee -a "$REPORT") 2>&1
PS4='+ ${BASH_SOURCE##*/}:${LINENO}: '
set -x

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

echo "HUSKY UFS WORKBENCH PUBLICATION"
echo "UTC: $UTC"
echo "WORKSPACE: $WORKSPACE"
echo "DESTINATION: $EXPECTED_REMOTE"
echo "BRANCH: $BRANCH"
echo "REPORT: $REPORT"

[[ -d "$WORKSPACE/evidence" ]] || fail "Evidence directory missing"
[[ -d "$WORKSPACE/scripts" ]] || fail "Scripts directory missing"
[[ -d "$PUB/.git" ]] || fail "Publication repository not found: $PUB"

git -C "$PUB" rev-parse --is-inside-work-tree
REMOTE_URL="$(git -C "$PUB" remote get-url origin)"
echo "ORIGIN: $REMOTE_URL"

case "$REMOTE_URL" in
    https://github.com/mikethi/husky-ufs-workbench|\
    https://github.com/mikethi/husky-ufs-workbench.git|\
    git@github.com:mikethi/husky-ufs-workbench|\
    git@github.com:mikethi/husky-ufs-workbench.git|\
    ssh://git@github.com/mikethi/husky-ufs-workbench|\
    ssh://git@github.com/mikethi/husky-ufs-workbench.git)
        ;;
    *)
        fail "Unexpected origin. No publication performed."
        ;;
esac

CURRENT_BRANCH="$(git -C "$PUB" branch --show-current)"
[[ "$CURRENT_BRANCH" == "$BRANCH" ]] ||
    fail "Publication checkout is on '$CURRENT_BRANCH', expected '$BRANCH'"

[[ -z "$(git -C "$PUB" status --porcelain)" ]] ||
    fail "Publication checkout has existing dirty changes. Preserve and inspect them first."

git -C "$PUB" fetch origin "$BRANCH"

git -C "$PUB" rev-parse --verify "origin/$BRANCH" >/dev/null ||
    fail "Remote branch does not exist"

git -C "$PUB" merge-base --is-ancestor "origin/$BRANCH" HEAD ||
    fail "Local branch is behind or diverged from GitHub. No reset or force-push attempted."

echo "===== SOURCE INVENTORY ====="
find evidence scripts -type f -printf '%P %s bytes\n' | sort

echo "===== SYMLINK CHECK ====="
if find evidence scripts -type l -print -quit | grep -q .; then
    fail "Symlinks found in publication scope. Review before publishing."
fi

echo "===== CREDENTIAL MARKER SCAN ====="
CRED_RE='-----BEGIN (RSA|OPENSSH|EC|DSA|PGP) PRIVATE KEY-----|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16}|Bearer[[:space:]]+[A-Za-z0-9._~+/-]{20,}'

if grep -RIlE \
    --exclude="$(basename "$0")" \
    -- "$CRED_RE" evidence scripts; then
    fail "Possible credential marker found. Review locally; nothing pushed."
else
    GREP_STATUS=$?
    [[ "$GREP_STATUS" -eq 1 ]] ||
        fail "Credential scan encountered an error."
fi

echo "===== COPY INTO PUBLICATION TREE ====="
mkdir -p "$PUB/evidence" "$PUB/scripts"
cp -a evidence/. "$PUB/evidence/"
cp -a scripts/. "$PUB/scripts/"

echo "===== DESTINATION CREDENTIAL SCAN ====="
if grep -RIlE \
    --exclude="$(basename "$0")" \
    -- "$CRED_RE" "$PUB/evidence" "$PUB/scripts"; then
    fail "Credential marker found in publication tree. Nothing pushed."
else
    GREP_STATUS=$?
    [[ "$GREP_STATUS" -eq 1 ]] ||
        fail "Destination credential scan encountered an error."
fi

echo "===== CHECK IGNORE RULES ====="
while IFS= read -r -d '' FILE; do
    REL="${FILE#"$PUB"/}"
    if git -C "$PUB" check-ignore -q -- "$REL"; then
        fail "Destination file is ignored by Git: $REL"
    fi
done < <(find "$PUB/evidence" "$PUB/scripts" -type f -print0)

echo "===== STAGE ONLY EVIDENCE AND SCRIPTS ====="
git -C "$PUB" add -A -- evidence scripts
git -C "$PUB" diff --cached --check
git -C "$PUB" diff --cached --stat
git -C "$PUB" status --short

if git -C "$PUB" diff --cached --quiet; then
    echo "No new evidence or script changes to commit."
    exit 0
fi

echo "===== COMMIT ====="
git -C "$PUB" commit -m "Add Husky UFS investigation evidence and scripts"

LOCAL_HEAD="$(git -C "$PUB" rev-parse HEAD)"
echo "LOCAL COMMIT: $LOCAL_HEAD"

echo "===== PUSH TO AUTHORIZED BRANCH ====="
git -C "$PUB" push origin "$BRANCH"

echo "===== VERIFY GITHUB BRANCH ====="
REMOTE_HEAD="$(
    git -C "$PUB" ls-remote origin "refs/heads/$BRANCH" |
    awk 'NR == 1 {print $1}'
)"

echo "REMOTE COMMIT: $REMOTE_HEAD"
[[ -n "$REMOTE_HEAD" ]] || fail "Could not verify remote branch"
[[ "$REMOTE_HEAD" == "$LOCAL_HEAD" ]] ||
    fail "Remote HEAD does not match local commit"

git -C "$PUB" status --short
echo "PUBLICATION VERIFIED"
echo "REPOSITORY: https://github.com/$EXPECTED_REMOTE"
echo "BRANCH: $BRANCH"
echo "COMMIT: $LOCAL_HEAD"
echo "REPORT: $REPORT"
echo "SANDBOX BINARY WAS NOT INCLUDED."
