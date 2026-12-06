#!/usr/bin/env bash
# 고른 git 버전을 서버에서 빌드해 올린다. 롤백도 같은 명령에 이전 태그를 준다(그 이미지가 남아 있으면 다시 빌드하지 않는다).
#   ./deploy.sh v0.2.0
#   ./deploy.sh main
# 순서: 받기 → 빌드 → DB 백업 → 마이그레이션 → 교체 → 점검. 점검에 실패하면 이전 이미지로 되돌린다.
# 스키마는 expand/contract로 바꾸므로 이전 코드도 새 스키마에서 돈다(deploy_rules.md「스키마를 바꿀 때」).
# NO_GIT=1 이면 git을 건드리지 않고 지금 작업 폴더를 인자 이름의 태그로 빌드한다(로컬 시험용).
set -euo pipefail
cd "$(dirname "$0")"
ref=${1:?사용: ./deploy.sh <git 태그|브랜치|커밋>}
log() { echo "[$(date '+%F %T')] $*"; }
for f in .env env/prod.env env/db.env; do [ -f "$f" ] || { echo "$f 가 없다" >&2; exit 1; }; done
if command -v flock >/dev/null; then
  exec 9>/tmp/pingo-team-deploy.lock
  flock -n 9 || { echo "배포가 이미 진행 중이다" >&2; exit 1; }
fi

# 배포 스크립트 자신이 checkout으로 바뀌어도 안전하도록 전체를 함수로 감싼다
main() {
  local prev tag
  prev=$(grep '^APP_TAG=' .env | cut -d= -f2- | tr -d '\r')
  if [ "${NO_GIT:-}" = 1 ]; then
    tag=$ref
  else
    git -C ../.. fetch --tags --prune origin
    if git -C ../.. rev-parse -q --verify "origin/$ref^{commit}" >/dev/null; then
      git -C ../.. checkout -q --detach "origin/$ref"
    else
      git -C ../.. checkout -q --detach "$ref"
    fi
    tag="sha-$(git -C ../.. rev-parse --short=7 HEAD)"
  fi
  export APP_TAG=$tag
  log "$prev → $tag ($ref)"

  if docker image inspect "pingo-api:$tag" "pingo-web:$tag" >/dev/null 2>&1; then
    log "이미지가 이미 있다 — 빌드 생략"
  else
    log "빌드"
    docker compose build db
    docker compose build api web
  fi

  docker compose up -d --wait db
  if [ "$prev" != none ]; then
    log "DB 백업"
    ./backup.sh
  fi

  log "마이그레이션"
  docker compose run --rm --no-deps -T api python -m alembic upgrade head </dev/null

  log "교체"
  docker compose up -d api web edge
  docker compose restart edge >/dev/null   # Caddyfile 변경을 확실히 읽는다(몇 초 끊김)

  if wait_healthy && verify; then
    sed -i "s/^APP_TAG=.*/APP_TAG=$tag/" .env
    echo "$(date '+%F %T') $prev -> $tag ok" >>deploy-history.log
    log "완료"
    return 0
  fi

  log "점검 실패"
  docker compose logs --tail 40 api || true
  if [ "$prev" != none ]; then
    export APP_TAG=$prev
    docker compose up -d --no-deps api web
    if wait_healthy && verify; then log "이전 버전 $prev 로 되돌렸다"; else log "경고: 되돌린 $prev 도 비정상 — 사람이 봐야 한다"; fi
  fi
  echo "$(date '+%F %T') $prev -> $tag FAILED" >>deploy-history.log
  return 1
}

wait_healthy() {
  local id
  for _ in $(seq 1 45); do
    id=$(docker compose ps -q api)
    [ -n "$id" ] && [ "$(docker inspect -f '{{.State.Health.Status}}' "$id")" = healthy ] && return 0
    sleep 2
  done
  return 1
}

verify() {
  docker compose exec -T api python -c "import sys,urllib.request as u; sys.exit(0 if u.urlopen('http://127.0.0.1:8000/health', timeout=5).status == 200 else 1)" </dev/null || return 1
  docker compose exec -T web wget -q -T 5 -O /dev/null http://127.0.0.1/ </dev/null || return 1
  log "점검 통과"
}

main; exit $?
