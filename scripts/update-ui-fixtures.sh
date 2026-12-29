#!/usr/bin/env bash
# Copy the descriptor and exported screens from one ikigai-ui commit.
set -euo pipefail
if [[ $# != 1 || ! $1 =~ ^[0-9a-f]{40}$ ]]; then
  echo "Usage: $0 FULL_COMMIT_SHA" >&2
  exit 2
fi
commit=$1
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
base="https://raw.githubusercontent.com/ikigai-rs/ikigai-ui/$commit"
curl -fsSL "$base/assets/target/emacs.json" -o "$tmp/emacs.json"
gh api "repos/ikigai-rs/ikigai-ui/contents/demo/model/emacs?ref=$commit" --jq '.[] | select(.type == "file" and (.name | endswith(".json"))) | .name' > "$tmp/names"
test -s "$tmp/names"
mkdir "$tmp/screens"
while IFS= read -r name; do
  curl -fsSL "$base/demo/model/emacs/$name" -o "$tmp/screens/$name"
done < "$tmp/names"
rm -rf "$root/test/fixtures/ui/screens"
mv "$tmp/screens" "$root/test/fixtures/ui/screens"
mv "$tmp/emacs.json" "$root/test/fixtures/ui/emacs.json"
printf '%s\n' "$commit" > "$root/test/fixtures/ui/UPSTREAM_COMMIT"
