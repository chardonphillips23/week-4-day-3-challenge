#!/usr/bin/env bash
# Week 4 Day 3 Challenge 2: WordPress on a custom VPC (AWS CLI version of the console steps).
#
#   VPC  <name>-vpc  10.0.0.0/16
#   ├── public-a   10.0.1.0/24  (AZ a)  ─┐ custom route table: 0.0.0.0/0 → internet gateway
#   ├── public-b   10.0.2.0/24  (AZ b)  ─┘   web server (Apache/PHP/WordPress) + Elastic IP, NAT gateway
#   ├── private-a  10.0.3.0/24  (AZ a)  ─┐ main route table:   0.0.0.0/0 → NAT gateway
#   └── private-b  10.0.4.0/24  (AZ b)  ─┘   database server (MariaDB) at 10.0.3.10
#
# Usage:   OWNER=chardon ./provision.sh
# Options (environment variables):
#   OWNER           your name, used in every Name tag              (default: chardon)
#   REGION          AWS region                                     (default: us-east-1, as the brief asks)
#   INSTANCE_TYPE   EC2 type                                       (default: t2.micro)
#   AMI_ID          override the AMI (default: latest Amazon Linux 2 from SSM)
#   SSH_CIDR        who may SSH to the web server                  (default: your current public IP /32)
#   HOSTED_ZONE_ID  Route 53 hosted zone for Step 8                (optional)
#   RECORD_NAME     e.g. blog.example.org                           (optional, needs HOSTED_ZONE_ID)
#
# Every ID created is written to ./state.env so teardown.sh can delete exactly these resources.
# Every command and its output is appended to ./cli_execution_log.txt as evidence.
set -euo pipefail
cd "$(dirname "$0")"

OWNER="${OWNER:-chardon}"
REGION="${REGION:-us-east-1}"
INSTANCE_TYPE="${INSTANCE_TYPE:-t2.micro}"
AZ_A="${REGION}a"
AZ_B="${REGION}b"
VPC_CIDR="10.0.0.0/16"
PUB_A_CIDR="10.0.1.0/24";  PUB_B_CIDR="10.0.2.0/24"
PRIV_A_CIDR="10.0.3.0/24"; PRIV_B_CIDR="10.0.4.0/24"
DB_PRIVATE_IP="10.0.3.10"
DB_NAME="wordpress"
DB_USER="wordpressuser"
KEY_NAME="${OWNER}-wordpress-key"
KEY_FILE="./${KEY_NAME}.pem"
STATE=./state.env
LOG=./cli_execution_log.txt
export AWS_DEFAULT_REGION="$REGION" AWS_PAGER=""

if [ -f "$STATE" ]; then
  echo "state.env already exists: a previous run created resources. Run ./teardown.sh first (or delete state.env if they are gone)." >&2
  exit 1
fi

# Run an AWS CLI command, log it with its output, and print the output.
aws_log() {
  local out rc
  { echo "===== $(date -u +%Y-%m-%dT%H:%M:%SZ) ====="; echo "\$ aws $*"; } >> "$LOG"
  set +e; out="$(aws "$@" 2>&1)"; rc=$?; set -e
  { echo "$out"; echo "[exit $rc]"; echo; } >> "$LOG"
  if [ $rc -ne 0 ]; then echo "FAILED: aws $*" >&2; echo "$out" >&2; exit $rc; fi
  printf '%s' "$out"
}
shot() { echo; echo "  📸 SCREENSHOT $1 — see SCREENSHOTS.md"; echo "- [ ] $1 ($(date -u +%H:%M) UTC)" >> ./screenshots-todo.txt; }
save() { echo "$1=$2" >> "$STATE"; echo "  $1=$2"; }
tag() { echo "ResourceType=$1,Tags=[{Key=Name,Value=$2},{Key=Project,Value=w4d3-wordpress}]"; }

echo "# Week 4 Day 3 Challenge 2 – WordPress VPC CLI execution log" >> "$LOG"
echo "== Account / region"
aws_log sts get-caller-identity --output table
echo "REGION=$REGION" > "$STATE"

# ---------- Step 1: VPC and components ----------
echo "== Step 1: VPC"
VPC_ID=$(aws_log ec2 create-vpc --cidr-block "$VPC_CIDR" \
  --tag-specifications "$(tag vpc "${OWNER}-vpc")" --query Vpc.VpcId --output text)
save VPC_ID "$VPC_ID"
aws_log ec2 wait vpc-available --vpc-ids "$VPC_ID"
aws_log ec2 modify-vpc-attribute --vpc-id "$VPC_ID" --enable-dns-hostnames '{"Value":true}' >/dev/null

echo "== Step 1: subnets"
mk_subnet() { # name cidr az
  aws_log ec2 create-subnet --vpc-id "$VPC_ID" --cidr-block "$2" --availability-zone "$3" \
    --tag-specifications "$(tag subnet "${OWNER}-$1")" --query Subnet.SubnetId --output text
}
PUB_A=$(mk_subnet public-a "$PUB_A_CIDR" "$AZ_A");   save PUB_A "$PUB_A"
PUB_B=$(mk_subnet public-b "$PUB_B_CIDR" "$AZ_B");   save PUB_B "$PUB_B"
PRIV_A=$(mk_subnet private-a "$PRIV_A_CIDR" "$AZ_A"); save PRIV_A "$PRIV_A"
PRIV_B=$(mk_subnet private-b "$PRIV_B_CIDR" "$AZ_B"); save PRIV_B "$PRIV_B"

echo "== Step 1: internet gateway"
IGW_ID=$(aws_log ec2 create-internet-gateway \
  --tag-specifications "$(tag internet-gateway "${OWNER}-igw")" --query InternetGateway.InternetGatewayId --output text)
save IGW_ID "$IGW_ID"
aws_log ec2 attach-internet-gateway --internet-gateway-id "$IGW_ID" --vpc-id "$VPC_ID" >/dev/null

echo "== Step 1: custom (public) route table"
PUB_RT=$(aws_log ec2 create-route-table --vpc-id "$VPC_ID" \
  --tag-specifications "$(tag route-table "${OWNER}-public-rt")" --query RouteTable.RouteTableId --output text)
save PUB_RT "$PUB_RT"
aws_log ec2 create-route --route-table-id "$PUB_RT" --destination-cidr-block 0.0.0.0/0 --gateway-id "$IGW_ID" >/dev/null
for s in "$PUB_A" "$PUB_B"; do
  aws_log ec2 associate-route-table --route-table-id "$PUB_RT" --subnet-id "$s" >/dev/null
done

echo "== Step 1: NAT gateway (in public-a)"
NAT_EIP_ALLOC=$(aws_log ec2 allocate-address --domain vpc \
  --tag-specifications "$(tag elastic-ip "${OWNER}-nat-eip")" --query AllocationId --output text)
save NAT_EIP_ALLOC "$NAT_EIP_ALLOC"
NAT_ID=$(aws_log ec2 create-nat-gateway --subnet-id "$PUB_A" --allocation-id "$NAT_EIP_ALLOC" \
  --tag-specifications "$(tag natgateway "${OWNER}-nat")" --query NatGateway.NatGatewayId --output text)
save NAT_ID "$NAT_ID"
echo "  waiting for NAT gateway to become available (1-3 min)..."
aws_log ec2 wait nat-gateway-available --nat-gateway-ids "$NAT_ID"

echo "== Step 1: main (private) route table → NAT"
MAIN_RT=$(aws_log ec2 describe-route-tables \
  --filters "Name=vpc-id,Values=$VPC_ID" "Name=association.main,Values=true" \
  --query 'RouteTables[0].RouteTableId' --output text)
save MAIN_RT "$MAIN_RT"
aws_log ec2 create-tags --resources "$MAIN_RT" --tags "Key=Name,Value=${OWNER}-main-private-rt" >/dev/null
aws_log ec2 create-route --route-table-id "$MAIN_RT" --destination-cidr-block 0.0.0.0/0 --nat-gateway-id "$NAT_ID" >/dev/null
# Private subnets have no explicit association, so they use the main route table.

shot "01-05 (VPC, subnets, route tables, IGW, NAT)"
# ---------- Step 4: security groups (created before the instances that use them) ----------
echo "== Step 4: security groups"
if [ -z "${SSH_CIDR:-}" ]; then
  MY_IP=$(curl -fsS https://checkip.amazonaws.com | tr -d '[:space:]')
  SSH_CIDR="${MY_IP}/32"
fi
echo "  SSH to the web server allowed from $SSH_CIDR"
WEB_SG=$(aws_log ec2 create-security-group --vpc-id "$VPC_ID" --group-name "${OWNER}-web-sg" \
  --description "WordPress web: HTTP/HTTPS from anywhere, SSH from my IP" \
  --tag-specifications "$(tag security-group "${OWNER}-web-sg")" --query GroupId --output text)
save WEB_SG "$WEB_SG"
aws_log ec2 authorize-security-group-ingress --group-id "$WEB_SG" --ip-permissions \
  "IpProtocol=tcp,FromPort=80,ToPort=80,IpRanges=[{CidrIp=0.0.0.0/0,Description=HTTP}]" \
  "IpProtocol=tcp,FromPort=443,ToPort=443,IpRanges=[{CidrIp=0.0.0.0/0,Description=HTTPS}]" \
  "IpProtocol=tcp,FromPort=22,ToPort=22,IpRanges=[{CidrIp=$SSH_CIDR,Description=SSH-from-my-IP}]" >/dev/null

DB_SG=$(aws_log ec2 create-security-group --vpc-id "$VPC_ID" --group-name "${OWNER}-db-sg" \
  --description "WordPress DB: MySQL and SSH only from the web server SG" \
  --tag-specifications "$(tag security-group "${OWNER}-db-sg")" --query GroupId --output text)
save DB_SG "$DB_SG"
aws_log ec2 authorize-security-group-ingress --group-id "$DB_SG" --ip-permissions \
  "IpProtocol=tcp,FromPort=3306,ToPort=3306,UserIdGroupPairs=[{GroupId=$WEB_SG,Description=MySQL-from-web}]" \
  "IpProtocol=tcp,FromPort=22,ToPort=22,UserIdGroupPairs=[{GroupId=$WEB_SG,Description=SSH-from-web-bastion}]" >/dev/null

shot "06 (security groups)"
# ---------- Step 3: key pair and the two EC2 instances ----------
echo "== Step 3: key pair"
aws_log ec2 create-key-pair --key-name "$KEY_NAME" --key-type rsa \
  --tag-specifications "$(tag key-pair "$KEY_NAME")" --query KeyMaterial --output text > "$KEY_FILE"
chmod 400 "$KEY_FILE"
save KEY_NAME "$KEY_NAME"

AMI_ID="${AMI_ID:-$(aws_log ssm get-parameter \
  --name /aws/service/ami-amazon-linux-latest/amzn2-ami-hvm-x86_64-gp2 --query Parameter.Value --output text)}"
echo "  AMI: $AMI_ID (Amazon Linux 2)"

# Random alphanumeric DB password (safe inside sed and SQL). Kept out of git via .gitignore.
DB_PASSWORD="$(LC_ALL=C tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 24)"
echo "DB_PASSWORD=$DB_PASSWORD" > ./db-password.secret
chmod 600 ./db-password.secret

render() { # template -> rendered user data on stdout
  sed -e "s|__DB_NAME__|$DB_NAME|g" -e "s|__DB_USER__|$DB_USER|g" \
      -e "s|__DB_PASSWORD__|$DB_PASSWORD|g" -e "s|__DB_HOST__|$DB_PRIVATE_IP|g" \
      -e "s|__WEB_SUBNET_PATTERN__|10.0.%|g" "$1"
}
render userdata/db-server.sh  > ./.db-userdata.rendered
render userdata/web-server.sh > ./.web-userdata.rendered

echo "== Step 3: database server (private-a, $DB_PRIVATE_IP)"
DB_INSTANCE=$(aws_log ec2 run-instances --image-id "$AMI_ID" --instance-type "$INSTANCE_TYPE" \
  --key-name "$KEY_NAME" --subnet-id "$PRIV_A" --private-ip-address "$DB_PRIVATE_IP" \
  --security-group-ids "$DB_SG" --no-associate-public-ip-address \
  --metadata-options HttpTokens=required \
  --user-data "file://./.db-userdata.rendered" \
  --tag-specifications "$(tag instance "${OWNER}-mariadb-server")" \
  --query 'Instances[0].InstanceId' --output text)
save DB_INSTANCE "$DB_INSTANCE"

echo "== Step 3: web server (public-a)"
WEB_INSTANCE=$(aws_log ec2 run-instances --image-id "$AMI_ID" --instance-type "$INSTANCE_TYPE" \
  --key-name "$KEY_NAME" --subnet-id "$PUB_A" --security-group-ids "$WEB_SG" \
  --metadata-options HttpTokens=required \
  --user-data "file://./.web-userdata.rendered" \
  --tag-specifications "$(tag instance "${OWNER}-wordpress-web")" \
  --query 'Instances[0].InstanceId' --output text)
save WEB_INSTANCE "$WEB_INSTANCE"
rm -f ./.db-userdata.rendered ./.web-userdata.rendered

echo "  waiting for both instances to be running..."
aws_log ec2 wait instance-running --instance-ids "$DB_INSTANCE" "$WEB_INSTANCE"

shot "07 (both EC2 instances running)"
# ---------- Step 7: Elastic IP on the web server ----------
echo "== Step 7: Elastic IP for the web server"
WEB_EIP_ALLOC=$(aws_log ec2 allocate-address --domain vpc \
  --tag-specifications "$(tag elastic-ip "${OWNER}-wordpress-eip")" --query AllocationId --output text)
save WEB_EIP_ALLOC "$WEB_EIP_ALLOC"
aws_log ec2 associate-address --instance-id "$WEB_INSTANCE" --allocation-id "$WEB_EIP_ALLOC" >/dev/null
WEB_EIP=$(aws_log ec2 describe-addresses --allocation-ids "$WEB_EIP_ALLOC" --query 'Addresses[0].PublicIp' --output text)
save WEB_EIP "$WEB_EIP"

shot "08 (Elastic IP associated)"
# ---------- Step 8: Route 53 (optional) ----------
if [ -n "${HOSTED_ZONE_ID:-}" ] && [ -n "${RECORD_NAME:-}" ]; then
  echo "== Step 8: Route 53 A record $RECORD_NAME → $WEB_EIP"
  CHANGE=$(printf '{"Changes":[{"Action":"UPSERT","ResourceRecordSet":{"Name":"%s","Type":"A","TTL":300,"ResourceRecords":[{"Value":"%s"}]}}]}' "$RECORD_NAME" "$WEB_EIP")
  aws_log route53 change-resource-record-sets --hosted-zone-id "$HOSTED_ZONE_ID" --change-batch "$CHANGE" >/dev/null
  save HOSTED_ZONE_ID "$HOSTED_ZONE_ID"
  save RECORD_NAME "$RECORD_NAME"
else
  echo "== Step 8: skipped (set HOSTED_ZONE_ID and RECORD_NAME to create the DNS record)"
fi

# ---------- Step 2: verify ----------
echo "== Step 2: verification"
aws_log ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC_ID" \
  --query 'Subnets[].{Name:Tags[?Key==`Name`]|[0].Value,Id:SubnetId,Cidr:CidrBlock,AZ:AvailabilityZone}' --output table
aws_log ec2 describe-route-tables --filters "Name=vpc-id,Values=$VPC_ID" \
  --query 'RouteTables[].{Name:Tags[?Key==`Name`]|[0].Value,Id:RouteTableId,Main:Associations[0].Main,Routes:join(`, `,Routes[].join(`→`,[DestinationCidrBlock,GatewayId||NatGatewayId]))}' --output table
aws_log ec2 describe-instances --instance-ids "$WEB_INSTANCE" "$DB_INSTANCE" \
  --query 'Reservations[].Instances[].{Name:Tags[?Key==`Name`]|[0].Value,Id:InstanceId,State:State.Name,Subnet:SubnetId,PrivateIp:PrivateIpAddress,PublicIp:PublicIpAddress}' --output table

cat <<EOF

Done. The servers install their software in the background (about 3-5 minutes).

  WordPress:   http://$WEB_EIP/        ${RECORD_NAME:+(or http://$RECORD_NAME/)}
  SSH web:     ssh -i $KEY_FILE ec2-user@$WEB_EIP
  SSH DB:      ssh -i $KEY_FILE -J ec2-user@$WEB_EIP ec2-user@$DB_PRIVATE_IP
  Check DB from web server:
               ssh -i $KEY_FILE ec2-user@$WEB_EIP "mysql -h $DB_PRIVATE_IP -u $DB_USER -p'$DB_PASSWORD' -e 'SHOW DATABASES;'"

Screenshots still to take are listed in screenshots-todo.txt (details in SCREENSHOTS.md).
Then run ./verify.sh, finish the WordPress install wizard in your browser,
take the screenshots in README.md, and run ./teardown.sh (the NAT gateway costs money every hour).
EOF
