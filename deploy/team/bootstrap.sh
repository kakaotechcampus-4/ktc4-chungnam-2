#!/usr/bin/env bash
# Ubuntu 서버를 처음 한 번 준비한다.  sudo bash bootstrap.sh <배포 사용자>
set -euo pipefail
user=${1:?배포 사용자 이름(예: ubuntu)}
apt-get update -y
DEBIAN_FRONTEND=noninteractive apt-get install -y ca-certificates curl cron git docker.io docker-compose-v2 docker-buildx rclone
systemctl enable --now docker cron
usermod -aG docker "$user"
timedatectl set-timezone Asia/Seoul
# 서버에서 화면을 빌드하므로 스왑을 둔다
if ! swapon --show | grep -q /swapfile; then
  fallocate -l 4G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
  echo '/swapfile none swap sw 0 0' >>/etc/fstab
fi
mkdir -p /srv/pingo/{data,logs}
chown -R "$user":"$user" /srv/pingo
echo "준비 끝. 다시 로그인하면 docker 명령을 쓸 수 있다."
