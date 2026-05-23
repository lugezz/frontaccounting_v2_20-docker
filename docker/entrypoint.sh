#!/bin/sh
set -e

APP_ROOT=/var/www/html

# Ensure writable directories exist and have correct ownership
# (useful when the project is bind-mounted instead of copied)
mkdir -p "$APP_ROOT/company/0/images" \
         "$APP_ROOT/company/0/pdf_files" \
         "$APP_ROOT/company/0/backup" \
         "$APP_ROOT/company/0/js_cache" \
         "$APP_ROOT/tmp"

chown -R www-data:www-data \
    "$APP_ROOT/company" \
    "$APP_ROOT/tmp"

chmod -R 775 \
    "$APP_ROOT/company" \
    "$APP_ROOT/tmp"

# config_db.php must be writable so the install wizard can write to it
if [ ! -f "$APP_ROOT/config_db.php" ]; then
    touch "$APP_ROOT/config_db.php"
fi
chown www-data:www-data "$APP_ROOT/config_db.php"
chmod 664 "$APP_ROOT/config_db.php"

exec "$@"
