# Automation 2: Automated Nonproduction EC2 Scheduling

## Objective
Schedule approved Development, QA and UAT EC2 instances to start before working hours and stop after working hours, reducing avoidable nonproduction compute runtime.

## Repository contents
- `scripts/ec2_scheduler.sh` — Bash/AWS CLI scheduler
- `config/scheduler.conf` — region, tag keys, environment allowlist and log settings
- `docs/architecture.md` — workflow and safety design
- `logs/` — runtime logs (log files are ignored by Git)

## Tagging convention

| Tag | Example | Meaning |
|---|---|---|
| `AutoSchedule` | `true` | Explicitly opt in |
| `Environment` | `Development`, `QA`, `UAT` | Must match allowlist |
| `Critical` | `false` | `true` is excluded |
| `ScheduleExceptionUntil` | `2026-12-15` | Optional inclusive exception date |

Production is not in the default allowlist. Instances without the required opt-in and environment tags are not managed.

## Prerequisites
- Linux with Bash
- AWS CLI installed and configured
- Approved least-privilege AWS identity that can describe EC2 instances and start/stop only intended nonproduction resources
- Tags applied according to the convention above

Do not store AWS keys in this repository or configuration file.

## Usage

From the repository root:

```bash
chmod +x scripts/ec2_scheduler.sh

# Safe preview (dry-run is the default)
./scripts/ec2_scheduler.sh --action start
./scripts/ec2_scheduler.sh --action stop

# Submit actual EC2 start/stop requests only after reviewing the preview
./scripts/ec2_scheduler.sh --action start --apply
./scripts/ec2_scheduler.sh --action stop --apply
```

Optional overrides: `--region REGION`, `--profile PROFILE`. Run `--help` for details.

## Cron example

These entries run Monday-Friday using the Linux host's local timezone:

```cron
30 8 * * 1-5 /absolute/path/Automation-2-EC2-Scheduling/scripts/ec2_scheduler.sh --action start --apply
30 19 * * 1-5 /absolute/path/Automation-2-EC2-Scheduling/scripts/ec2_scheduler.sh --action stop --apply
```

Confirm the host timezone before scheduling (`timedatectl`). Cron triggers at these times; the script's `START_TIME` and `STOP_TIME` settings are documentation/configuration references, not a replacement for cron.

## Safety controls
1. Dry-run is the default; `--apply` is required to make changes.
2. Only `AutoSchedule=true` instances are considered.
3. Only allowlisted nonproduction environments are eligible.
4. `Critical=true` instances are excluded.
5. Active or malformed exception dates are skipped for manual review.
6. Only stopped instances are started; only running instances are stopped.
7. Production is excluded by the default allowlist.

The script submits state-change requests; verify final instance states separately. Stopping an instance can interrupt workloads. EBS volumes, snapshots, Elastic IPs and other attached resources may still incur charges.

## Portfolio/interview note
This repository is a portfolio implementation of the proposed automation. Unless you have actually deployed and tested it in an AWS account, describe it as a project you developed/designed—not as a production deployment or as having delivered measured savings. No real AWS execution or cost savings are claimed here.
