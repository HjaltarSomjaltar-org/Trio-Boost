# Obsidian Nova upstream sync

- Daily-use branch `boost-in-trio`: untouched.
- Theme branch `obsidian-nova`: remains unchanged during upstream synchronization.
- Staging branch `obsidian-nova-sync`: inherits Obsidian Nova and receives candidate updates.
- Clean mirror `boost-in-trio-upstream`: fast-forward only from `Diabettech/Trio:boost-in-trio`.

The workflow runs when the staging branch is pushed. It checks out the latest staging
head even when an existing run is repeated. If the Run workflow button is unavailable
because the workflow is not part of the repository's default branch, use the initial
run's **Re-run all jobs** button (or the CLI procedure below).
The default branch's workflow files are intentionally not changed.

From an existing clone, with a clean working tree and GitHub credentials:
```sh
git fetch origin
git switch obsidian-nova-sync || git switch --track origin/obsidian-nova-sync
git pull --ff-only origin obsidian-nova-sync
bash scripts/sync-obsidian-nova.sh --check
bash scripts/sync-obsidian-nova.sh --push
```

The script fast-forwards the staging checkout to the latest published staging commit,
merges newer Obsidian Nova theme commits and the actual Diabettech branch, then pushes
only staging and the clean mirror, atomically and without forcing. Conflicts or upstream
workflow/signing changes stop the automated sync without pushing. If a local execution
fails after preparing a local merge, inspect `git status` and the local commits before
retrying; never force push. A workflow log provides the same diagnostic.

After a successful sync, review
https://github.com/HjaltarSomjaltar-org/Trio-Boost/compare/obsidian-nova...obsidian-nova-sync
and have a developer validate the merged application in simulator/test environments
before merging the staging changes into the theme. The workflow never publishes to
TestFlight and never changes the three existing theme/daily branches. This is a
medical software test branch sharing the daily application identity.
