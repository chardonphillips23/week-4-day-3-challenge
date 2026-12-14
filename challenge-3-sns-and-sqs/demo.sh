#!/usr/bin/env bash
# Runs the brief's publish / send / receive / delete steps and logs them as evidence.
#   Part A  SNS publish  → arrives in email (if subscribed) AND in the Standard queue (fan-out)
#   Part B  SQS send / receive / delete on the Standard queue
#   Part C  FIFO queue: 3 messages in, the same 3 out in the same order; a duplicate is dropped
set -euo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck disable=SC1091
source ./state.env
export AWS_DEFAULT_REGION="$REGION" AWS_PAGER=""
LOG=./cli_execution_log.txt

aws_log() {
  local out rc
  { echo "===== $(date -u +%Y-%m-%dT%H:%M:%SZ) ====="; echo "\$ aws $*"; } >> "$LOG"
  set +e; out="$(aws "$@" 2>&1)"; rc=$?; set -e
  { echo "$out"; echo "[exit $rc]"; echo; } >> "$LOG"
  if [ $rc -ne 0 ]; then echo "FAILED: aws $*" >&2; echo "$out" >&2; exit $rc; fi
  printf '%s' "$out"
}
shot() { echo; echo "  📸 SCREENSHOT $1 — see SCREENSHOTS.md"; echo "- [ ] $1" >> ./screenshots-todo.txt; echo; }
pass=0; fail=0
ok()  { echo "PASS: $1"; pass=$((pass+1)); }
bad() { echo "FAIL: $1"; fail=$((fail+1)); }

echo "# --- demo.sh $(date -u +%Y-%m-%dT%H:%M:%SZ) ---" >> "$LOG"

# Receive one message (long poll), print its body, delete it. Prints the body on stdout.
receive_and_delete() { # queue_url
  local msg body handle
  msg=$(aws_log sqs receive-message --queue-url "$1" --max-number-of-messages 1 --wait-time-seconds 10 \
        --query 'Messages[0].[Body,ReceiptHandle]' --output text)
  [ "$msg" = "None" ] || [ -z "$msg" ] && return 1
  body=$(printf '%s' "$msg" | cut -f1); handle=$(printf '%s' "$msg" | cut -f2)
  aws_log sqs delete-message --queue-url "$1" --receipt-handle "$handle" >/dev/null
  printf '%s' "$body"
}

# ---------- Part A: SNS publish (SNS step 3) + fan-out to SQS ----------
STAMP=$(date -u +%H:%M:%S)
SNS_MSG="Hello from ${TOPIC_ARN##*:} at $STAMP UTC"
echo "== A. SNS publish: \"$SNS_MSG\""
aws_log sns publish --topic-arn "$TOPIC_ARN" --subject "Week 4 Day 3 SNS test" --message "$SNS_MSG" \
  --query MessageId --output text; echo
[ -n "${EMAIL:-}" ] && echo "   → check $EMAIL for this message"
echo "== A. The same message should now be waiting in the Standard queue (fan-out)"
GOT=$(receive_and_delete "$QUEUE_URL" || true)
echo "   received from SQS: \"$GOT\""
[ "$GOT" = "$SNS_MSG" ] && ok "SNS message fanned out to SQS" || bad "SNS message fanned out to SQS"
[ -n "${EMAIL:-}" ] && shot "05 (the SNS message in your email inbox)"

# ---------- Part B: SQS send / receive / delete (SQS steps 2-3) ----------
SQS_MSG="Order #1001 placed at $STAMP UTC"
echo "== B. SQS send: \"$SQS_MSG\""
aws_log sqs send-message --queue-url "$QUEUE_URL" --message-body "$SQS_MSG" --query MessageId --output text; echo
DEPTH=$(aws_log sqs get-queue-attributes --queue-url "$QUEUE_URL" \
  --attribute-names ApproximateNumberOfMessages --query Attributes.ApproximateNumberOfMessages --output text)
echo "   messages waiting in queue: $DEPTH  (stored until someone reads them)"
echo "== B. SQS receive + delete"
GOT=$(receive_and_delete "$QUEUE_URL" || true)
echo "   received: \"$GOT\"  → deleted"
[ "$GOT" = "$SQS_MSG" ] && ok "SQS send/receive/delete" || bad "SQS send/receive/delete"

# ---------- Part C: FIFO ordering + de-duplication ----------
echo "== C. FIFO: send step-1, step-2, step-3 (and step-2 again as a duplicate)"
# (run-specific suffix so re-running within FIFO's 5-minute de-dup window still works)
R=$(date +%s)
for m in "step-1-$R" "step-2-$R" "step-3-$R" "step-2-$R"; do
  aws_log sqs send-message --queue-url "$FIFO_URL" --message-body "$m" --message-group-id demo \
    --query MessageId --output text >/dev/null
done
ORDER=""
for _ in 1 2 3 4; do
  b=$(receive_and_delete "$FIFO_URL" || true)
  [ -z "$b" ] && break
  ORDER="$ORDER $b"
done
echo "   received in order:$ORDER"
[ "$ORDER" = " step-1-$R step-2-$R step-3-$R" ] && ok "FIFO kept order and dropped the duplicate" \
                                       || bad "FIFO kept order and dropped the duplicate"
shot "08 (this terminal output)"

echo "== $pass passed, $fail failed"
[ "$fail" -eq 0 ]
