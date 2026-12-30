#!/usr/bin/env bash
set -Eeuo pipefail

key_file="${CFQUANT_API_KEY_FILE:-/work/pack/Pig/Tools/cfquant-mcp/mag_key}"
port="${CFQUANT_API_PORT:-8765}"

[ -r "$key_file" ] || { echo "missing CFQuant API key file: $key_file" >&2; exit 1; }
key="$(tr -d '\r\n' < "$key_file")"

curl -fsS --max-time 8 \
  -H "X-API-Key: $key" \
  "http://127.0.0.1:${port}/api/health" >/dev/null
