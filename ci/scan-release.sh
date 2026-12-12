#!/usr/bin/env bash
set -euo pipefail

: "${REF:?}" "${PLATFORM:?}" "${GITHUB_SHA:?}"
[[ $REF =~ ^ghcr\.io/adandroll/devops/memos@sha256:[0-9a-f]{64}$ ]]
printf 'commit=%s image=%s platform=%s\n' "$GITHUB_SHA" "$REF" "$PLATFORM"

scan=(--scanners vuln --list-all-pkgs --severity HIGH,CRITICAL --format json --exit-code 42)
image=(--image-src remote --platform "$PLATFORM" --detection-priority comprehensive)
src_rc=0
img_rc=0
trivy fs "${scan[@]}" --include-dev-deps -o dependencies.json . || src_rc=$?
trivy image "${image[@]}" "${scan[@]}" -o image.json "$REF" || img_rc=$?
printf 'source=%s image=%s\n' "$src_rc" "$img_rc"
[[ $src_rc == 0 || $src_rc == 42 ]] && [[ $img_rc == 0 || $img_rc == 42 ]] || exit 1
trivy image "${image[@]}" --format cyclonedx -o sbom.cdx.json "$REF"

for target in go.mod web/pnpm-lock.yaml; do
  printf '%s: ' "$target"
  jq -er --arg target "$target" 'first(.Results[]? | select(.Target==$target) | .Packages[]?.Name)' dependencies.json
done
jq -e 'any(.Results[]?.Packages[]?; (.Name | ascii_downcase) == "golang.org/x/net")' image.json
jq -er 'first(.components[]?.name | select(ascii_downcase=="golang.org/x/net"))' sbom.cdx.json
jq '[.Results[]?.Vulnerabilities[]?] | {
  HIGH: map(select(.Severity=="HIGH")) | length,
  CRITICAL: map(select(.Severity=="CRITICAL")) | length
}' dependencies.json image.json
if (( src_rc == 42 || img_rc == 42 )); then exit 42; fi
