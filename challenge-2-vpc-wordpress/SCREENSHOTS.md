# Screenshot checklist: Week 4 Day 3 Challenge 2 (WordPress VPC)

Take these **before running `teardown.sh`**. On macOS, press `Cmd + Shift + 4`, then `Space`, and click the window.
Save them into `challenge-2-vpc-wordpress/screenshots/` with the file names below.

> Console region: switch the console to the same region you ran `provision.sh` in (default **US East (N. Virginia) us-east-1**).
> In every list, type your name (e.g. `chardon`) or the VPC ID from `state.env` into the search box so only your resources show.

`provision.sh` prints a 📸 line at each point where a screenshot becomes possible, and keeps a running list in `screenshots-todo.txt`.

| # | File name | When | Where in the console | What must be visible |
|---|---|---|---|---|
| 1 | `01_vpc.png` | After Step 1 | **VPC → Your VPCs** | `<name>-vpc`, CIDR `10.0.0.0/16`, state Available |
| 2 | `02_subnets.png` | After Step 1 | **VPC → Subnets**, filtered by the VPC | 4 subnets: `public-a 10.0.1.0/24` and `private-a 10.0.3.0/24` in **us-east-1a**, `public-b 10.0.2.0/24` and `private-b 10.0.4.0/24` in **us-east-1b** |
| 3 | `03_route_tables.png` | After Step 1 | **VPC → Route tables**: select `<name>-public-rt` → **Routes** tab, then `<name>-main-private-rt` → **Routes** tab (two shots or one each) | Public (custom): `0.0.0.0/0 → igw-…`; Main: `0.0.0.0/0 → nat-…`, **Main = Yes** |
| 4 | `04_internet_gateway.png` | After Step 1 | **VPC → Internet gateways** | `<name>-igw`, state **Attached** to your VPC |
| 5 | `05_nat_gateway.png` | After Step 1 | **VPC → NAT gateways** | `<name>-nat`, state **Available**, in `public-a`, with its Elastic IP |
| 6 | `06_security_groups.png` | After Step 4 | **EC2 → Security Groups** → each group → **Inbound rules** | `web-sg`: 80 and 443 from `0.0.0.0/0`, 22 from your IP. `db-sg`: 3306 and 22 **from web-sg** only |
| 7 | `07_ec2_instances.png` | After Step 3 | **EC2 → Instances** | `<name>-wordpress-web` (public subnet, public IP) and `<name>-mariadb-server` (private subnet, `10.0.3.10`, **no** public IP), both Running, `t2.micro`, Amazon Linux 2 |
| 8 | `08_elastic_ip.png` | After Step 7 | **EC2 → Elastic IPs** | `<name>-wordpress-eip` associated with the web instance |
| 9 | `09_terminal_verify.png` | After `./verify.sh` | Your terminal | The PASS lines, especially "Private DB server reached through the web server" and "Web server logs into MariaDB on 10.0.3.10" |
| 10 | `10_wordpress_install.png` | Step 9 | Browser at `http://<Elastic IP>/` | WordPress "Welcome" install page (proves web ↔ DB connection works) |
| 11 | `11_wordpress_blog.png` | Step 9, after the wizard | Browser at `http://<Elastic IP>/` (or your Route 53 name) | Your live blog with the address bar showing |
| 11b | `11b_route53_record.png` | Step 8 (only if you used a hosted zone) | **Route 53 → Hosted zones → your zone** | A record `blog.<domain>` → the Elastic IP |
| 12 | `12_cleanup.png` (optional) | After `./teardown.sh` | **VPC → Your VPCs** | Your VPC is gone |

Tip: the **VPC → Your VPCs → (select VPC) → Resource map** tab shows the subnets, route tables, IGW and NAT in a single picture. It's a good extra shot for #1–#5.
