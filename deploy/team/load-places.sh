#!/usr/bin/env bash
# 장소 데이터 적재. 적재 순서의 정본은 ../load-places.sh 하나이고, 여기서는 서비스 이름만 바꿔 그대로 돌린다.
#   ./load-places.sh /srv/pingo/data/places_1104
#   DRY_RUN=1 ./load-places.sh /srv/pingo/data/places_1104
set -euo pipefail
cd "$(dirname "$0")"
data=${1:?데이터 폴더}
export APP_TAG=$(grep '^APP_TAG=' .env | cut -d= -f2- | tr -d '\r')
tmp=.load-places.generated.sh
trap 'rm -f "$tmp"' EXIT
sed 's/"api-\$env_name"/api/' ../load-places.sh | tr -d '\r' >"$tmp"
bash "$tmp" prod "$data" "${@:2}"
