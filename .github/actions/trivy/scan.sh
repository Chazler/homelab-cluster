#!/usr/bin/env bash
set -euo pipefail
umask 077
work=$(mktemp -d "$RUNNER_TEMP/trivy.XXXXXXXX")
cd "$work"
# Run outside the checkout so repository files cannot change the scanner's configuration.
curl --fail --silent --show-error --location --retry 3 --max-time 120 \
  https://github.com/aquasecurity/trivy/releases/download/v0.77.0/trivy_0.77.0_Linux-64bit.tar.gz -o trivy.tar.gz
echo 'c9504e6ff8184b91e8e7266c84ad8538f76347f1e5488e07cb083855883cd9a6  trivy.tar.gz' | sha256sum --check
tar -xzf trivy.tar.gz trivy

args=(--quiet --disable-telemetry --skip-version-check --severity HIGH,CRITICAL --exit-code 0 --format json --output raw.json)
if [[ -n "$MANIFESTS" && -z "$DIGEST" ]]; then
  kind=manifests
  [[ -d "$MANIFESTS" ]]
  ./trivy config "${args[@]}" --misconfig-scanners kubernetes --skip-check-update "$MANIFESTS"
elif [[ -z "$MANIFESTS" && "$DIGEST" =~ ^sha256:[0-9a-f]{64}$ && "$PLATFORM" =~ ^linux/(amd64|arm64)$ ]]; then
  kind="image-${PLATFORM#linux/}"
  export DOCKER_CONFIG="$work/auth"
  mkdir "$DOCKER_CONFIG"
  trap 'rm -f "$DOCKER_CONFIG/config.json"' EXIT
  printf '%s' "$REGISTRY_TOKEN" | ./trivy registry login --username "$GITHUB_ACTOR" --password-stdin ghcr.io
  unset REGISTRY_TOKEN
  ./trivy image "${args[@]}" --timeout 12m --image-src remote --platform "$PLATFORM" \
    --scanners vuln --ignore-unfixed "ghcr.io/${GITHUB_REPOSITORY,,}@$DIGEST"
else
  echo '::error::Expected a manifest directory or an immutable GHCR digest and supported platform.'
  exit 1
fi

# Avoid storing image configuration, manifest snippets or other raw scan content.
jq -e --arg digest "$DIGEST" --arg kind "$kind" '
  if (.Results | length) == 0 then error("No supported scan targets") else . end |
  {kind: $kind, digest: $digest, targets: (.Results | length), findings: [
    .Results[] | .Target as $target |
    (.Vulnerabilities[]? | {target: $target, Severity, VulnerabilityID, PkgName, InstalledVersion, FixedVersion}),
    (.Misconfigurations[]? | select(.Status == "FAIL") | {target: $target, Severity, ID, Title, Resolution})
  ]}' raw.json > findings.json
echo "kind=$kind" >> "$GITHUB_OUTPUT"
echo "report=$work/findings.json" >> "$GITHUB_OUTPUT"
{
  echo "### Trivy · $kind"
  if [[ -n "$DIGEST" ]]; then echo "Only vulnerabilities with an available fix are counted."; fi
  jq -r '"Targets: \(.targets) · Critical: \([.findings[]|select(.Severity=="CRITICAL")]|length) · High: \([.findings[]|select(.Severity=="HIGH")]|length)"' findings.json
} >> "$GITHUB_STEP_SUMMARY"
