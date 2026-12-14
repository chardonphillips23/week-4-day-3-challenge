#!/usr/bin/env bash
# Checks the running stack and appends the results to cli_execution_log.txt as evidence.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck disable=SC1091
source ./state.env
export AWS_DEFAULT_REGION="$REGION" AWS_PAGER=""
KEY_FILE="./${KEY_NAME}.pem"
LOG=./cli_execution_log.txt
SSH="ssh -i $KEY_FILE -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10"

run() { # log a shell command and its output
  { echo "===== $(date -u +%Y-%m-%dT%H:%M:%SZ) ====="; echo "\$ $1"; } >> "$LOG"
  out="$(eval "$1" 2>&1)"; rc=$?
  { echo "$out"; echo "[exit $rc]"; echo; } >> "$LOG"
  echo "\$ $1"; echo "$out"; echo
  return $rc
}
pass=0; fail=0
check() { if run "$2"; then echo "PASS: $1"; pass=$((pass+1)); else echo "FAIL: $1"; fail=$((fail+1)); fi; echo; }

check "NAT gateway available" \
  "aws ec2 describe-nat-gateways --nat-gateway-ids $NAT_ID --query 'NatGateways[0].State' --output text | grep -x available"
check "Both instances running" \
  "aws ec2 describe-instances --instance-ids $WEB_INSTANCE $DB_INSTANCE --query 'Reservations[].Instances[].[Tags[?Key==\`Name\`]|[0].Value,State.Name,PrivateIpAddress,PublicIpAddress]' --output text | tee /dev/stderr | grep -c running | grep -x 2"
check "DB server has NO public IP" \
  "test \"\$(aws ec2 describe-instances --instance-ids $DB_INSTANCE --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)\" = None"
check "Elastic IP is on the web server" \
  "aws ec2 describe-addresses --allocation-ids $WEB_EIP_ALLOC --query 'Addresses[0].InstanceId' --output text | grep -x $WEB_INSTANCE"
check "WordPress answers over HTTP on the Elastic IP" \
  "curl -sS -o /dev/null -w '%{http_code} %{redirect_url}\n' -L --max-redirs 0 http://$WEB_EIP/ | grep -E '^(200|302)'"
check "Web server setup finished" \
  "$SSH ec2-user@$WEB_EIP 'sudo tail -n 1 /var/log/wordpress-web-setup.log; systemctl is-active httpd; php -v | head -1'"
check "Private DB server reached through the web server (ProxyJump); MariaDB running" \
  "$SSH -J ec2-user@$WEB_EIP ec2-user@10.0.3.10 'sudo tail -n 1 /var/log/wordpress-db-setup.log; systemctl is-active mariadb'"
check "Private DB server reaches the internet through the NAT gateway" \
  "$SSH -J ec2-user@$WEB_EIP ec2-user@10.0.3.10 'curl -sS -m 10 https://checkip.amazonaws.com' | grep -x \"\$(aws ec2 describe-addresses --allocation-ids $NAT_EIP_ALLOC --query 'Addresses[0].PublicIp' --output text)\""
check "Web server logs into MariaDB on 10.0.3.10 with the WordPress user" \
  "$SSH ec2-user@$WEB_EIP \"mysql -h 10.0.3.10 -u wordpressuser -p\$(sed -n 's/DB_PASSWORD=//p' db-password.secret) -e 'SHOW DATABASES;'\" | grep -x wordpress"
if [ -n "${RECORD_NAME:-}" ]; then
  check "Route 53 record resolves to the Elastic IP" \
    "aws route53 test-dns-answer --hosted-zone-id $HOSTED_ZONE_ID --record-name $RECORD_NAME --record-type A --query RecordData --output text | grep -x $WEB_EIP"
fi

echo "== $pass passed, $fail failed"
[ "$fail" -eq 0 ]
