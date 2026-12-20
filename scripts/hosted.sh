#!/usr/bin/env bash
# Manage the hosted demo on AWS App Runner (see "Deploy to AWS App Runner" in README.md).
#
#   scripts/hosted.sh status   # state and URL
#   scripts/hosted.sh pause    # stop compute billing; the URL stays reserved
#   scripts/hosted.sh resume   # bring it back, wait until RUNNING, check /health
#   scripts/hosted.sh codes    # print the simulator access code and the dev-controls code
#
# A paused service has no compute charges. Resuming starts a fresh instance, which loads the demo
# seed, so every resume starts with clean demo data. Never prints the MCP Bearer token.
#
# Env: STACK (default nuvio-remit, also the service name), AWS_REGION (default us-east-1),
# AWS_PROFILE (optional).
set -euo pipefail

STACK="${STACK:-nuvio-remit}"
export AWS_REGION="${AWS_REGION:-us-east-1}"

# The Windows installer puts aws.exe here; a shell opened before the install doesn't have it on PATH.
if command -v aws >/dev/null 2>&1; then
  AWS=aws
elif [ -n "${LOCALAPPDATA:-}" ] && [ -x "$(cygpath -u "$LOCALAPPDATA" 2>/dev/null)/Programs/Amazon/AWSCLIV2/aws.exe" ]; then
  AWS="$(cygpath -u "$LOCALAPPDATA")/Programs/Amazon/AWSCLIV2/aws.exe"
elif [ -x "/c/Program Files/Amazon/AWSCLIV2/aws.exe" ]; then
  AWS="/c/Program Files/Amazon/AWSCLIV2/aws.exe"
else
  echo "AWS CLI not found. Install it (Windows: winget install Amazon.AWSCLI) and run 'aws login'." >&2
  exit 1
fi

aws_() { "$AWS" "$@"; }

service_arn() {
  local arn
  arn=$(aws_ apprunner list-services \
    --query "ServiceSummaryList[?ServiceName=='${STACK}'].ServiceArn | [0]" --output text)
  if [ -z "$arn" ] || [ "$arn" = "None" ]; then
    echo "No App Runner service named '${STACK}' in ${AWS_REGION}." >&2
    exit 1
  fi
  printf '%s' "$arn" | tr -d '\r'
}

status_of() { aws_ apprunner describe-service --service-arn "$1" --query Service.Status --output text | tr -d '\r'; }
url_of() { aws_ apprunner describe-service --service-arn "$1" --query Service.ServiceUrl --output text | tr -d '\r'; }

wait_for() {
  # Waits until the service leaves OPERATION_IN_PROGRESS; fails unless it ends in $2.
  local arn="$1" want="$2" s i
  for i in $(seq 1 90); do
    s=$(status_of "$arn")
    [ "$s" != "OPERATION_IN_PROGRESS" ] && break
    echo "  [$i] $s"
    sleep 10
  done
  if [ "$s" != "$want" ]; then
    echo "Service is $s, expected $want." >&2
    exit 1
  fi
}

cmd="${1:-status}"
case "$cmd" in
  status)
    arn=$(service_arn)
    echo "Service: ${STACK} (${AWS_REGION})"
    echo "Status:  $(status_of "$arn")"
    echo "URL:     https://$(url_of "$arn")"
    ;;
  pause)
    arn=$(service_arn)
    s=$(status_of "$arn")
    if [ "$s" = "PAUSED" ]; then echo "Already paused."; exit 0; fi
    [ "$s" = "RUNNING" ] || { echo "Service is $s; can only pause from RUNNING." >&2; exit 1; }
    aws_ apprunner pause-service --service-arn "$arn" >/dev/null
    echo "Pausing ${STACK}..."
    wait_for "$arn" PAUSED
    echo "Paused. No compute charges until you resume."
    ;;
  resume)
    arn=$(service_arn)
    s=$(status_of "$arn")
    if [ "$s" = "PAUSED" ]; then
      aws_ apprunner resume-service --service-arn "$arn" >/dev/null
      echo "Resuming ${STACK} (usually 2-5 minutes)..."
      wait_for "$arn" RUNNING
    elif [ "$s" != "RUNNING" ]; then
      echo "Service is $s; can only resume from PAUSED." >&2
      exit 1
    else
      echo "Already running."
    fi
    url="https://$(url_of "$arn")"
    if curl -fsS --max-time 20 "${url}/health" >/dev/null; then
      echo "Healthy: ${url}"
    else
      echo "Running, but ${url}/health did not answer yet; try again in a minute." >&2
      exit 1
    fi
    ;;
  codes)
    for name in sim-access-code dev-controls-code; do
      v=$(aws_ secretsmanager get-secret-value --secret-id "${STACK}/${name}" \
        --query SecretString --output text | tr -d '\r')
      echo "${name}: ${v}"
    done
    ;;
  *)
    echo "Usage: scripts/hosted.sh status|pause|resume|codes" >&2
    exit 2
    ;;
esac
