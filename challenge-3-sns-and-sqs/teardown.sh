#!/usr/bin/env bash
# Deletes the topic (and its subscriptions) and both queues created by provision.sh.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
[ -f state.env ] || { echo "No state.env: nothing to tear down." >&2; exit 1; }
# shellcheck disable=SC1091
source ./state.env
export AWS_DEFAULT_REGION="$REGION" AWS_PAGER=""
LOG=./cli_execution_log.txt
echo "# --- Teardown ---" >> "$LOG"
rc_all=0
step() {
  { echo "===== $(date -u +%Y-%m-%dT%H:%M:%SZ) ====="; echo "\$ aws $*"; } >> "$LOG"
  out="$(aws "$@" 2>&1)"; rc=$?
  { echo "$out"; echo "[exit $rc]"; echo; } >> "$LOG"
  if [ $rc -eq 0 ]; then echo "ok:   aws $1 $2"; else echo "FAIL: aws $*"; echo "$out"; rc_all=1; fi
}
# Deleting a topic also deletes all of its subscriptions.
[ -n "${TOPIC_ARN:-}" ] && step sns delete-topic --topic-arn "$TOPIC_ARN"
[ -n "${QUEUE_URL:-}" ] && step sqs delete-queue --queue-url "$QUEUE_URL"
[ -n "${FIFO_URL:-}" ]  && step sqs delete-queue --queue-url "$FIFO_URL"
if [ $rc_all -eq 0 ]; then
  mv state.env "state.env.deleted-$(date +%Y%m%d%H%M%S)"
  echo "All resources deleted. 📸 Optional: screenshot the empty SNS Topics / SQS Queues lists (SCREENSHOTS.md #9)."
else
  echo "Some deletes failed; fix and run teardown.sh again."; exit 1
fi
