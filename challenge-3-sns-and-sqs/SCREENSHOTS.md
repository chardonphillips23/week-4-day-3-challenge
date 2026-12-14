# Screenshot checklist: Week 4 Day 3 Challenge 3 (SNS & SQS)

Take these **before running `teardown.sh`**. On macOS, press `Cmd + Shift + 4`, then `Space`, and click the window.
Save them into `challenge-3-sns-and-sqs/screenshots/` with these names.

> Console region: the same region you ran `provision.sh` in (default **US East (N. Virginia) us-east-1**).
> Type your name (e.g. `chardon`) in each list's search box so only your resources show.

`provision.sh` and `demo.sh` print a 📸 line when each screenshot becomes possible, and keep a running list in `screenshots-todo.txt`.

| # | File name | When | Where in the console | What must be visible |
|---|---|---|---|---|
| 1 | `01_sns_topic.png` | After `provision.sh` | **SNS → Topics** → `<name>-alerts` | Topic name, type **Standard**, ARN |
| 2 | `02_sqs_queues.png` | After `provision.sh` | **SQS → Queues** | `<name>-orders-queue` (**Standard**) and `<name>-orders-queue.fifo` (**FIFO**) |
| 3 | `03_confirm_email.png` | After `provision.sh` (only with `EMAIL=`) | Your email inbox | "AWS Notification – Subscription Confirmation" email (then click **Confirm subscription**) |
| 4 | `04_sns_subscriptions.png` | After confirming the email | **SNS → Topics → `<name>-alerts` → Subscriptions** tab | SQS subscription (`<name>-orders-queue`) and email subscription, both **Confirmed** |
| 5 | `05_sns_email_received.png` | After `demo.sh` Part A | Your email inbox | The "Week 4 Day 3 SNS test" message that `demo.sh` published |
| 6 | `06_sqs_console_send.png` | Any time (console, by hand) | **SQS → `<name>-orders-queue` → Send and receive messages** | Type a message body, click **Send message**, and show the green "sent" banner |
| 7 | `07_sqs_console_poll_delete.png` | Right after #6 | Same page → **Poll for messages** | Your message in the list, selected, with the **Delete** button (take the shot, then delete it) |
| 8 | `08_demo_terminal.png` | After `./demo.sh` | Your terminal | The three **PASS** lines: SNS fan-out to SQS, SQS send/receive/delete, FIFO order and de-dup |
| 9 | `09_cleanup.png` (optional) | After `./teardown.sh` | **SNS → Topics** and **SQS → Queues** | Your topic and queues are gone |

Tip for #4: the SQS queue's **SNS subscriptions** tab (**SQS → `<name>-orders-queue` → SNS subscriptions**) also shows the link from the queue's side.
