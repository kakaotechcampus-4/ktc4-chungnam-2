#!/usr/bin/env bash
# 덤프를 운영 DB에 덮어쓴다. 지금 DB의 내용은 사라진다(먼저 한 번 백업한다).
#   ./restore.sh backups/pingo_prod-....dump
set -euo pipefail
cd "$(dirname "$0")"
file=${1:?덤프 파일}
[ -f "$file" ] || { echo "$file 이 없다" >&2; exit 1; }
if [ "${CONFIRM:-}" != restore ]; then
  read -r -p "운영 DB를 $file 로 덮어쓴다. 계속하려면 restore 입력: " answer
  [ "$answer" = restore ] || exit 1
fi
export APP_TAG=$(grep '^APP_TAG=' .env | cut -d= -f2- | tr -d '\r')
docker compose up -d --wait db
./backup.sh
docker compose stop api
docker compose exec -T db sh -c 'dropdb --force -U "$POSTGRES_USER" "$POSTGRES_DB" && createdb -U "$POSTGRES_USER" "$POSTGRES_DB"' </dev/null
docker compose exec -T db sh -c 'pg_restore --exit-on-error --no-owner --no-privileges -U "$POSTGRES_USER" -d "$POSTGRES_DB"' <"$file"
docker compose run --rm --no-deps -T api python -m alembic upgrade head </dev/null
docker compose up -d api
echo "복원 끝"
