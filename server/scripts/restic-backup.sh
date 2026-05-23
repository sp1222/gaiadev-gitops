#!/bin/bash

# Server constants
REPO="/mnt/backup/gaiadev"
PASSWORD_FILE="/etc/restic-password"
LOG="/var/log/restic-backup.log"

# Gotify notification settings
GOTIFY_URL="https://gotify.gaiadev"
GOTIFY_TOKEN="GOTIFY_TOKEN"

# Tracked errors for notification
ERRORS=()
WARNINGS=()

# PVC base path (NFS provisioner root)
PVC_BASE="/mnt/vol1/nfs"

# PVC directories - mapped by PVC ID to service
# Add new PVCs here for backup
BESZEL_PVC="$PVC_BASE/beszel"
CALIBRE_CONFIG_PVC="$PVC_BASE/calibre-config"
CALIBRE_LIBRARY_PVC="$PVC_BASE/calibre-library"
GOTIFY_PVC="$PVC_BASE/gotify"
HOMARR_PVC="$PVC_BASE/homarr"
IMMICH_LIBRARY_PVC="$PVC_BASE/immich-library"
SEAFILE_DATA_PVC="$PVC_BASE/seafile-data"
SEAFILE_MARIADB_PVC="$PVC_BASE/seafile-mariadb"
UPTIME_KUMA_PVC="$PVC_BASE/uptime-kuma"
VAULTWARDEN_PVC="$PVC_BASE/vaultwarden"

tail -n 2000 "$LOG" > "${LOG}.tmp" && mv "${LOG}.tmp" "$LOG"

# Prevent overlapping backup jobs
LOCKFILE="/tmp/restic-backup.lock"
if [ -f "$LOCKFILE" ]; then
  echo "=== Backup already running, exiting ===" >> "$LOG"
  exit 1
fi
touch "$LOCKFILE"

# Temp directory for safe SQLite snapshots
SQLITE_TMP="/tmp/sqlite-backups"
mkdir -p "$SQLITE_TMP"
MARIA_TMP="/tmp/mariadb-backups"
mkdir -p "$MARIA_TMP"

# Runs on exit — sends Gotify notification and cleans up temp files
cleanup() {
  local MESSAGE
  if [ ${#ERRORS[@]} -eq 0 ] && [ ${#WARNINGS[@]} -eq 0 ]; then
    curl -k -s -X POST "$GOTIFY_URL/message?token=$GOTIFY_TOKEN" \
      -H "Content-Type: application/json" \
      -d "{\"title\": \"✅ Backup Succeeded\", \"message\": \"Completed on $(date).\", \"priority\": 3}" \
      >> "$LOG" 2>&1
  elif [ ${#ERRORS[@]} -eq 0 ] && [ ${#WARNINGS[@]} -gt 0 ]; then
    # Completed but some databases needed repair — worth knowing about
    WARN_LIST=$(printf '* %s ' "${WARNINGS[@]}")
    curl -k -s -X POST "$GOTIFY_URL/message?token=$GOTIFY_TOKEN" \
      -H "Content-Type: application/json" \
      -d "{\"title\": \"⚠️ Backup Succeeded (with repairs)\", \"message\": \"Completed on $(date). Repaired: $WARN_LIST\", \"priority\": 5}" \
      >> "$LOG" 2>&1
  else
    ERROR_LIST=$(printf '* %s ' "${ERRORS[@]}")
    curl -k -s -X POST "$GOTIFY_URL/message?token=$GOTIFY_TOKEN" \
      -H "Content-Type: application/json" \
      -d "{\"title\": \"❌ Backup Failed\", \"message\": \"Errors: $ERROR_LIST\", \"priority\": 8}" \
      >> "$LOG" 2>&1
  fi
  rm -f "$LOCKFILE"
  rm -rf "$SQLITE_TMP"
}
trap cleanup EXIT

echo -e "\n\n" >> "$LOG"
echo "=== Backup started: $(date) ===" >> "$LOG"

# Attempt to recover a corrupt SQLite database via .dump | reload.
# This salvages readable rows while skipping corrupt pages.
# The recovered database is written to DST; the original is left untouched.
# Returns 0 if recovery produced a clean database, 1 otherwise.
repair_sqlite() {
  local SRC="$1"
  local DST="$2"
  local DUMP_FILE="${DST}.recovery.sql"

  echo "    Attempting .dump recovery for $SRC" >> "$LOG"

  # Dump everything sqlite3 can read — it skips unreadable pages
  sqlite3 "$SRC" ".dump" > "$DUMP_FILE" 2>> "$LOG"
  local DUMP_EXIT=$?

  if [ $DUMP_EXIT -ne 0 ] || [ ! -s "$DUMP_FILE" ]; then
    echo "    !!! .dump failed or produced empty output for $SRC" >> "$LOG"
    rm -f "$DUMP_FILE"
    return 1
  fi

  # Load the dump into a fresh database
  local RECOVERED="${DST}.recovered"
  sqlite3 "$RECOVERED" < "$DUMP_FILE" >> "$LOG" 2>&1
  local LOAD_EXIT=$?
  rm -f "$DUMP_FILE"

  if [ $LOAD_EXIT -ne 0 ]; then
    echo "    !!! Failed to load recovery dump into new database for $SRC" >> "$LOG"
    rm -f "$RECOVERED"
    return 1
  fi

  # Integrity check the recovered database
  local INTEGRITY
  INTEGRITY=$(sqlite3 "$RECOVERED" "PRAGMA integrity_check;" 2>&1)
  if [ "$INTEGRITY" = "ok" ]; then
    echo "    Recovery succeeded for $SRC — recovered database is clean" >> "$LOG"
    mv "$RECOVERED" "$DST"
    return 0
  else
    echo "    !!! Recovered database still failed integrity check for $SRC:" >> "$LOG"
    echo "$INTEGRITY" >> "$LOG"
    rm -f "$RECOVERED"
    return 1
  fi
}

# SQLite backup function with automatic repair fallback.
# 1. Uses .backup (Online Backup API) for a safe live snapshot.
# 2. Runs integrity_check on the result.
# 3. If corrupt, attempts .dump recovery and alerts via WARNINGS.
# 4. If recovery also fails, marks as an error.
backup_sqlite() {
  local SRC="$1"
  local DST="$2"
  echo "--- Backing up $SRC ---" >> "$LOG"

  sqlite3 "$SRC" ".backup '$DST'" >> "$LOG" 2>&1
  local BACKUP_EXIT=$?

  if [ $BACKUP_EXIT -ne 0 ]; then
    # .backup failed entirely (file is not a database, I/O error, etc.)
    # Fall straight through to dump-based recovery from the source
    echo "!!! .backup failed for $SRC — attempting .dump recovery" >> "$LOG"
    rm -f "$DST"
    if repair_sqlite "$SRC" "$DST"; then
      WARNINGS+=("$SRC (repaired via .dump — .backup failed)")
    else
      ERRORS+=("$SRC (backup failed, recovery also failed)")
    fi
    return
  fi

  # .backup succeeded — now verify the copy
  local INTEGRITY
  INTEGRITY=$(sqlite3 "$DST" "PRAGMA integrity_check;" 2>&1)
  echo "$INTEGRITY" >> "$LOG"

  if [ "$INTEGRITY" = "ok" ]; then
    return
  fi

  echo "!!! Integrity check failed for backup of $SRC — attempting repair" >> "$LOG"
  rm -f "$DST"
  if repair_sqlite "$SRC" "$DST"; then
    WARNINGS+=("$SRC (repaired via .dump recovery)")
  else
    ERRORS+=("$SRC (corrupt, recovery failed)")
  fi
}

# k3s SQLite — local filesystem, use native `.backup` API
echo "--- Backing up k3s SQLite database ---" >> "$LOG"
sqlite3 /var/lib/rancher/k3s/server/db/state.db \
  ".backup '$SQLITE_TMP/k3s-state.db'" >> "$LOG" 2>&1
if [ $? -ne 0 ]; then
  ERRORS+=("k3s state database")
fi

# Application SQLite databases — NFS mounted
backup_sqlite "$BESZEL_PVC/auxiliary.db"             "$SQLITE_TMP/beszel-auxiliary.db"
backup_sqlite "$BESZEL_PVC/data.db"                  "$SQLITE_TMP/beszel-data.db"
backup_sqlite "$CALIBRE_CONFIG_PVC/app.db"           "$SQLITE_TMP/calibre-app.db"
backup_sqlite "$CALIBRE_CONFIG_PVC/cwa.db"           "$SQLITE_TMP/calibre-cwa.db"
backup_sqlite "$CALIBRE_LIBRARY_PVC/metadata.db"     "$SQLITE_TMP/calibre-metadata.db"
backup_sqlite "$GOTIFY_PVC/gotify.db"                "$SQLITE_TMP/gotify.db"
backup_sqlite "$HOMARR_PVC/db/db.sqlite"             "$SQLITE_TMP/homarr.db"
backup_sqlite "$UPTIME_KUMA_PVC/kuma.db"             "$SQLITE_TMP/uptime-kuma.db"
backup_sqlite "$VAULTWARDEN_PVC/db.sqlite3"          "$SQLITE_TMP/vaultwarden.db"

# MariaDB backup function using kubectl exec
backup_mariadb() {
  local NAMESPACE="$1"
  local DEPLOYMENT="$2"
  local DST="$3"
  echo "--- Backing up MariaDB ($NAMESPACE/$DEPLOYMENT) ---" >> "$LOG"
  kubectl exec -n "$NAMESPACE" deployment/"$DEPLOYMENT" -- \
    bash -c 'mysqldump -u root -p"$MYSQL_ROOT_PASSWORD" --all-databases --single-transaction --quick' \
    > "$DST" 2>> "$LOG"
  if [ $? -ne 0 ]; then
    echo "!!! WARNING: Failed to dump MariaDB" >> "$LOG"
    ERRORS+=("seafile mariadb dump")
    return
  fi
  # Verify dump is not empty
  if [ ! -s "$DST" ]; then
    echo "!!! WARNING: MariaDB dump is empty" >> "$LOG"
    ERRORS+=("seafile mariadb dump (empty)")
  fi
}

# Seafile MariaDB — dump via kubectl into temp dir
echo "--- Backing up MariaDB databases ---" >> "$LOG"
backup_mariadb "seafile" "seafile-mariadb" "$MARIA_TMP/seafile-mariadb.sql"

# Note: Immich PostgreSQL database is backed up natively by Immich itself
# Daily compressed SQL dumps are written to:
# `$IMMICH_LIBRARY_PVC/backups/immich-db-backup-*.sql.gz`
# These are included automatically in the restic full backup below.

# Full system backup via restic
# Includes safe SQLite snapshots from `/tmp/sqlite-backups`
# Includes Immich native `pg_dump` files from the library PVC backups directory
# Excludes live `.db` files and WAL sidecars to avoid inconsistent captures
echo "--- Running restic backup ---" >> "$LOG"
restic -r "$REPO" \
  --password-file "$PASSWORD_FILE" \
  --verbose \
  backup \
    / \
    "$SQLITE_TMP" \
  --exclude=/proc \
  --exclude=/sys \
  --exclude=/dev \
  --exclude=/run \
  --exclude=/tmp/restic-backup.lock \
  --exclude=/mnt/backup \
  --exclude=/media \
  --exclude=/lost+found \
  --exclude=/var/lib/rancher/k3s/server/db/state.db \
  --exclude=/var/lib/rancher/k3s/server/db/state.db-shm \
  --exclude=/var/lib/rancher/k3s/server/db/state.db-wal \
  --exclude=/var/lib/rancher/k3s/agent/containerd \
  --exclude="$BESZEL_PVC/data.db" \
  --exclude="$BESZEL_PVC/data.db-shm" \
  --exclude="$BESZEL_PVC/data.db-wal" \
  --exclude="$BESZEL_PVC/auxiliary.db" \
  --exclude="$BESZEL_PVC/auxiliary.db-shm" \
  --exclude="$BESZEL_PVC/auxiliary.db-wal" \
  --exclude="$CALIBRE_CONFIG_PVC/app.db" \
  --exclude="$CALIBRE_CONFIG_PVC/app.db-shm" \
  --exclude="$CALIBRE_CONFIG_PVC/app.db-wal" \
  --exclude="$CALIBRE_CONFIG_PVC/cwa.db" \
  --exclude="$CALIBRE_CONFIG_PVC/cwa.db-shm" \
  --exclude="$CALIBRE_CONFIG_PVC/cwa.db-wal" \
  --exclude="$CALIBRE_LIBRARY_PVC/metadata.db" \
  --exclude="$CALIBRE_LIBRARY_PVC/metadata.db-shm" \
  --exclude="$CALIBRE_LIBRARY_PVC/metadata.db-wal" \
  --exclude="$GOTIFY_PVC/gotify.db" \
  --exclude="$GOTIFY_PVC/gotify.db-shm" \
  --exclude="$GOTIFY_PVC/gotify.db-wal" \
  --exclude="$HOMARR_PVC/db/db.sqlite" \
  --exclude="$SEAFILE_MARIADB_PVC/ib_logfile*" \
  --exclude="$SEAFILE_MARIADB_PVC/ibdata*" \
  --exclude="$SEAFILE_MARIADB_PVC/ibtmp*" \
  --exclude="$SEAFILE_MARIADB_PVC/aria_log*" \
  --exclude="$UPTIME_KUMA_PVC/kuma.db" \
  --exclude="$UPTIME_KUMA_PVC/kuma.db-shm" \
  --exclude="$UPTIME_KUMA_PVC/kuma.db-wal" \
  --exclude="$VAULTWARDEN_PVC/db.sqlite3" \
  --exclude="$VAULTWARDEN_PVC/db.sqlite3-shm" \
  --exclude="$VAULTWARDEN_PVC/db.sqlite3-wal" \

  >> "$LOG" 2>&1
RESTIC_RESULT=$?
if [ $RESTIC_RESULT -ne 0 ]; then
  ERRORS+=("restic backup (exit code $RESTIC_RESULT)")
fi

# Prune old snapshots
echo "--- Pruning old snapshots ---" >> "$LOG"
restic -r "$REPO" \
  --password-file "$PASSWORD_FILE" \
  forget --keep-daily 7 --keep-weekly 4 --keep-monthly 3 --prune \
  >> "$LOG" 2>&1
if [ $? -ne 0 ]; then
  ERRORS+=("restic prune")
fi

echo "=== Backup finished: $(date) ===" >> "$LOG"
