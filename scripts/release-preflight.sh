#!/usr/bin/env bash
# Read-only candidate validation; no credentials, network, or npm operations.
set -euo pipefail

fail() {
  printf 'Release preflight: %s\n' "$1" >&2
  exit 1
}

approval() {
  [[ "$GITHUB_REPOSITORY" == "0xbuffdev/assay" ]] || fail repository
  [[ "$GITHUB_REF" == "refs/heads/main" ]] || fail branch
  [[ "$RUN_ID" =~ ^[1-9][0-9]*$ ]] || fail run-id
  [[ "$APPROVED_RUN_ID" == "$RUN_ID" ]] || fail approved-run-id
  [[ "$APPROVED_SHA" =~ ^[a-f0-9]{40}$ && "$APPROVED_SHA" == "$GITHUB_SHA" ]] || fail approved-sha
  [[ "$APPROVED_DIGEST" =~ ^[a-f0-9]{64}$ ]] || fail approved-digest
}

archive_files() {
  printf '%s\n' CHANGELOG.md COPYRIGHT.md LICENSE README.md \
    dist/index.d.ts dist/index.js dist/index.js.map package.json
}

approval
case "$1" in
  approval)
    [[ "$#" == 1 ]] || fail arguments
    ;;
  run)
    [[ "$#" == 3 ]] || fail arguments
    [[ "$2" == "$GITHUB_SHA" ]] || fail stale-main
    jq -e --arg sha "$GITHUB_SHA" --arg repo "$GITHUB_REPOSITORY" --arg id "$RUN_ID" '
      (.id | tostring) == $id and
      .head_sha == $sha and .head_branch == "main" and
      .head_repository.full_name == $repo and .repository.full_name == $repo and
      .path == ".github/workflows/ci.yml" and .event == "push" and
      .status == "completed" and .conclusion == "success" and
      (.run_attempt | type == "number" and . >= 1 and floor == .)
    ' "$3" >/dev/null || fail quality-run
    attempt="$(jq -er '.run_attempt' "$3")"
    [[ "$attempt" =~ ^[1-9][0-9]*$ ]] || fail run-attempt
    printf '%s\n' "$attempt"
    ;;
  archive)
    [[ "$#" == 4 ]] || fail arguments
    [[ "$3" =~ ^[1-9][0-9]*$ ]] || fail run-attempt
    [[ "$4" == "assay-verified-$GITHUB_SHA-$3" ]] || fail artifact-name
    cd "$2"
    [[ -f assay.tgz && ! -L assay.tgz && -f manifest.json && ! -L manifest.json ]] || fail artifact-files
    [[ "$(find . -mindepth 1 -maxdepth 1 | wc -l)" -eq 2 ]] || fail artifact-files
    [[ "$(sha256sum assay.tgz | cut -d ' ' -f 1)" == "$APPROVED_DIGEST" ]] || fail archive-digest
    jq -e --arg digest "$APPROVED_DIGEST" --argjson size "$(wc -c < assay.tgz)" '
      .name == "@0xbuff/assay" and .version == "0.0.1" and
      .sha256 == $digest and .bytes == $size and
      ([.files[].path] | sort) == [
        "CHANGELOG.md", "COPYRIGHT.md", "LICENSE", "README.md",
        "dist/index.d.ts", "dist/index.js", "dist/index.js.map", "package.json"
      ]
    ' manifest.json >/dev/null || fail archive-manifest
    expected="$(archive_files | sed 's|^|package/|')"
    actual="$(tar -tzf assay.tgz | LC_ALL=C sort)"
    [[ "$actual" == "$expected" ]] || fail archive-contents
    # Require regular files only; no symlink, hardlink or directory entries.
    tar -tvzf assay.tgz | awk 'substr($0,1,1) != "-" { bad=1 } END { exit bad }' || fail archive-types
    tar -xOzf assay.tgz package/package.json | jq -e '
      .name == "@0xbuff/assay" and .version == "0.0.1" and
      .private == false and .publishConfig.access == "public" and
      .publishConfig.registry == "https://registry.npmjs.org/"
    ' >/dev/null || fail package-metadata
    notes="$(tar -xOzf assay.tgz package/CHANGELOG.md)"
    heading="$(grep -E '^## \[0\.0\.1\] - [0-9]{4}-[0-9]{2}-[0-9]{2}$' <<< "$notes")" || fail dated-notes
    release_date="$(cut -d ' ' -f 4 <<< "$heading")"
    [[ "$release_date" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || fail dated-notes
    [[ "$(date -u -d "$release_date" +%F)" == "$release_date" ]] || fail dated-notes
    printf '%s\n' "Release preflight passed"
    ;;
  *) fail mode ;;
esac
