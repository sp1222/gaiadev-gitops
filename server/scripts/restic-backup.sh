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

# PVC base path (NFS provisioner root)
PVC_BASE="/mnt/vol1/nfs"

# PVC directories - mapped by PVC ID to service
# Add new PVCs here for backup
VAULTWARDEN_PVC="$PVC_BASE/pvc-3860dc73-16ef-4945-bfe2-b916979f4e23"
UPTIME_KUMA_PVC="$PVC_BASE/pvc-1b54795b-50ba-4b78-8e09-ae9a8479e364"
GOTIFY_PVC="$PVC_BASE/pvc-b590e768-c263-413c-aa1f-917607aee6e4"
BESZEL_PVC="$PVC_BASE/pvc-0028d3e7-8a8c-4331-b3ba-9cf8fe36d017"
HOMARR_PVC="$PVC_BASE/pvc-3bbb119b-9040-44c3-a33d-e677e600222c"
IMMICH_LIBRARY_PVC="$PVC_BASE/pvc-139cbaa8-6c02-441c-8ae2-709363c901ca"

# Clean up old logs, keeps about 2 weeks of history
tail -n 2000 /var/log/your_log_file > /var/log/your_log_file.tmp && mv /var/log/your_log_file.tmp /var/log/your_log_file

# Prevent overlapping backup jobs
LOCKFILE="/tmp/restic-backup.lock"
if [ -f "$LOCKFILE" ]; then
  echo "=== Backup already running, exiting ===" >> $LOG
  exit 1
fi
touch $LOCKFILE

# Temp directory for safe SQLite snapshots
SQLITE_TMP="/tmp/sqlite-backups"
mkdir -p "$SQLITE_TMP"

# Runs on exit — sends Gotify notification and cleans up temp files
cleanup() {
  if [ ${#ERRORS[@]} -eq 0 ]; then
    curl -k -s -X POST "$GOTIFY_URL/message?token=$GOTIFY_TOKEN" \
      -H "Content-Type: application/json" \
      -d "{\"title\": \"✅ Backup Succeeded\", \"message\": \"Completed on $(date).\", \"priority\": 3}" \
      >> $LOG 2>&1
  else
    ERROR_LIST=$(printf '* %s ' "${ERRORS[@]}")
    curl -k -s -X POST "$GOTIFY_URL/message?token=$GOTIFY_TOKEN" \
      -H "Content-Type: application/json" \
      -d "{\"title\": \"❌ Backup Failed\", \"message\": \"Errors: $ERROR_LIST\", \"priority\": 8}" \
      >> $LOG 2>&1
  fi
  rm -f $LOCKFILE
  rm -rf $SQLITE_TMP
}
trap cleanup EXIT

echo -e "\n\n" >> $LOG
echo "=== Backup started: $(date) ===" >> $LOG

# SQLite backup function
backup_sqlite() {
  local SRC="$1"
  local DST="$2"
  echo "--- Backing up $SRC ---" >> $LOG
  # Uses WAL checkpoint + cp for NFS-mounted databases to avoid locking issues
  # Falls back gracefully if checkpoint fails (db may not be in WAL mode)
  # Attempt WAL checkpoint to flush any pending writes
  sqlite3 "$SRC" "PRAGMA wal_checkpoint(TRUNCATE);" >> $LOG 2>&1 || true
  # Copy the database file
  cp "$SRC" "$DST" >> $LOG 2>&1
  if [ $? -ne 0 ]; then
    echo "!!! WARNING: Failed to backup $SRC" >> $LOG
    ERRORS+=("$SRC")
  fi
}

# k3s SQLite — local filesystem, use native `.backup` API
echo "--- Backing up k3s SQLite database ---" >> $LOG
sqlite3 /var/lib/rancher/k3s/server/db/state.db \
  ".backup '$SQLITE_TMP/k3s-state.db'" >> $LOG 2>&1
if [ $? -ne 0 ]; then
  ERRORS+=("k3s state database")
fi

# Application SQLite databases — NFS mounted
backup_sqlite "$VAULTWARDEN_PVC/db.sqlite3"          "$SQLITE_TMP/vaultwarden.db"
backup_sqlite "$UPTIME_KUMA_PVC/kuma.db"             "$SQLITE_TMP/uptime-kuma.db"
backup_sqlite "$GOTIFY_PVC/gotify.db"                "$SQLITE_TMP/gotify.db"
backup_sqlite "$BESZEL_PVC/data.db"                  "$SQLITE_TMP/beszel-data.db"
backup_sqlite "$BESZEL_PVC/auxiliary.db"             "$SQLITE_TMP/beszel-auxiliary.db"
backup_sqlite "$HOMARR_PVC/db/db.sqlite"             "$SQLITE_TMP/homarr.db"

# Note: Immich PostgreSQL database is backed up natively by Immich itself
# Daily compressed SQL dumps are written to:
# `$IMMICH_LIBRARY_PVC/backups/immich-db-backup-*.sql.gz`
# These are included automatically in the restic full backup below.

# Full system backup via restic
# Includes safe SQLite snapshots from `/tmp/sqlite-backups`
# Includes Immich native `pg_dump` files from the library PVC backups directory
# Excludes live `.db` files and WAL sidecars to avoid inconsistent captures
echo "--- Running restic backup ---" >> $LOG
restic -r $REPO \
  --password-file $PASSWORD_FILE \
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
  --exclude="$VAULTWARDEN_PVC/db.sqlite3" \
  --exclude="$VAULTWARDEN_PVC/db.sqlite3-shm" \
  --exclude="$VAULTWARDEN_PVC/db.sqlite3-wal" \
  --exclude="$UPTIME_KUMA_PVC/kuma.db" \
  --exclude="$UPTIME_KUMA_PVC/kuma.db-shm" \
  --exclude="$UPTIME_KUMA_PVC/kuma.db-wal" \
  --exclude="$GOTIFY_PVC/gotify.db" \
  --exclude="$GOTIFY_PVC/gotify.db-shm" \
  --exclude="$GOTIFY_PVC/gotify.db-wal" \
  --exclude="$BESZEL_PVC/data.db" \
  --exclude="$BESZEL_PVC/data.db-shm" \
  --exclude="$BESZEL_PVC/data.db-wal" \
  --exclude="$BESZEL_PVC/auxiliary.db" \
  --exclude="$BESZEL_PVC/auxiliary.db-shm" \
  --exclude="$BESZEL_PVC/auxiliary.db-wal" \
  --exclude="$HOMARR_PVC/db/db.sqlite" \
  >> $LOG 2>&1

RESTIC_RESULT=$?
if [ $RESTIC_RESULT -ne 0 ]; then
  ERRORS+=("restic backup (exit code $RESTIC_RESULT)")
fi

# Prune old snapshots
echo "--- Pruning old snapshots ---" >> $LOG
restic -r $REPO \
  --password-file $PASSWORD_FILE \
  forget --keep-daily 7 --keep-weekly 4 --keep-monthly 3 --prune \
  >> $LOG 2>&1
if [ $? -ne 0 ]; then
  ERRORS+=("restic prune")
fi

echo "=== Backup finished: $(date) ===" >> $LOG