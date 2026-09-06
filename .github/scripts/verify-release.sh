#!/usr/bin/env bash

set -euo pipefail

: "${GH_TOKEN:?GH_TOKEN is required}"
: "${REPOSITORY:?REPOSITORY is required}"
: "${BEFORE_SHA:?BEFORE_SHA is required}"
: "${AFTER_SHA:?AFTER_SHA is required}"
: "${BRANCH:?BRANCH is required}"

if [[ "$BRANCH" != "main" ]]; then
  echo "Unsupported target branch: $BRANCH" >&2
  exit 1
fi

version_value() {
  gh api --method GET \
    -H 'Accept: application/vnd.github+json' \
    "/repos/$REPOSITORY/contents/pubspec.yaml" \
    -f "ref=$1" \
    --jq '.content' |
    tr -d '\n' |
    base64 --decode |
    sed -nE 's/^version:[[:space:]]*([^[:space:]#]+).*$/\1/p' |
    head -n 1
}

pull_requests="$(gh api \
  -H 'Accept: application/vnd.github+json' \
  "/repos/$REPOSITORY/commits/$AFTER_SHA/pulls")"
matching_pr="$(jq -c \
  --arg branch "$BRANCH" \
  --arg sha "$AFTER_SHA" \
  '[.[] | select(
    .merged_at != null and
    .base.ref == $branch and
    .merge_commit_sha == $sha
  )] | first // empty' <<< "$pull_requests")"

if [[ -z "$matching_pr" ]]; then
  echo "Build rejected: $AFTER_SHA was not created by merging a pull request into $BRANCH." >&2
  exit 1
fi

previous_version="$(version_value "$BEFORE_SHA")"
current_version="$(version_value "$AFTER_SHA")"
previous_code="${previous_version##*+}"
current_code="${current_version##*+}"
current_name="${current_version%%+*}"

if [[ ! "$previous_code" =~ ^[0-9]+$ || ! "$current_code" =~ ^[0-9]+$ ]]; then
  echo "Invalid version in pubspec.yaml. Expected version: x.y.z+versionCode." >&2
  exit 1
fi

if [[ ! "$current_name" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "Play releases require versionName x.y.z, got $current_name." >&2
  exit 1
fi

if (( current_code <= previous_code )); then
  echo "Build rejected: versionCode $current_code must be greater than the previous main versionCode $previous_code." >&2
  exit 1
fi

echo "Accepted Play release: $previous_code -> $current_code"
