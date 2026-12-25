#!/bin/sh
# Fetch the Diabettech branch and advance a clean mirror only; prepare a LOCAL
# review merge without touching the owner's daily-use boost-in-trio branch.
set -eu
[ -z "$(git status --porcelain)" ] || { echo "Working tree is not clean."; exit 1; }
case "$(git remote get-url origin)" in
  https://github.com/HjaltarSomjaltar-org/Trio-Boost|https://github.com/HjaltarSomjaltar-org/Trio-Boost.git|git@github.com:HjaltarSomjaltar-org/Trio-Boost|git@github.com:HjaltarSomjaltar-org/Trio-Boost.git) ;;
  *) echo "Unexpected origin; exiting."; exit 1 ;;
esac
git fetch origin refs/heads/liquid-fire-v15:refs/remotes/origin/liquid-fire-v15 refs/heads/boost-in-trio-upstream:refs/remotes/origin/boost-in-trio-upstream
git fetch https://github.com/Diabettech/Trio.git refs/heads/boost-in-trio
upstream=$(git rev-parse FETCH_HEAD)
mirror=$(git rev-parse origin/boost-in-trio-upstream)
git merge-base --is-ancestor "$mirror" "$upstream" || { echo "Diabettech history changed; never force push. Review manually."; exit 1; }
if [ "$mirror" != "$upstream" ]; then
  git push origin "$upstream:refs/heads/boost-in-trio-upstream"
fi
if git merge-base --is-ancestor "$upstream" origin/liquid-fire-v15; then
  echo "Liquid Fire V15 already contains this Diabettech commit."
  exit 0
fi
review="liquid-fire-v15-sync-review-$(git rev-parse --short "$upstream")"
if git show-ref --verify --quiet "refs/heads/$review"; then
  echo "Local review branch already exists: $review"; exit 1
fi
git switch -c "$review" origin/liquid-fire-v15
if git merge --no-ff --no-commit "$upstream"; then
  echo "Local merge prepared. Review the diff, run simulator and functional tests. No theme branch push or TestFlight upload was performed."
else
  echo "Conflicts require developer review. No theme branch push or TestFlight upload was performed."
  exit 1
fi
