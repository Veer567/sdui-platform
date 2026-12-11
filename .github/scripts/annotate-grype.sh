#!/usr/bin/env bash
# Turns high and critical Grype findings into GitHub annotations, so they show
# on the pull request and the run summary without opening the job log.
# Usage: annotate-grype.sh <grype-json-report>
set -euo pipefail
report="${1:?path to Grype JSON report}"
jq -r '
  [.matches[] | select(.vulnerability.severity == "High" or .vulnerability.severity == "Critical")]
  | unique_by(.vulnerability.id + .artifact.name + .artifact.version)
  | .[]
  | "::error title=\(.vulnerability.id) (\(.vulnerability.severity))::\(.artifact.name) \(.artifact.version) [\(.artifact.type)] at \((.artifact.locations // [])[0].path // "?"); fixed in: \((.vulnerability.fix.versions // []) | join(", ") | if . == "" then "no fix yet" else . end)"
' "$report"
