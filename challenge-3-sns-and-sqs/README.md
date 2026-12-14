# Week 4 Day 3 Challenge 3: SNS & SQS

Challenge brief: `Module01-Systems/Week04-Deployment/Day03-Launch_Templates/challenges/challenge03-project/challenge-3-sns-and-sqs.md`

This challenge does every step in the brief: create an SNS topic, subscribe to it, and publish; create SQS queues, send a message, and
receive and delete it. It adds the **fan-out pattern** the brief mentions (one SNS publish lands in both email and an SQS queue) and a
FIFO demo that shows ordering and de-duplication.

## What gets built

```
            aws sns publish
                  │
        ┌─────────▼──────────┐
        │ SNS topic          │  <name>-alerts (Standard)
        │ push to all subs   │
        └───┬────────────┬───┘
            │            │
   email subscription   SQS subscription (raw delivery)
            │            │
      your inbox   ┌─────▼────────────────┐       ┌───────────────────────────┐
                   │ <name>-orders-queue  │       │ <name>-orders-queue.fifo  │
                   │ Standard: stores msgs│       │ FIFO: strict order, dedup │
                   └─────▲────────────────┘       └─────▲─────────────────────┘
                         │ receive + delete             │ send 1,2,3,2 → receive 1,2,3
                      demo.sh                        demo.sh
```

| Brief step | How it's done | Evidence |
|---|---|---|
| SNS 1: create a topic | `provision.sh` → `aws sns create-topic` (Standard) | screenshot 1, log |
| SNS 2: subscribe | `provision.sh` → SQS subscription (always) + email subscription (`EMAIL=`) | screenshots 3–4, log |
| SNS 3: publish a message | `demo.sh` Part A → `aws sns publish` | screenshots 5 and 8, log |
| SQS 1: create a queue | `provision.sh` → Standard **and** FIFO queues | screenshot 2, log |
| SQS 2: send a message | `demo.sh` Part B, and by hand in the console | screenshots 6 and 8 |
| SQS 3: receive and delete | `demo.sh` Part B, and by hand in the console | screenshots 7 and 8 |

The Standard queue has an access policy that lets **only this topic** (`aws:SourceArn`) send to it. Without that policy, the SNS → SQS subscription can't deliver anything.

## Files

| File | Purpose |
|---|---|
| `provision.sh` | Creates the topic, both queues, the queue policy and the subscriptions. Logs every command to `cli_execution_log.txt` |
| `demo.sh` | Publishes, sends, receives and deletes, prints PASS/FAIL for each part, and logs everything |
| `teardown.sh` | Deletes the topic (and its subscriptions) and both queues |
| `SCREENSHOTS.md` | **What to screenshot, when, and where in the console** |
| `test/` | Offline test that runs all three scripts against a local AWS emulator (moto) |

## How to run

You need the AWS CLI configured (`aws sts get-caller-identity` works).

```bash
cd challenge-3-sns-and-sqs
OWNER=chardon EMAIL=you@example.com ./provision.sh   # then click "Confirm subscription" in the email
./demo.sh                                           # expect 3 PASS lines
# do screenshots 6–7 by hand in the SQS console, plus the rest of SCREENSHOTS.md
./teardown.sh
```

Offline check (no AWS account needed, uses the moto emulator):

```bash
pip install 'moto[server]' && ./test/run-local.sh   # ends with LOCAL TEST PASSED
```

Cost: effectively free. SNS and SQS each include 1 million free requests a month, and email notifications are free up to 1,000 a month.

## Results

_Fill in after running:_

| Item | Value |
|---|---|
| Region | |
| Topic ARN | |
| Standard queue URL | |
| FIFO queue URL | |
| `demo.sh` result | _ passed, _ failed |

## SNS vs SQS: when to use which

| | SNS | SQS |
|---|---|---|
| Model | **Push**, pub/sub: one message → every subscriber | **Pull**, queue: a message waits until one consumer takes it |
| Storage | None: if delivery retries run out, the message is gone | Stored up to 14 days (default 4) until deleted |
| Order | Not guaranteed on Standard topics (FIFO topics exist) | Standard: best-effort. FIFO: strict within a message group |
| Good for | Alerts, notifications, fan-out to many systems | Background jobs, smoothing load spikes, retries |

**Together:** SNS → several SQS queues ("fan-out") lets one event, such as "order placed", reach billing, shipping and email
services. Each one gets its own durable copy and processes it at its own pace, even if one of them is down for a while.

## Takeaways

- SNS is fire-and-forget broadcasting. SQS is a buffer that stores messages until a consumer finishes with them.
- A consumer must **delete** a message after it processes it. Otherwise the message reappears when its visibility timeout ends and gets processed again.
- FIFO queues need a `MessageGroupId`. With content-based de-duplication, an identical message sent within 5 minutes is dropped.
- A queue needs an access policy before SNS can write to it, and scoping that policy to one topic ARN keeps out other senders.
