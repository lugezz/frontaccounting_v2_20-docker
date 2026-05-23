#!/bin/sh
set -e

APP_ROOT=/var/www/html

# ── Writable directories ──────────────────────────────────────────────────────
mkdir -p "$APP_ROOT/company/0/images" \
         "$APP_ROOT/company/0/pdf_files" \
         "$APP_ROOT/company/0/backup" \
         "$APP_ROOT/company/0/js_cache" \
         "$APP_ROOT/tmp"

chown -R www-data:www-data \
    "$APP_ROOT/company" \
    "$APP_ROOT/tmp" \
    "$APP_ROOT/lang"

chmod -R 775 \
    "$APP_ROOT/company" \
    "$APP_ROOT/tmp" \
    "$APP_ROOT/lang"

# ── Auto-generate config_db.php ───────────────────────────────────────────────
# If the bind-mounted config_db.php is empty (first run or after wipe),
# generate it from environment variables so the app starts without the
# install wizard.  If it already has content (admin added extra companies,
# etc.) it is left untouched.
CONFIG="$APP_ROOT/config_db.php"

if [ ! -s "$CONFIG" ]; then
    if [ -z "$DB_USER" ] || [ -z "$DB_PASSWORD" ] || [ -z "$DB_NAME" ]; then
        echo "[entrypoint] WARNING: DB_USER / DB_PASSWORD / DB_NAME not set."
        echo "[entrypoint] config_db.php will be empty; use the install wizard at /install/"
    else
        cat > "$CONFIG" << PHPEOF
<?php

\$def_coy = 0;
\$tb_pref_counter = 1;

\$db_connections = array (
  0 =>
  array (
    'host' => '${DB_HOST:-db}',
    'port' => '${DB_PORT:-}',
    'dbuser' => '${DB_USER}',
    'dbpassword' => '${DB_PASSWORD}',
    'dbname' => '${DB_NAME}',
    'collation' => 'utf8mb4_unicode_ci',
    'tbpref' => '${DB_PREFIX:-0_}',
    'name' => '${FA_COMPANY_NAME:-FrontAccounting}',
    'version_id' => '2.4.1',
  ),
);
PHPEOF
        echo "[entrypoint] config_db.php generated from environment variables."
    fi
fi

chown www-data:www-data "$CONFIG"
chmod 664 "$CONFIG"

# ── First-time FA setup ───────────────────────────────────────────────────────
# Runs the PHP setup script (schema import + admin + config.php + lang file).
# On subsequent starts the script exits immediately because the schema exists.
SETUP_FLAG="$APP_ROOT/tmp/.setup_done"
if [ ! -f "$SETUP_FLAG" ]; then
    echo "[entrypoint] Running first-time FA setup..."
    php "$APP_ROOT/docker/setup.php" 2>&1
    SETUP_EXIT=$?
    if [ $SETUP_EXIT -ne 0 ]; then
        echo "[entrypoint] ERROR: setup.php exited with code $SETUP_EXIT — check logs above."
        exit $SETUP_EXIT
    fi
    touch "$SETUP_FLAG"
    chown www-data:www-data "$SETUP_FLAG"
    # Re-chown lang/ so www-data can update installed_languages.inc via the UI
    chown -R www-data:www-data "$APP_ROOT/lang"
else
    echo "[entrypoint] FA already set up (found $SETUP_FLAG)."
fi

exec "$@"
