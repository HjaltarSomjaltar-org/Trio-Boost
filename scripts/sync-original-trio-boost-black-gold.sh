#!/usr/bin/env bash
# Synchronize ONLY a staging branch. Never push to the daily branch or
# publish a TestFlight build. The maintained upstream mirror is fast-forward only.
set -euo pipefail

case "${1:---check}" in
  --check) APPLY=false ;;
  --push) APPLY=true ;;
  *) echo "Usage: bash scripts/sync-original-trio-boost-black-gold.sh [--check|--push]"; exit 2 ;;
esac
[ "$#" -le 1 ] || exit 2
[ -z "$(git status --porcelain)" ] || { echo "Working tree is not clean."; exit 1; }
case "$(git remote get-url origin)" in
  https://github.com/HjaltarSomjaltar-org/Trio-Boost|https://github.com/HjaltarSomjaltar-org/Trio-Boost.git|git@github.com:HjaltarSomjaltar-org/Trio-Boost|git@github.com:HjaltarSomjaltar-org/Trio-Boost.git) ;;
  *) echo "Unexpected origin; exiting."; exit 1 ;;
esac
[ "$(git branch --show-current)" = "original-trio-boost-black-gold-sync" ] || {
  echo "Switch to original-trio-boost-black-gold-sync first."; exit 1;
}

git fetch --no-tags origin \
  refs/heads/original-trio-boost-black-gold:refs/remotes/origin/original-trio-boost-black-gold \
  refs/heads/original-trio-boost-black-gold-sync:refs/remotes/origin/original-trio-boost-black-gold-sync \
  refs/heads/boost-in-trio-upstream:refs/remotes/origin/boost-in-trio-upstream
git merge --ff-only origin/original-trio-boost-black-gold-sync
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/original-trio-boost-black-gold-sync)" ] || {
  echo "Local staging branch has unpushed commits. Review them instead of running this script."; exit 1;
}
git fetch --no-tags https://github.com/Diabettech/Trio.git refs/heads/boost-in-trio
upstream=$(git rev-parse FETCH_HEAD)
mirror=$(git rev-parse origin/boost-in-trio-upstream)
theme=$(git rev-parse origin/original-trio-boost-black-gold)
before=$(git rev-parse HEAD)

git merge-base --is-ancestor "$mirror" "$upstream" || {
  echo "Upstream history diverged from the clean mirror; manual review required."; exit 1;
}

echo "Theme: $theme"
echo "Staging: $before"
echo "Diabettech upstream: $upstream"
echo "Upstream commits not already in staging:"
git log --oneline "$before..$upstream"
if [ "$APPLY" = false ]; then
  echo "Check only. Use --push to prepare and publish staging (not the theme or daily branch)."
  exit 0
fi

if ! git merge-base --is-ancestor "$theme" HEAD; then
  if ! git merge --no-ff --no-edit "$theme"; then
    git merge --abort || true
    echo "Theme/staging merge conflict. Neither remote branch was updated."
    exit 1
  fi
fi

if ! git merge-base --is-ancestor "$upstream" HEAD; then
  if ! git merge --no-ff --no-commit "$upstream"; then
    git merge --abort || true
    echo "Upstream merge conflict. Neither remote branch was updated. Resolve manually on staging."
    exit 1
  fi
  # Infrastructure changes deserve separate owner review; do not silently
  # merge changes into workflows, signing, or the sync script itself.
  protected=$(git diff --cached --name-only -- .github/workflows .github/actions fastlane Config.xcconfig Trio.xcodeproj/project.pbxproj scripts/sync-original-trio-boost-black-gold.sh)
  if [ -n "$protected" ]; then
    printf 'Protected paths require review:\n%s\n' "$protected"
    git merge --abort
    exit 1
  fi
  if ! git diff --cached --check; then
    git merge --abort
    echo "Invalid staged diff. No remote branches were updated."
    exit 1
  fi
  git commit -m "Sync Trio Boost Black Gold staging with Diabettech boost-in-trio"
fi

git diff --check "$before" HEAD
# Both pushes are fast-forward only and atomic. Fail if a concurrent update or
# a workflow permission issue prevents either ref from being accepted.
if [ "$(git rev-parse HEAD)" != "$before" ] || [ "$upstream" != "$mirror" ]; then
  git push --atomic origin HEAD:refs/heads/original-trio-boost-black-gold-sync "$upstream:refs/heads/boost-in-trio-upstream"
  echo "Staging synchronized. Review the diff and validate before proposing promotion to original-trio-boost-black-gold."
else
  echo "Staging and mirror are already synchronized."
fi
echo "No TestFlight upload or change to the original-trio-boost-black-gold theme or boost-in-trio daily branch."
