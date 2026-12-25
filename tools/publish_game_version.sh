#!/usr/bin/env bash
# Publish a patch increment only for the successfully tested main revision.
set -euo pipefail

tested_sha="${1:?Expected the tested commit SHA}"
if [[ "$(git rev-parse HEAD)" != "$tested_sha" ]]; then
  echo "The checkout does not match the tested commit." >&2
  exit 1
fi

git fetch --no-tags origin refs/heads/main
if [[ "$(git rev-parse FETCH_HEAD)" != "$tested_sha" ]]; then
  echo "Skipping version increment: main has moved since this revision was tested."
  exit 0
fi

# Do not publish other edits if this script is invoked outside a fresh checkout.
git diff --quiet
git diff --cached --quiet

version=$(python3 tools/game_version.py)
git -c user.name='github-actions[bot]' \
    -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
    commit --only project.godot -m "Bump game version to $version [skip ci]"
# Fast-forward only; a concurrent update must never be overwritten.
git push origin HEAD:refs/heads/main
