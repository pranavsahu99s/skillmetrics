#!/usr/bin/env bash
# One-time setup of SkillMetrics on a fresh Ubuntu 24.04 EC2 instance.
# Usage:  bash deploy/setup_ec2.sh <s3-bucket-name>
set -euo pipefail

BUCKET="${1:?usage: setup_ec2.sh <s3-bucket-name>}"
APP_DIR="$HOME/skillmetrics"

echo "== System packages"
sudo apt-get update -y
sudo apt-get install -y python3-venv python3-pip nginx sqlite3 unzip
sudo snap install aws-cli --classic

echo "== 1 GB swap (t3.micro has 1 GB RAM; pip and pandas need headroom)"
if ! swapon --show | grep -q /swapfile; then
  sudo fallocate -l 1G /swapfile && sudo chmod 600 /swapfile
  sudo mkswap /swapfile && sudo swapon /swapfile
  echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
fi

echo "== Python environment"
cd "$APP_DIR"
python3 -m venv .venv
.venv/bin/pip install --upgrade pip
.venv/bin/pip install -r requirements.txt

echo "== systemd service (keeps Streamlit running, restarts on crash and reboot)"
sudo cp deploy/skillmetrics.service /etc/systemd/system/skillmetrics.service
sudo sed -i "s|__USER__|$USER|g; s|__APP_DIR__|$APP_DIR|g" /etc/systemd/system/skillmetrics.service
sudo systemctl daemon-reload
sudo systemctl enable --now skillmetrics

echo "== nginx reverse proxy on port 80"
sudo cp deploy/nginx-skillmetrics.conf /etc/nginx/sites-available/skillmetrics
sudo ln -sf /etc/nginx/sites-available/skillmetrics /etc/nginx/sites-enabled/skillmetrics
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t && sudo systemctl reload nginx

echo "== Nightly SQLite backup to S3 (02:30 server time)"
chmod +x deploy/backup_to_s3.sh
( crontab -l 2>/dev/null | grep -v backup_to_s3.sh ; \
  echo "30 2 * * * $APP_DIR/deploy/backup_to_s3.sh $BUCKET >> $HOME/backup.log 2>&1" ) | crontab -
"$APP_DIR/deploy/backup_to_s3.sh" "$BUCKET"

echo "== Done. Open http://<your-public-ip>/"
