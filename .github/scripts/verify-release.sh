#!/usr/bin/env bash

set -euo pipefail

: "${GH_TOKEN:?GH_TOKEN is required}"
: "${REPOSITORY:?REPOSITORY is required}"
: "${BEFORE_SHA:?BEFORE_SHA is required}"
: "${AFTER_SHA:?AFTER_SHA is required}"
: "${BRANCH:?BRANCH is required}"
: "${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"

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
merged_pr_number="$(jq -r '.number' <<< "$matching_pr")"

previous_version="$(version_value "$BEFORE_SHA")"
current_version="$(version_value "$AFTER_SHA")"
previous_code="${previous_version##*+}"
current_code="${current_version##*+}"
current_name="${current_version%%+*}"

if [[ ! "$previous_code" =~ ^[0-9]+$ || ! "$current_code" =~ ^[0-9]+$ ]]; then
  echo "Invalid version in pubspec.yaml. Expected version: x.y.z+versionCode." >&2
  exit 1
fi

required_floor="$previous_code"
if [[ "$BRANCH" == "beta" ]]; then
  release_track="beta"
  if [[ ! "$current_name" =~ ^[0-9]+\.[0-9]+\.[0-9]+-beta\.[0-9]+$ ]]; then
    echo "Beta builds require versionName x.y.z-beta.n, got $current_name." >&2
    exit 1
  fi

  main_version="$(version_value main)"
  main_code="${main_version##*+}"
  if [[ ! "$main_code" =~ ^[0-9]+$ ]]; then
    echo "Invalid versionCode on main: $main_version." >&2
    exit 1
  fi
  if (( main_code > required_floor )); then
    required_floor="$main_code"
  fi
elif [[ "$BRANCH" == "main" ]]; then
  release_track="stable"
  if [[ ! "$current_name" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Stable builds require versionName x.y.z, got $current_name." >&2
    exit 1
  fi

  beta_version="$(version_value beta)"
  beta_code="${beta_version##*+}"
  if [[ ! "$beta_code" =~ ^[0-9]+$ ]]; then
    echo "Invalid versionCode on beta: $beta_version." >&2
    exit 1
  fi
  if (( beta_code > required_floor )); then
    required_floor="$beta_code"
  fi
else
  echo "Unsupported target branch: $BRANCH" >&2
  exit 1
fi

if (( current_code <= required_floor )); then
  echo "Build rejected: versionCode $current_code must be greater than the channel floor $required_floor." >&2
  exit 1
fi

if [[ "$release_track" == "stable" ]]; then
  artifact_name="WindTorrent-play-stable-${current_name}"
  release_tag="v${current_name}"
else
  artifact_name="WindTorrent-github-beta-${current_name}-${current_code}"
  release_tag="v${current_name}+${current_code}"
fi

{
  echo "release_track=$release_track"
  echo "source_branch=$BRANCH"
  echo "version_code=$current_code"
  echo "version_name=$current_name"
  echo "artifact_name=$artifact_name"
  echo "release_tag=$release_tag"
  echo "merged_pr_number=$merged_pr_number"
} >> "$GITHUB_OUTPUT"

echo "Accepted $release_track build: floor $required_floor -> $current_code"
