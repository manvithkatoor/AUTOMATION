# Architecture and workflow

## Components
1. **Cron** triggers the script before and after business hours.
2. **Linux host** runs Bash and AWS CLI.
3. **AWS credential chain** supplies credentials from an approved role/profile; no secrets are stored in the repository.
4. **EC2 API** returns instance metadata and receives start/stop requests.
5. **EC2 tags** control opt-in, environment eligibility, critical status and temporary exceptions.
6. **Daily log** records previews, skips, successful requests and errors.

## Start flow
Cron invokes `--action start`. The script discovers `AutoSchedule=true` instances in running/stopped states, checks the Environment allowlist, excludes critical instances and active exceptions, then requests start only for stopped instances.

## Stop flow
The same safeguards apply, but a stop request is submitted only for running instances.

## Operational safeguards
- Dry-run is the default; `--apply` is an explicit change gate.
- Production is excluded by the allowlist.
- Missing or unknown environment tags are skipped.
- Invalid exception dates are skipped for manual review.
- An API request being accepted does not prove the instance has reached its final state; verify state after execution.
- Cron uses the Linux host's timezone.
- IAM should be least-privilege and restricted to approved nonproduction resources/tags.

At larger scale, AWS Instance Scheduler, EventBridge Scheduler or Systems Manager may provide more centralized scheduling. This repository demonstrates the Bash/AWS CLI approach.
