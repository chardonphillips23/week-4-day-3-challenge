# Screenshot guide: Week 4 Day 3 IPAM challenge

**How:** press `Cmd + Shift + 4`, then `Spacebar`, and click the Chrome window. Save each file into [`screenshots/`](screenshots/) with the name below, then:

```bash
cd ~/Desktop/week-4-day-3-challenge && git add screenshots && git commit -m "Add screenshots" && git push
```

Take all of these **before** running the cleanup commands in the README.

| # | File name | Where to go | What must be visible |
|---|---|---|---|
| ✅ | `Screenshot 1 for week 4 day 3 challenge 1.png` | Already taken: IPAM → Resources | Full pool → VPC → subnet hierarchy |
| 1 | `01_vpc_ipam_discovered.png` | IPAM console (**us-east-1**) → **Resources**, search `vpc-0d8eca7b241fbade6` | `tutorial-vpc`, region **us-west-2**, **Compliant**, Managed |
| 2 | `02_resource_planning_pool_provisioned.png` | IPAM → **Pools** → `Resource-planning-pool` → **CIDRs** tab | `10.0.0.0/20`, state **Provisioned** |
| 3 | `03_subnet_pools_provisioned.png` | IPAM → **Pools** (expand Resource-planning-pool) | `dev-subnet-pool` `10.0.0.0/24` and `prod-subnet-pool` `10.0.1.0/24`, both **Create complete** |
| 4 | `04_vpc_subnets.png` | VPC console, region **us-west-2 (Oregon)** → **Subnets**, filter VPC `tutorial-vpc` | `dev-tutorial-subnet` `10.0.0.0/28` and `prod-tutorial-subnet` `10.0.1.0/28` |
| 5 | `05_cleanup_done.png` *(after cleanup)* | VPC console (us-west-2) → **Your VPCs** | `tutorial-vpc` no longer listed |
