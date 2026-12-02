#!/usr/bin/env bash
# Takes a consistent snapshot of skillmetrics.db and uploads it to S3.
# Credentials come from the EC2 instance's IAM role, never from files on disk.
# Usage: backup_to_s3.sh <bucket-name>
set -euo pipefail

BUCKET="${1:?usage: backup_to_s3.sh <bucket-name>}"
APP_DIR="$(cd "$(dirname "$0")/.." && pwd)"
STAMP="$(date -u +%Y-%m-%dT%H%M%SZ)"
SNAPSHOT="/tmp/skillmetrics-$STAMP.db"

# sqlite3 .backup is safe while the app is reading the database
sqlite3 "$APP_DIR/skillmetrics.db" ".backup '$SNAPSHOT'"
gzip "$SNAPSHOT"
aws s3 cp "$SNAPSHOT.gz" "s3://$BUCKET/backups/skillmetrics-$STAMP.db.gz" --only-show-errors
rm -f "$SNAPSHOT.gz"
echo "$STAMP backup uploaded to s3://$BUCKET/backups/"
