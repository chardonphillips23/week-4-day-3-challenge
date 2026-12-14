#!/usr/bin/env bash
# Offline test: runs provision.sh → demo.sh → teardown.sh against moto (a local AWS emulator).
# Nothing touches a real AWS account. Requires: pip install 'moto[server]'  (or set MOTO_SERVER=/path/to/moto_server)
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"; PORT="${PORT:-5055}"
cp "$HERE"/*.sh "$WORK"/
"${MOTO_SERVER:-moto_server}" -p "$PORT" > "$WORK/moto.log" 2>&1 &
MOTO_PID=$!
trap 'kill $MOTO_PID 2>/dev/null; rm -rf "$WORK"' EXIT
for _ in $(seq 1 30); do curl -s "http://127.0.0.1:$PORT/moto-api/" >/dev/null 2>&1 && break; sleep 0.5; done

export AWS_ENDPOINT_URL="http://127.0.0.1:$PORT" AWS_ENDPOINT_URL_SQS="http://127.0.0.1:$PORT" AWS_ENDPOINT_URL_SNS="http://127.0.0.1:$PORT" AWS_ENDPOINT_URL_STS="http://127.0.0.1:$PORT" AWS_ACCESS_KEY_ID=testing AWS_SECRET_ACCESS_KEY=testing
export NO_PROXY="127.0.0.1,localhost" no_proxy="127.0.0.1,localhost"
unset AWS_SESSION_TOKEN AWS_PROFILE AWS_CA_BUNDLE
export AWS_DEFAULT_REGION=us-east-1
# Some AWS CLI v1 builds ignore AWS_ENDPOINT_URL for SQS, so wrap `aws` to pass --endpoint-url explicitly.
REAL_AWS="$(command -v aws)"
mkdir -p "$WORK/bin"
printf '#!/bin/sh\nexec "%s" --endpoint-url "%s" "$@"\n' "$REAL_AWS" "$AWS_ENDPOINT_URL" > "$WORK/bin/aws"
chmod +x "$WORK/bin/aws"; export PATH="$WORK/bin:$PATH"

cd "$WORK"
echo "### provision.sh";  OWNER=testuser EMAIL=student@example.com ./provision.sh
echo "### demo.sh";       ./demo.sh
echo "### demo.sh again (re-run must also pass)"; ./demo.sh
echo "### teardown.sh";   ./teardown.sh
echo "### leftovers check"
left=$(aws sns list-topics --query 'length(Topics)' --output text; aws sqs list-queues --query 'length(QueueUrls || `[]`)' --output text)
echo "$left" | tr '\n' ' '; echo
[ "$(echo "$left" | tr -d '\n ')" = "00" ] && echo "LOCAL TEST PASSED"
