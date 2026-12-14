#!/bin/bash
# Apache + PHP + WordPress. Runs once as EC2 user data on the PUBLIC instance.
# The database lives on the private instance at __DB_HOST__.
# provision.sh replaces the __PLACEHOLDERS__ before launch.
set -euxo pipefail
exec > >(tee /var/log/wordpress-web-setup.log) 2>&1

DB_NAME="__DB_NAME__"
DB_USER="__DB_USER__"
DB_PASSWORD="__DB_PASSWORD__"
DB_HOST="__DB_HOST__"

yum update -y
# LAMP pieces: Apache, PHP 8.2 (with mysqlnd), and the MariaDB *client* for testing the connection.
amazon-linux-extras install -y php8.2 mariadb10.5
yum install -y httpd php-gd php-mbstring php-xml php-intl mariadb wget

# WordPress
cd /tmp
wget -q https://wordpress.org/latest.tar.gz
tar -xzf latest.tar.gz
cp -r wordpress/* /var/www/html/
rm -rf wordpress latest.tar.gz

cd /var/www/html
cp wp-config-sample.php wp-config.php
sed -i "s/database_name_here/${DB_NAME}/" wp-config.php
sed -i "s/username_here/${DB_USER}/"      wp-config.php
sed -i "s/password_here/${DB_PASSWORD}/"  wp-config.php
sed -i "s/localhost/${DB_HOST}/"          wp-config.php

# Swap the placeholder salts for fresh ones from the WordPress API.
SALTS="$(curl -fsS https://api.wordpress.org/secret-key/1.1/salt/ || true)"
if [ -n "$SALTS" ]; then
  printf '%s\n' "$SALTS" > /tmp/salts.php
  # Print the new salts where AUTH_KEY was, and drop the 8 placeholder lines.
  awk '/define\( *.AUTH_KEY/ { while ((getline line < "/tmp/salts.php") > 0) print line; skip=1 }
       skip && /define\( *.NONCE_SALT/ { skip=0; next }
       !skip' wp-config.php > wp-config.new
  mv wp-config.new wp-config.php
  rm -f /tmp/salts.php
fi

# Allow permalinks (.htaccess) under /var/www/html
sed -i '/<Directory "\/var\/www\/html">/,/<\/Directory>/ s/AllowOverride None/AllowOverride All/' /etc/httpd/conf/httpd.conf

usermod -a -G apache ec2-user
chown -R apache:apache /var/www
find /var/www -type d -exec chmod 2775 {} \;
find /var/www -type f -exec chmod 0664 {} \;
chmod 0640 /var/www/html/wp-config.php

# PHP 8.2 from amazon-linux-extras runs as php-fpm; Apache hands .php files to it.
systemctl enable --now php-fpm
systemctl enable --now httpd
echo "Web setup complete"
