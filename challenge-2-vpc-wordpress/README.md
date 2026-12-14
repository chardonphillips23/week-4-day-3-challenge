# Week 4 Day 3 Challenge 2: WordPress on a Custom VPC

Challenge brief: `Module01-Systems/Week04-Deployment/Day03-Launch_Templates/challenges/challenge02-project/challenge-2-vpc-wordpress.md`

A WordPress blog on AWS with the web server in a **public** subnet and the MariaDB database in a
**private** subnet. The database reaches the internet only through a **NAT gateway**. The web server
has an **Elastic IP**, and there's an optional **Route 53** record.

## Architecture

```
                         Internet
                            │
                   <name>-igw (Internet gateway)
                            │
┌─ <name>-vpc 10.0.0.0/16 ──┼──────────────────────────────────────────────┐
│                           │                                              │
│  Custom route table  (<name>-public-rt)   0.0.0.0/0 → IGW                │
│  ┌ public-a 10.0.1.0/24 (us-east-1a) ┐  ┌ public-b 10.0.2.0/24 (1b) ┐    │
│  │ wordpress-web  (Elastic IP)       │  │ (spare, for HA later)     │    │
│  │ NAT gateway    (Elastic IP)       │  └───────────────────────────┘    │
│  └───────────────────────────────────┘                                   │
│                    │ 3306 (only from web-sg)                             │
│  Main route table  (<name>-main-private-rt)  0.0.0.0/0 → NAT gateway     │
│  ┌ private-a 10.0.3.0/24 (us-east-1a)┐  ┌ private-b 10.0.4.0/24 (1b)┐    │
│  │ mariadb-server 10.0.3.10 (no      │  │ (spare)                   │    │
│  │ public IP)                        │  └───────────────────────────┘    │
│  └───────────────────────────────────┘                                   │
└──────────────────────────────────────────────────────────────────────────┘
```

| Brief requirement | How it's met |
|---|---|
| Custom VPC with your name | `<name>-vpc`, `10.0.0.0/16` |
| 2 public subnets in east-1a / east-1b | `public-a 10.0.1.0/24`, `public-b 10.0.2.0/24` |
| 2 private subnets in east-1a / east-1b | `private-a 10.0.3.0/24`, `private-b 10.0.4.0/24` |
| Two routers: main and custom | Main route table → NAT (private subnets); custom `public-rt` → IGW (public subnets) |
| Internet gateway with your name | `<name>-igw` |
| NAT gateway | `<name>-nat` in `public-a` with its own Elastic IP |
| 2 EC2 servers, Amazon Linux 2, t2.micro, us-east-1 | `<name>-wordpress-web` (public) and `<name>-mariadb-server` (private) |
| Security groups with required access | `web-sg`: 80/443 from anywhere, 22 from your IP only. `db-sg`: 3306 and 22 **only from `web-sg`** |
| LAMP + WordPress | `userdata/web-server.sh` (Apache, PHP 8.2, WordPress), `userdata/db-server.sh` (MariaDB 10.5) |
| Step 6: DB settings in `wp-config.php` | `DB_NAME=wordpress`, `DB_USER=wordpressuser`, random password, `DB_HOST=10.0.3.10` |
| Step 7: Elastic IP on WordPress | `<name>-wordpress-eip` |
| Step 8: Route 53 | `HOSTED_ZONE_ID` + `RECORD_NAME` creates an **A record → Elastic IP** |

## Files

| File | Purpose |
|---|---|
| `provision.sh` | Builds everything with the AWS CLI and logs every command to `cli_execution_log.txt` |
| `userdata/web-server.sh` | Runs on first boot of the web server: Apache, PHP and WordPress, and points `wp-config.php` at the DB |
| `userdata/db-server.sh` | Runs on first boot of the DB server: installs MariaDB and creates the `wordpress` DB and user |
| `verify.sh` | Checks the stack end to end (NAT, instances, EIP, HTTP, SSH through the web server to the DB, DB login) |
| `teardown.sh` | Deletes everything in dependency order |
| `SCREENSHOTS.md` | **What to screenshot, when, and where in the console** |

## How to run

You need the AWS CLI configured (`aws sts get-caller-identity` works), plus `bash`, `curl` and `ssh`.

```bash
cd challenge-2-vpc-wordpress
OWNER=chardon ./provision.sh          # ~5 min; prints 📸 reminders as it goes
./verify.sh                           # wait ~5 min after provision for software installs to finish
open "http://$(sed -n 's/WEB_EIP=//p' state.env)/"   # finish the WordPress install wizard
./teardown.sh                         # after screenshots: NAT gateway + EIPs cost money per hour
```

Optional Route 53 (Step 8), if you have a hosted zone:

```bash
OWNER=chardon HOSTED_ZONE_ID=Z0123456789 RECORD_NAME=blog.example.org ./provision.sh
```

Manual SSH (the brief's Step 6 "jump to the private instance"):

```bash
ssh -i chardon-wordpress-key.pem ec2-user@<ELASTIC_IP>
ssh -i chardon-wordpress-key.pem -J ec2-user@<ELASTIC_IP> ec2-user@10.0.3.10
```

`-J` (ProxyJump) uses the web server as a bastion without copying your private key onto it. That's safer than the
`scp`/paste approach in the brief, and it reaches the same private instance.

## Notes and deviations

- **us-east-1 VPC quota.** In Challenge 1, `us-east-1` was at its VPC limit (16/16) in this shared account.
  If `create-vpc` fails with `VpcLimitExceeded`, run with `REGION=us-west-2` (the AZs become `us-west-2a/b`).
  Write down the region you used here.
- **Amazon Linux 2** is used because the brief asks for it. AL2 reached end of standard support in June 2026. For anything
  beyond this lab, use Amazon Linux 2023.
- **Route 53 alias:** the brief says "Alias: Yes → Elastic IP", but Route 53 aliases can only target AWS resources
  (ALB, CloudFront, S3, …), not an IP. A plain **A record** pointing at the Elastic IP is the correct equivalent.
- **Security:** the DB has no public IP and accepts 3306 and 22 only from the web server's security group. The DB password
  is random, is stored only in `db-password.secret` (git-ignored) and the instances' user data, and the key file `*.pem` is git-ignored.
  IMDSv2 is required on both instances.
- **Cost:** a NAT gateway (~$0.045/hr) and two Elastic IPs are billed while the stack runs. Run `teardown.sh` when you're done.

## Results

_Fill in after running:_

| Item | Value |
|---|---|
| Region used | |
| VPC ID | |
| Web instance / Elastic IP | |
| DB instance / private IP | `10.0.3.10` |
| Blog URL | |
| `verify.sh` result | _ passed, _ failed |

## Takeaways

- Public vs private is decided by the **route table**, not the subnet itself: a subnet is public because its route table sends `0.0.0.0/0` to an internet gateway.
- A NAT gateway lets private instances start outbound connections (e.g. `yum install`) while staying unreachable from the internet.
- Security-group-to-security-group rules (`db-sg` allows `web-sg`) keep working even when IPs change.
