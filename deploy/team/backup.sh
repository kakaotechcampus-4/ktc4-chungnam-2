#!/usr/bin/env bash
# 운영 DB를 덤프한다(배포 직전, 그리고 cron 하루 한 번). 서버의 덤프는 14일 보관.
# .env의 BACKUP_REMOTE(rclone 원격:경로)가 있으면 서버 밖에도 복사한다.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p backups
umask 077
out="backups/pingo_prod-$(date +%F-%H%M%S).dump"
export APP_TAG=${APP_TAG:-$(grep '^APP_TAG=' .env | cut -d= -f2- | tr -d '\r')}
docker compose exec -T db sh -c 'pg_dump -Fc -U "$POSTGRES_USER" "$POSTGRES_DB"' </dev/null >"$out.part"
mv "$out.part" "$out"
find backups -name 'pingo_prod-*.dump' -mtime +14 -delete
remote=$(grep '^BACKUP_REMOTE=' .env | cut -d= -f2- | tr -d '\r' || true)
if [ -n "$remote" ]; then
  rclone copy "$out" "$remote"
else
  echo "경고: BACKUP_REMOTE가 비어 서버 디스크에만 저장했다" >&2
fi
echo "$out"
