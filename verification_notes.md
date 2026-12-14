# Week 4 Day 3 – AWS IPAM & Subnets: Verification Notes

_Generated 2026-12-12. Full command/output log: `cli_execution_log.txt`._

## Environment
| Item | Value |
|---|---|
| AWS Account ID | `388691194728` |
| Lab region (VPC, subnets, pool locale) | **`us-west-2` (US West – Oregon)** |
| IPAM | `ipam-00900741cf4d8705e` ("cams-ipam", Advanced tier, home region `us-east-1`) |
| IPAM Private Default Scope | `ipam-scope-0f9edf104837a4e7f` |

### Deviations from the lab instructions
- **Region:** `us-east-1` (16/16) and `us-east-2` (5/5) were at their VPC quotas, so the lab ran in `us-west-2`.
- **IPAM:** the `us-west-2` IPAM (`stuart-ipam-1`) is Free tier and does not support resource discovery/planning pools. Instead, `us-west-2` was **added as an operating region of `cams-ipam`** (home `us-east-1`). Pools are managed from `us-east-1` with locale `us-west-2`.
- **Subnet pools:** AWS requires child pools of a resource planning pool to also pass `--source-resource` for the same VPC, so that flag was added to both `create-ipam-pool` commands in Step 3.

## Resources
| Resource | ID | CIDR | State |
|---|---|---|---|
| `tutorial-vpc` | `vpc-0d8eca7b241fbade6` | `10.0.0.0/20` | Discovered in IPAM, managed by Resource-planning-pool |
| `Resource-planning-pool` | `ipam-pool-06cb948b473652d9e` | `10.0.0.0/20` | `create-complete`, CIDR `provisioned` |
| `dev-subnet-pool` | `ipam-pool-079b7bf79c203cf39` | `10.0.0.0/24` | `create-complete`, CIDR `provisioned` |
| `prod-subnet-pool` | `ipam-pool-07982d91bd0b87a6e` | `10.0.1.0/24` | `create-complete`, CIDR `provisioned` |
| `dev-tutorial-subnet` | `subnet-05400eae5e4d8bc1d` | `10.0.0.0/28` (us-west-2c) | Allocated from dev-subnet-pool, managed |
| `prod-tutorial-subnet` | `subnet-0e6d4223781a13fd1` | `10.0.1.0/28` (us-west-2c) | Allocated from prod-subnet-pool, managed |

Hierarchy: `Resource-planning-pool (10.0.0.0/20 → tutorial-vpc)` → `dev-subnet-pool (10.0.0.0/24)` → `dev-tutorial-subnet (10.0.0.0/28)` and `prod-subnet-pool (10.0.1.0/24)` → `prod-tutorial-subnet (10.0.1.0/28)`.

## Manual Screenshot Checklist
Take each with macOS **`Cmd + Shift + 4`, then `Spacebar`**, click the Chrome window, and save into `~/Desktop/week-4-day-3-challenge/`.

> Console region: select **US West (Oregon) / us-west-2** for the VPC console. The IPAM console is global to the IPAM; if it asks, use **US East (N. Virginia) / us-east-1** (cams-ipam's home region) and filter/locale by `us-west-2`.

- [ ] `01_vpc_ipam_discovered.png` — IPAM Console > **Resources**: `tutorial-vpc` (`vpc-0d8eca7b241fbade6`, region us-west-2) discovered
- [ ] `02_resource_planning_pool_provisioned.png` — IPAM Console > **Pools** > `Resource-planning-pool` > **CIDRs** tab: `10.0.0.0/20` = `Provisioned`
- [ ] `03_subnet_pools_provisioned.png` — IPAM Console > **Pools**: `dev-subnet-pool` (`10.0.0.0/24`) and `prod-subnet-pool` (`10.0.1.0/24`)
- [ ] `04_subnets_and_ipam_hierarchy.png` — VPC Console (us-west-2) > **Subnets** filtered by `tutorial-vpc`, and IPAM Console > **Resources** showing both `/28` subnets under their pools

## Cleanup
_Pending — runs after screenshots are taken._
