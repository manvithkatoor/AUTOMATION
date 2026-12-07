#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
CONFIG_FILE="${REPO_ROOT}/config/scheduler.conf"
[[ -f "${CONFIG_FILE}" ]] || { echo "ERROR: Missing ${CONFIG_FILE}" >&2; exit 1; }
# shellcheck source=../config/scheduler.conf
source "${CONFIG_FILE}"

ACTION=""
APPLY=false
TODAY="$(date +%F)"
LOG_PATH="${REPO_ROOT}/${LOG_DIR}"
mkdir -p "${LOG_PATH}"
LOG_FILE="${LOG_PATH}/ec2-scheduler-$(date +%F).log"

log() { printf '[%s] %s\\n' "$(date '+%F %T %Z')" "$*" | tee -a "${LOG_FILE}"; }

usage() {
  cat <<'HELP'
Usage: ec2_scheduler.sh --action start|stop [--apply] [--region REGION] [--profile PROFILE]
Without --apply, the script performs a dry-run and makes no EC2 changes.
HELP
}

while (($#)); do
  case "$1" in
    --action) [[ $# -ge 2 ]] || { echo "Missing --action value" >&2; exit 2; }; ACTION="$2"; shift 2 ;;
    --apply) APPLY=true; shift ;;
    --region) [[ $# -ge 2 ]] || { echo "Missing --region value" >&2; exit 2; }; AWS_REGION="$2"; shift 2 ;;
    --profile) [[ $# -ge 2 ]] || { echo "Missing --profile value" >&2; exit 2; }; AWS_PROFILE="$2"; shift 2 ;;
    --help|-h) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage; exit 2 ;;
  esac
done

[[ "${ACTION}" == "start" || "${ACTION}" == "stop" ]] || { echo "Specify --action start or --action stop" >&2; usage; exit 2; }
for c in aws date tee; do command -v "$c" >/dev/null 2>&1 || { echo "Missing command: $c" >&2; exit 1; }; done

AWS_ARGS=(--region "${AWS_REGION}")
[[ -z "${AWS_PROFILE}" ]] || AWS_ARGS+=(--profile "${AWS_PROFILE}")
log "Action=${ACTION}; mode=$([[ "${APPLY}" == true ]] && echo APPLY || echo DRY-RUN); region=${AWS_REGION}"

if ! ROWS="$(aws "${AWS_ARGS[@]}" ec2 describe-instances \
  --filters "Name=tag:${AUTO_SCHEDULE_TAG_KEY},Values=${AUTO_SCHEDULE_TAG_VALUE}" \
            "Name=instance-state-name,Values=running,stopped" \
  --query 'Reservations[].Instances[].[InstanceId,State.Name,Tags[?Key==`Environment`].Value|[0],Tags[?Key==`Critical`].Value|[0],Tags[?Key==`ScheduleExceptionUntil`].Value|[0]]' \
  --output text 2>&1)"; then
  log "ERROR: describe-instances failed: ${ROWS}"
  exit 1
fi

if [[ -z "${ROWS}" ]]; then log "No eligible-state instances matched AutoSchedule tag."; exit 0; fi

processed=0; skipped=0; failed=0
while IFS=$'\\t' read -r iid state env critical exception; do
  [[ -n "${iid:-}" && "${iid}" != "None" ]] || continue
  env="${env:-None}"; critical="${critical:-None}"; exception="${exception:-None}"

  allowed=false
  for candidate in "${ENVIRONMENTS[@]}"; do
    [[ "${env}" == "${candidate}" ]] && allowed=true
  done
  if [[ "${allowed}" != true ]]; then log "SKIP ${iid}: environment '${env}' is not allowlisted."; ((skipped+=1)); continue; fi
  if [[ "${critical,,}" == "true" ]]; then log "SKIP ${iid}: Critical=true."; ((skipped+=1)); continue; fi

  if [[ "${exception}" != "None" && -n "${exception}" ]]; then
    if [[ "${exception}" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
      if [[ "${TODAY}" < "${exception}" || "${TODAY}" == "${exception}" ]]; then
        log "SKIP ${iid}: exception active through ${exception}."; ((skipped+=1)); continue
      fi
    else
      log "SKIP ${iid}: invalid exception date '${exception}'; manual review required."; ((skipped+=1)); continue
    fi
  fi

  if [[ "${ACTION}" == "start" && "${state}" != "stopped" ]]; then log "SKIP ${iid}: state=${state}; start requires stopped."; ((skipped+=1)); continue; fi
  if [[ "${ACTION}" == "stop" && "${state}" != "running" ]]; then log "SKIP ${iid}: state=${state}; stop requires running."; ((skipped+=1)); continue; fi

  if [[ "${APPLY}" != true ]]; then log "DRY-RUN: would ${ACTION} ${iid} (Environment=${env})."; ((processed+=1)); continue; fi
  if [[ "${ACTION}" == "start" ]]; then
    if aws "${AWS_ARGS[@]}" ec2 start-instances --instance-ids "${iid}" >/dev/null; then log "SUCCESS: start request submitted for ${iid}."; ((processed+=1)); else log "ERROR: start failed for ${iid}."; ((failed+=1)); fi
  else
    if aws "${AWS_ARGS[@]}" ec2 stop-instances --instance-ids "${iid}" >/dev/null; then log "SUCCESS: stop request submitted for ${iid}."; ((processed+=1)); else log "ERROR: stop failed for ${iid}."; ((failed+=1)); fi
  fi
done <<< "${ROWS}"

log "Summary: processed=${processed}, skipped=${skipped}, failed=${failed}."
[[ "${failed}" -eq 0 ]]
