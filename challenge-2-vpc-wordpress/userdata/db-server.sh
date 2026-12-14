#!/bin/bash
# MariaDB server for WordPress. Runs once as EC2 user data on the PRIVATE instance.
# It has no public IP: packages come down through the NAT gateway.
# provision.sh replaces the __PLACEHOLDERS__ before launch.
set -euxo pipefail
exec > >(tee /var/log/wordpress-db-setup.log) 2>&1

DB_NAME="__DB_NAME__"
DB_USER="__DB_USER__"
DB_PASSWORD="__DB_PASSWORD__"
WEB_SUBNET_PATTERN="__WEB_SUBNET_PATTERN__"   # e.g. 10.0.%  (MySQL host wildcard for the VPC)

yum update -y
amazon-linux-extras install -y mariadb10.5
yum install -y mariadb-server

# Listen on the private interface so the web server can reach port 3306.
cat > /etc/my.cnf.d/wordpress.cnf <<'EOF'
[mysqld]
bind-address = 0.0.0.0
EOF

systemctl enable --now mariadb

mysql -u root <<SQL
-- Same hardening as mysql_secure_installation
DELETE FROM mysql.user WHERE User='';
DELETE FROM mysql.user WHERE User='root' AND Host NOT IN ('localhost', '127.0.0.1', '::1');
DROP DATABASE IF EXISTS test;

CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\`;
CREATE USER IF NOT EXISTS '${DB_USER}'@'${WEB_SUBNET_PATTERN}' IDENTIFIED BY '${DB_PASSWORD}';
GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_USER}'@'${WEB_SUBNET_PATTERN}';
FLUSH PRIVILEGES;
SQL

echo "DB setup complete"
