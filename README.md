# Week 4 Day 3 Challenges

| Challenge | Topic | Where |
|---|---|---|
| 1 | Subnets and CIDR with Amazon VPC IPAM | this page (below) |
| 2 | WordPress on a custom VPC (public web server, private DB, NAT, Elastic IP, Route 53) | [`challenge-2-vpc-wordpress/`](challenge-2-vpc-wordpress/), screenshot list in [`SCREENSHOTS.md`](challenge-2-vpc-wordpress/SCREENSHOTS.md) |

---

# Challenge 1: Subnets and CIDR with Amazon VPC IPAM

Plan VPC IP address space with Amazon VPC IP Address Manager (IPAM): discover a VPC, create a
resource planning pool for its CIDR, split that into dev and prod subnet pools, then allocate
`/28` subnets from each pool.

Challenge brief: `Module01-Systems/Week04-Deployment/additional_resources/subnets-and-cidr/challenge-1-subnets-and-cidr.md`

## What I built

```
Resource-planning-pool   10.0.0.0/20   → source: tutorial-vpc (vpc-0d8eca7b241fbade6)
├── dev-subnet-pool      10.0.0.0/24
│   └── dev-tutorial-subnet   10.0.0.0/28   (subnet-05400eae5e4d8bc1d, us-west-2c)
└── prod-subnet-pool     10.0.1.0/24
    └── prod-tutorial-subnet  10.0.1.0/28   (subnet-0e6d4223781a13fd1, us-west-2c)
```

| Step | Resource | ID | CIDR | Result |
|---|---|---|---|---|
| 1. Create a VPC | `tutorial-vpc` | `vpc-0d8eca7b241fbade6` | `10.0.0.0/20` | Discovered by IPAM, managed, compliant |
| 2. Resource planning pool | `Resource-planning-pool` | `ipam-pool-06cb948b473652d9e` | `10.0.0.0/20` | `create-complete`, CIDR provisioned |
| 3. Subnet pools | `dev-subnet-pool` | `ipam-pool-079b7bf79c203cf39` | `10.0.0.0/24` | `create-complete`, CIDR provisioned |
| 3. Subnet pools | `prod-subnet-pool` | `ipam-pool-07982d91bd0b87a6e` | `10.0.1.0/24` | `create-complete`, CIDR provisioned |
| 4. Subnets | `dev-tutorial-subnet` | `subnet-05400eae5e4d8bc1d` | `10.0.0.0/28` | Allocated from dev pool, compliant |
| 4. Subnets | `prod-tutorial-subnet` | `subnet-0e6d4223781a13fd1` | `10.0.1.0/28` | Allocated from prod pool, compliant |

## Changes from the written steps

- **Region:** `us-east-1` and `us-east-2` were at their VPC quota, so the VPC and subnets are in **`us-west-2` (Oregon)**.
- **IPAM:** the IPAM in `us-west-2` is Free tier, which does not support resource planning pools. I added
  `us-west-2` as an operating region of the Advanced-tier IPAM (`ipam-00900741cf4d8705e`, home `us-east-1`)
  and created the pools there with locale `us-west-2`.
- **Subnet pools:** AWS requires child pools of a resource planning pool to also pass `--source-resource`
  for the same VPC, so both `create-ipam-pool` commands in Step 3 include that flag.

## Evidence

- [`Screenshot 1 for week 4 day 3 challenge 1.png`](Screenshot%201%20for%20week%204%20day%203%20challenge%201.png):
  IPAM console → Resources, filtered to `tutorial-vpc`, showing the full hierarchy
  (planning pool → VPC → dev/prod subnet pools → `/28` subnets), all **Compliant**.
- [`cli_execution_log.txt`](cli_execution_log.txt): every AWS CLI command run, with its full output and exit code.
- [`verification_notes.md`](verification_notes.md): environment details, resource IDs and the screenshot checklist.

Final verification from the log (`aws ec2 get-ipam-resource-cidrs`, filtered by the VPC):

```
|  10.0.0.0/20|  managed |  tutorial-vpc         |  ipam-pool-06cb948b473652d9e  |  vpc-0d8eca7b241fbade6    |  vpc     |
|  10.0.1.0/28|  managed |  prod-tutorial-subnet |  ipam-pool-07982d91bd0b87a6e  |  subnet-0e6d4223781a13fd1 |  subnet  |
|  10.0.0.0/28|  managed |  dev-tutorial-subnet  |  ipam-pool-079b7bf79c203cf39  |  subnet-05400eae5e4d8bc1d |  subnet  |
```

## Cleanup (Step 5)

Run after screenshots are done, in this order:

```bash
aws ec2 delete-subnet --region us-west-2 --subnet-id subnet-05400eae5e4d8bc1d
aws ec2 delete-subnet --region us-west-2 --subnet-id subnet-0e6d4223781a13fd1
aws ec2 delete-ipam-pool --region us-east-1 --ipam-pool-id ipam-pool-079b7bf79c203cf39 --cascade
aws ec2 delete-ipam-pool --region us-east-1 --ipam-pool-id ipam-pool-07982d91bd0b87a6e --cascade
aws ec2 delete-ipam-pool --region us-east-1 --ipam-pool-id ipam-pool-06cb948b473652d9e --cascade
aws ec2 delete-vpc --region us-west-2 --vpc-id vpc-0d8eca7b241fbade6
```

## Takeaways

- IPAM pools let you plan CIDR space top-down (VPC → environment pools → subnets) so dev and prod never overlap.
- A resource planning pool is tied to one VPC; its child pools must reference the same VPC.
- Allocating subnets by netmask length (`--ipv4-netmask-length 28`) lets IPAM pick the next free block instead of hand-picking CIDRs.
