#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
endpoint="${OPENSEARCH_URL:-http://127.0.0.1:9200}"
artifact_dir="$repo_root/artifacts"
mkdir -p "$repo_root/simulation" "$artifact_dir"

marker="lab$(cat /proc/sys/kernel/random/uuid | tr -d '-')"
message="Dec  7 12:00:00 lab sshd[1234]: Failed password for $marker from 192.0.2.10 port 50000 ssh2"
log_file="$repo_root/simulation/$marker.log"
response_file="$artifact_dir/ingestion-response.json"

# Each run has a different first line, including for Vector's fingerprint.
printf '%s\n' "$message" > "$log_file"
printf '%s\n' "$marker" > "$artifact_dir/ingestion-marker.txt"

deadline=$((SECONDS + 60))
while (( SECONDS < deadline )); do
  if curl --fail --silent --show-error --max-time 3 \
    "$endpoint/raw-*/_search?q=message:$marker" > "$response_file" &&
    jq --exit-status --arg message "$message" \
      'any(.hits.hits[]; ._source.message == $message and ._source.lab == "detection-engineering-lab")' \
      "$response_file" > /dev/null; then
    printf 'Ingestion passed for %s\n' "$marker"
    exit 0
  fi
  sleep 1
done

printf 'Ingestion failed after 60 seconds for %s\n' "$marker" >&2
cat "$response_file" >&2
exit 1
