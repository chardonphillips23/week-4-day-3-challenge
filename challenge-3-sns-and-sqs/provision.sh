#!/usr/bin/env bash
# Week 4 Day 3 Challenge 3: SNS & SQS (AWS CLI version of the console steps).
#
#   SNS topic  <name>-alerts  (Standard)
#   ├── email subscription      → your inbox            (optional: EMAIL=you@example.com)
#   └── SQS subscription        → <name>-orders-queue   (fan-out: SNS pushes, SQS stores)
#   SQS queue  <name>-orders-queue        (Standard)
#   SQS queue  <name>-orders-queue.fifo   (FIFO, strict order + de-duplication)
#
# Usage:   OWNER=chardon EMAIL=you@example.com ./provision.sh
# Options: OWNER (default chardon), REGION (default us-east-1), EMAIL (optional)
# IDs go to ./state.env (for demo.sh / teardown.sh); every command is logged to ./cli_execution_log.txt.
set -euo pipefail
cd "$(dirname "$0")" || exit 1

OWNER="${OWNER:-chardon}"
REGION="${REGION:-us-east-1}"
STATE=./state.env
LOG=./cli_execution_log.txt
export AWS_DEFAULT_REGION="$REGION" AWS_PAGER=""

if [ -f "$STATE" ]; then
  echo "state.env exists: resources from an earlier run. Run ./teardown.sh first." >&2
  exit 1
fi

aws_log() {
  local out rc
  { echo "===== $(date -u +%Y-%m-%dT%H:%M:%SZ) ====="; echo "\$ aws $*"; } >> "$LOG"
  set +e; out="$(aws "$@" 2>&1)"; rc=$?; set -e
  { echo "$out"; echo "[exit $rc]"; echo; } >> "$LOG"
  if [ $rc -ne 0 ]; then echo "FAILED: aws $*" >&2; echo "$out" >&2; exit $rc; fi
  printf '%s' "$out"
}
save() { echo "$1=$2" >> "$STATE"; echo "  $1=$2"; }
shot() { echo; echo "  📸 SCREENSHOT $1 — see SCREENSHOTS.md"; echo "- [ ] $1" >> ./screenshots-todo.txt; }

echo "# Week 4 Day 3 Challenge 3 – SNS & SQS CLI execution log" >> "$LOG"
aws_log sts get-caller-identity --output table; echo
echo "REGION=$REGION" > "$STATE"

# ---------- SNS step 1: create a topic ----------
echo "== SNS 1: create Standard topic"
TOPIC_ARN=$(aws_log sns create-topic --name "${OWNER}-alerts" \
  --tags "Key=Project,Value=w4d3-sns-sqs" --query TopicArn --output text)
save TOPIC_ARN "$TOPIC_ARN"

# ---------- SQS step 1: create queues ----------
echo "== SQS 1: create Standard queue"
QUEUE_URL=$(aws_log sqs create-queue --queue-name "${OWNER}-orders-queue" \
  --attributes ReceiveMessageWaitTimeSeconds=10 \
  --tags Project=w4d3-sns-sqs --query QueueUrl --output text)
save QUEUE_URL "$QUEUE_URL"
QUEUE_ARN=$(aws_log sqs get-queue-attributes --queue-url "$QUEUE_URL" \
  --attribute-names QueueArn --query Attributes.QueueArn --output text)
save QUEUE_ARN "$QUEUE_ARN"

echo "== SQS 1: create FIFO queue"
FIFO_URL=$(aws_log sqs create-queue --queue-name "${OWNER}-orders-queue.fifo" \
  --attributes FifoQueue=true,ContentBasedDeduplication=true,ReceiveMessageWaitTimeSeconds=10 \
  --tags Project=w4d3-sns-sqs --query QueueUrl --output text)
save FIFO_URL "$FIFO_URL"

# Allow ONLY this topic to send into the Standard queue (needed for the SNS → SQS subscription).
POLICY=$(cat <<EOF
{"Version":"2012-10-17","Statement":[{"Sid":"AllowSnsTopic","Effect":"Allow",
"Principal":{"Service":"sns.amazonaws.com"},"Action":"sqs:SendMessage","Resource":"$QUEUE_ARN",
"Condition":{"ArnEquals":{"aws:SourceArn":"$TOPIC_ARN"}}}]}
EOF
)
# set-queue-attributes wants the policy as a JSON *string* inside JSON, so escape its quotes.
ATTR="{\"Policy\":\"$(printf '%s' "$POLICY" | tr -d '\n' | sed 's/"/\\"/g')\"}"
aws_log sqs set-queue-attributes --queue-url "$QUEUE_URL" --attributes "$ATTR" >/dev/null
shot "01-02 (topic created, queues created)"

# ---------- SNS step 2: subscribe ----------
echo "== SNS 2: subscribe the Standard queue to the topic (fan-out)"
SQS_SUB_ARN=$(aws_log sns subscribe --topic-arn "$TOPIC_ARN" --protocol sqs \
  --notification-endpoint "$QUEUE_ARN" --attributes RawMessageDelivery=true \
  --return-subscription-arn --query SubscriptionArn --output text)
save SQS_SUB_ARN "$SQS_SUB_ARN"

if [ -n "${EMAIL:-}" ]; then
  echo "== SNS 2: subscribe $EMAIL (check your inbox and click 'Confirm subscription')"
  aws_log sns subscribe --topic-arn "$TOPIC_ARN" --protocol email --notification-endpoint "$EMAIL" >/dev/null
  save EMAIL "$EMAIL"
  shot "03-04 (confirmation email, subscriptions list showing Confirmed)"
else
  echo "== SNS 2: email subscription skipped (set EMAIL=you@example.com to add one)"
  shot "04 (subscriptions list)"
fi

aws_log sns list-subscriptions-by-topic --topic-arn "$TOPIC_ARN" \
  --query 'Subscriptions[].{Protocol:Protocol,Endpoint:Endpoint,Arn:SubscriptionArn}' --output table

cat <<EOF

Done. Next:
  1. ${EMAIL:+Confirm the subscription email sent to $EMAIL, then }run ./demo.sh
  2. Take the screenshots in SCREENSHOTS.md (list so far: screenshots-todo.txt)
  3. ./teardown.sh
EOF
