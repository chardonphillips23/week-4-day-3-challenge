#!/usr/bin/env bash
# Deletes everything provision.sh created (IDs read from state.env), in dependency order.
# The NAT gateway and Elastic IPs are billed hourly, so run this once your screenshots are done.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
[ -f state.env ] || { echo "No state.env: nothing to tear down." >&2; exit 1; }
# shellcheck disable=SC1091
source ./state.env
export AWS_DEFAULT_REGION="$REGION" AWS_PAGER=""
LOG=./cli_execution_log.txt
echo "# --- Teardown ---" >> "$LOG"

step() { # log and run; keep going on errors so a partial stack can still be cleaned
  { echo "===== $(date -u +%Y-%m-%dT%H:%M:%SZ) ====="; echo "\$ aws $*"; } >> "$LOG"
  out="$(aws "$@" 2>&1)"; rc=$?
  { echo "$out"; echo "[exit $rc]"; echo; } >> "$LOG"
  [ $rc -eq 0 ] && echo "ok:   aws $1 $2" || { echo "FAIL: aws $*"; echo "$out"; }
}

if [ -n "${RECORD_NAME:-}" ] && [ -n "${WEB_EIP:-}" ]; then
  CHANGE=$(printf '{"Changes":[{"Action":"DELETE","ResourceRecordSet":{"Name":"%s","Type":"A","TTL":300,"ResourceRecords":[{"Value":"%s"}]}}]}' "$RECORD_NAME" "$WEB_EIP")
  step route53 change-resource-record-sets --hosted-zone-id "$HOSTED_ZONE_ID" --change-batch "$CHANGE"
fi
[ -n "${WEB_EIP_ALLOC:-}" ] && {
  ASSOC=$(aws ec2 describe-addresses --allocation-ids "$WEB_EIP_ALLOC" --query 'Addresses[0].AssociationId' --output text 2>/dev/null)
  [ -n "$ASSOC" ] && [ "$ASSOC" != None ] && step ec2 disassociate-address --association-id "$ASSOC"
}
IDS="${WEB_INSTANCE:-} ${DB_INSTANCE:-}"
if [ -n "${IDS// /}" ]; then
  # shellcheck disable=SC2086
  step ec2 terminate-instances --instance-ids $IDS
  echo "      waiting for instances to terminate..."
  # shellcheck disable=SC2086
  step ec2 wait instance-terminated --instance-ids $IDS
fi
[ -n "${WEB_EIP_ALLOC:-}" ] && step ec2 release-address --allocation-id "$WEB_EIP_ALLOC"
if [ -n "${NAT_ID:-}" ]; then
  step ec2 delete-nat-gateway --nat-gateway-id "$NAT_ID"
  echo "      waiting for NAT gateway to delete..."
  step ec2 wait nat-gateway-deleted --nat-gateway-ids "$NAT_ID"
fi
[ -n "${NAT_EIP_ALLOC:-}" ] && step ec2 release-address --allocation-id "$NAT_EIP_ALLOC"
[ -n "${KEY_NAME:-}" ] && step ec2 delete-key-pair --key-name "$KEY_NAME"
[ -n "${DB_SG:-}" ]  && step ec2 delete-security-group --group-id "$DB_SG"
[ -n "${WEB_SG:-}" ] && step ec2 delete-security-group --group-id "$WEB_SG"
for s in ${PUB_A:-} ${PUB_B:-} ${PRIV_A:-} ${PRIV_B:-}; do step ec2 delete-subnet --subnet-id "$s"; done
[ -n "${PUB_RT:-}" ] && step ec2 delete-route-table --route-table-id "$PUB_RT"
if [ -n "${IGW_ID:-}" ]; then
  step ec2 detach-internet-gateway --internet-gateway-id "$IGW_ID" --vpc-id "$VPC_ID"
  step ec2 delete-internet-gateway --internet-gateway-id "$IGW_ID"
fi
[ -n "${VPC_ID:-}" ] && step ec2 delete-vpc --vpc-id "$VPC_ID"   # also removes the main route table

if aws ec2 describe-vpcs --vpc-ids "${VPC_ID:-none}" >/dev/null 2>&1; then
  echo "VPC still exists: check the FAIL lines above, fix, and run teardown.sh again."
  exit 1
fi
mv state.env "state.env.deleted-$(date +%Y%m%d%H%M%S)"
rm -f "./${KEY_NAME}.pem" ./db-password.secret
echo "All resources deleted. 📸 Optional: screenshot the empty VPC list as cleanup proof (SCREENSHOTS.md #12)."
