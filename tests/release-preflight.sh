#!/usr/bin/env bash
# Synthetic candidate only. Run with Bash, jq and GNU tar/coreutils on Ubuntu.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
preflight="$root/scripts/release-preflight.sh"
workspace="$(mktemp -d)"
trap 'rm -rf "$workspace"' EXIT

export GITHUB_REPOSITORY=0xbuffdev/assay GITHUB_REF=refs/heads/main
export GITHUB_SHA=0123456789abcdef0123456789abcdef01234567
export APPROVED_SHA="$GITHUB_SHA" RUN_ID=42 APPROVED_RUN_ID=42
artifact_name="assay-verified-$GITHUB_SHA-2"
mkdir -p "$workspace/package/dist" "$workspace/artifact"
cd "$workspace"
for file in CHANGELOG.md COPYRIGHT.md LICENSE README.md dist/index.d.ts dist/index.js dist/index.js.map package.json; do
  printf 'synthetic\n' > "package/$file"
done
printf '# Changelog\n\n## [0.0.1] - 2026-11-28\n' > package/CHANGELOG.md
printf '%s\n' '{"name":"@0xbuff/assay","version":"0.0.1","private":false,"publishConfig":{"access":"public","registry":"https://registry.npmjs.org/"}}' > package/package.json
cp package/package.json metadata-good.json
cp package/CHANGELOG.md notes-good.md

jq -n --arg sha "$GITHUB_SHA" --arg repo "$GITHUB_REPOSITORY" '{
  id:42, head_sha:$sha, head_branch:"main",
  head_repository:{full_name:$repo}, repository:{full_name:$repo},
  path:".github/workflows/ci.yml", event:"push",
  status:"completed", conclusion:"success", run_attempt:2
}' > run-good.json

pack() {
  tar -czf artifact/assay.tgz package/CHANGELOG.md package/COPYRIGHT.md \
    package/LICENSE package/README.md package/dist/index.d.ts package/dist/index.js \
    package/dist/index.js.map package/package.json "$@"
  export APPROVED_DIGEST
  APPROVED_DIGEST="$(sha256sum artifact/assay.tgz | cut -d ' ' -f 1)"
  jq -n --arg digest "$APPROVED_DIGEST" --argjson bytes "$(wc -c < artifact/assay.tgz)" '{
    name:"@0xbuff/assay", version:"0.0.1", sha256:$digest, bytes:$bytes,
    files: (["CHANGELOG.md","COPYRIGHT.md","LICENSE","README.md","dist/index.d.ts",
      "dist/index.js","dist/index.js.map","package.json"] | map({path:.}))
  }' > artifact/manifest.json
}

reject() {
  local reason="$1" output
  shift
  if output="$("$@" 2>&1)"; then
    printf 'Unexpected preflight acceptance: %s\n' "$reason" >&2
    exit 1
  fi
  if ! grep -Fq "Release preflight: $reason" <<< "$output"; then
    printf 'Wrong preflight rejection for %s: %s\n' "$reason" "$output" >&2
    exit 1
  fi
}

pack
[[ "$(bash "$preflight" run "$GITHUB_SHA" run-good.json)" == 2 ]]
bash "$preflight" archive artifact 2 "$artifact_name"

reject repository env GITHUB_REPOSITORY=other/assay bash "$preflight" run "$GITHUB_SHA" run-good.json
reject branch env GITHUB_REF=refs/heads/other bash "$preflight" run "$GITHUB_SHA" run-good.json
reject run-id env RUN_ID=0 bash "$preflight" run "$GITHUB_SHA" run-good.json
reject approved-run-id env APPROVED_RUN_ID= bash "$preflight" run "$GITHUB_SHA" run-good.json
reject approved-sha env APPROVED_SHA= bash "$preflight" run "$GITHUB_SHA" run-good.json
reject approved-digest env APPROVED_DIGEST= bash "$preflight" run "$GITHUB_SHA" run-good.json
reject stale-main bash "$preflight" run 1111111111111111111111111111111111111111 run-good.json
for mutation in \
  '.id=43' '.head_sha="wrong"' '.head_branch="other"' \
  '.head_repository.full_name="other/assay"' '.repository.full_name="other/assay"' \
  '.path=".github/workflows/other.yml"' '.event="pull_request"' \
  '.status="in_progress"' '.conclusion="failure"' '.conclusion=null' \
  '.run_attempt=0' '.run_attempt=1.5' '.run_attempt="2"'; do
  jq "$mutation" run-good.json > run-bad.json
  reject quality-run bash "$preflight" run "$GITHUB_SHA" run-bad.json
done
reject artifact-name bash "$preflight" archive artifact 3 "$artifact_name"
reject run-attempt bash "$preflight" archive artifact 0 "$artifact_name"
reject archive-digest env APPROVED_DIGEST=1111111111111111111111111111111111111111111111111111111111111111 \
  bash "$preflight" archive artifact 2 "$artifact_name"

cp artifact/manifest.json manifest-good.json
for mutation in \
  '.bytes+=1' '.sha256="wrong"' '.name="other"' '.version="0.0.2"' \
  '.files|=.[1:]' '.files += [{path:"extra"}]'; do
  jq "$mutation" manifest-good.json > artifact/manifest.json
  reject archive-manifest bash "$preflight" archive artifact 2 "$artifact_name"
done
cp manifest-good.json artifact/manifest.json
touch artifact/extra
reject artifact-files bash "$preflight" archive artifact 2 "$artifact_name"
rm artifact/extra
mv artifact/manifest.json manifest-moved.json
reject artifact-files bash "$preflight" archive artifact 2 "$artifact_name"
ln -s ../manifest-moved.json artifact/manifest.json
reject artifact-files bash "$preflight" archive artifact 2 "$artifact_name"
rm artifact/manifest.json
mv manifest-moved.json artifact/manifest.json

# The manifest may claim the right files even when the tarball differs.
touch package/extra
pack package/extra
reject archive-contents bash "$preflight" archive artifact 2 "$artifact_name"
rm package/extra
pack package/README.md
reject archive-contents bash "$preflight" archive artifact 2 "$artifact_name"
rm package/README.md
ln -s LICENSE package/README.md
pack
reject archive-types bash "$preflight" archive artifact 2 "$artifact_name"
rm package/README.md
printf 'synthetic\n' > package/README.md

for mutation in \
  '.name="other"' '.version="0.0.2"' '.private=true' \
  '.publishConfig.access="restricted"' '.publishConfig.registry="https://example.invalid/"'; do
  jq "$mutation" metadata-good.json > package/package.json
  pack
  reject package-metadata bash "$preflight" archive artifact 2 "$artifact_name"
done
cp metadata-good.json package/package.json

for heading in '## [Unreleased]' '## [0.0.1] - 2026-02-30' '## [0.0.1] - 2026-11-99'; do
  printf '%s\n' "$heading" > package/CHANGELOG.md
  pack
  reject dated-notes bash "$preflight" archive artifact 2 "$artifact_name"
done
cp notes-good.md package/CHANGELOG.md
pack
[[ "$(bash "$preflight" run "$GITHUB_SHA" run-good.json)" == 2 ]]
bash "$preflight" archive artifact 2 "$artifact_name"
printf '%s\n' 'Release preflight positive and negative matrix passed'
