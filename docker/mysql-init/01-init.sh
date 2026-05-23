#!/bin/bash
# Runs once when the MySQL data directory is empty (first container start).
# Imports the FrontAccounting base schema into the already-created database.
set -eo pipefail

echo "[mysql-init] Importing FrontAccounting schema..."
mysql \
  --user="$MYSQL_USER" \
  --password="$MYSQL_PASSWORD" \
  "$MYSQL_DATABASE" \
  < /tmp/en_US-new.sql
echo "[mysql-init] Schema import complete."
