#!/usr/bin/env bash
# 돌고 있는 API 컨테이너 안에서 명령 하나를 돌린다.  ./run.sh python -m maintenance.run --dry-run
set -euo pipefail
cd "$(dirname "$0")"
export APP_TAG=$(grep '^APP_TAG=' .env | cut -d= -f2- | tr -d '\r')
docker compose exec -T api "$@" </dev/null
