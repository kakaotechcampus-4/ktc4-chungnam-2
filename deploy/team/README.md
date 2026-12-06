# 핑고핑고 팀 운영 배포 (서버 1대)

부트캠프 AWS(EC2·ECR·RDS·SSM·OIDC) 없이 팀이 직접 운영하는 구성이다. 기존 `deploy/`는 건드리지 않고 `deploy/team/`만 더한다.

| 항목 | 기존 | 이 구성 |
|---|---|---|
| 서버 | AWS 제공 t3.medium | 팀이 빌린 Ubuntu 24.04 서버 (4GB 권장) |
| DB | RDS | 같은 서버의 PostGIS 컨테이너 (TLS 켬) |
| 이미지 | GitHub Actions → ECR | 서버에서 git으로 받아 직접 빌드 |
| 환경 | 운영 + 스테이징 | 운영 하나 |
| 접속 | SSM | SSH 키 |
| 배포 | Actions | 서버에서 `./deploy.sh <버전>` |

구성: `edge`(Caddy, HTTPS) → `web`(화면) / `api`(FastAPI) → `db`

## 저장소에 넣는 법 (한 번)

`deploy/team/` 폴더를 저장소에 복사하고 PR로 병합한다. Windows에서 커밋하면 실행 권한이 빠지므로 아래를 꼭 함께 한다.

```bash
git add deploy/team
git update-index --chmod=+x deploy/team/*.sh
```

`.gitattributes`가 줄바꿈을 LF로 고정하고, `.gitignore`가 `.env`·`env/*.env`·`backups/`를 막는다.

## 0. 시작 전에 정할 것

| 정할 것 | 비고 |
|---|---|
| 서버·도메인·카카오·구글·OpenAI 계정의 소유자와 대리인 | 한 사람만 접근할 수 있게 두지 않는다. 2단계 인증 |
| 결제와 비용 분담, 도메인 자동 갱신 | |
| 배포 담당, 장애 알림 받는 사람 | |
| 서버 밖 백업 보관처 | rclone이 지원하는 저장소 |
| 저장소 위치 | 조직 저장소를 계속 쓸 수 있는지 확인. 안 되면 팀 저장소로 복제 |
| 약관·개인정보 처리방침 | 운영 주체, 서버 위치, 보관 기간을 새 환경에 맞춘다 |

## 1. 서버와 도메인

1. Ubuntu 24.04 서버를 만들고 **고정 IP**를 붙인다.
2. 방화벽은 80, 443만 전체에 연다. 22는 팀원 IP로 제한하고 비밀번호 로그인은 끈다.
3. 도메인의 A 레코드를 고정 IP로 지정한다.
4. 옛 `ktc-pingopingo.duckdns.org` 레코드를 지우고, 카카오·구글 콘솔의 옛 주소를 삭제한다.

## 2. 서버 준비 (처음 한 번)

```bash
sudo apt-get update && sudo apt-get install -y git
sudo mkdir -p /srv/pingo && sudo chown $USER /srv/pingo
git clone <저장소 주소> /srv/pingo/app
sudo bash /srv/pingo/app/deploy/team/bootstrap.sh $USER
exit            # 다시 접속해야 docker 권한이 적용된다
```

비공개 저장소면 서버에 **읽기 전용 deploy key**를 등록한다.

## 3. 외부 서비스 키

| 서비스 | 할 일 |
|---|---|
| 카카오 디벨로퍼스 | Web 사이트 도메인 `https://<도메인>`, Redirect URI `https://<도메인>/api/auth/kakao/callback`, 카카오맵 사용 설정. JavaScript 키, REST 키, Client Secret 확인 |
| 구글 클라우드 | OAuth 클라이언트(웹), 리디렉션 URI `https://<도메인>/api/auth/google/callback`, 범위 `openid profile` |
| OpenAI | 팀 프로젝트 키 발급, 지출 한도 설정 |

## 4. 설정 파일

```bash
cd /srv/pingo/app/deploy/team
cp .env.example .env
cp env/db.env.example env/db.env
cp env/prod.env.example env/prod.env
chmod 600 env/*.env
openssl rand -hex 24    # DB 비밀번호
openssl rand -hex 32    # SESSION_SECRET
```

- `.env`: `SITE_DOMAIN`, `KAKAO_MAP_KEY`, `BACKUP_REMOTE`
- `env/db.env`: `POSTGRES_PASSWORD`
- `env/prod.env`: `example.com`을 모두 도메인으로, `CHANGE_ME`를 DB 비밀번호로, 나머지 키 입력
- `DATABASE_URL`의 `?sslmode=require`는 지우지 않는다. 없으면 서버가 뜨지 않는다.
- DB 비밀번호는 처음 DB를 만들 때만 적용된다. 나중에 바꾸려면 `ALTER ROLE`을 함께 해야 한다.
- 비밀값은 저장소와 채팅에 남기지 않는다.

## 5. 첫 배포

```bash
./deploy.sh main        # 또는 v0.2.0 같은 태그
curl https://<도메인>/api/health
```

`deploy.sh`가 받을 버전에 `deploy/team/`이 있어야 한다. 이 폴더를 저장소에 병합하기 **전의** 태그(v0.2.0 등)로는 배포할 수 없다. 병합 뒤 새 태그를 만든다.

## 6. 장소 데이터

장소 데이터는 저장소에 없다. 두 폴더를 합쳐 서버로 올린다.

```bash
# 내 PC에서: 정예DB_final_2026-11-04 안에 시도경계/ 폴더를 넣은 뒤
scp -r 정예DB_final_2026-11-04 <사용자>@<서버>:/srv/pingo/data/places_1104
# 서버에서
DRY_RUN=1 ./load-places.sh /srv/pingo/data/places_1104
./load-places.sh /srv/pingo/data/places_1104
```

적재 순서의 정본은 `deploy/load-places.sh`다. 끝에 나오는 분류별 정예 수를 데이터 README와 맞춰 본다.

### 옛 운영 DB 덤프가 있을 때

팀이 같은 서비스를 이어 가기로 하고 처리방침을 맞춘 뒤에 한다.

```bash
./restore.sh /srv/pingo/data/pingo_prod-....dump
```

이 스크립트는 **이 구성에서 만든 덤프**로만 시험했다. RDS에서 만든 덤프는 확인(`확장`, `spatial_ref_sys`에서 오류가 날 수 있다)이 필요하니 먼저 다른 PC에서 복원해 본다. `SESSION_SECRET`이 새 값이라 모든 사용자는 다시 로그인한다.

## 7. 정기 작업

```bash
crontab /srv/pingo/app/deploy/team/crontab
```

저장소를 다른 경로에 두었으면 crontab의 경로를 고친다.

| 시각 | 작업 |
|---|---|
| 5분마다 | 핑고 AI 조언 관찰 |
| 03:30 | 정리 작업 |
| 04:00 | DB 백업 |
| 일 05:00 | 빌드 캐시 정리 |

### 서버 밖 백업

`rclone config`로 원격을 만든 뒤 `.env`에 `BACKUP_REMOTE=원격이름:pingo-backups`를 적는다. 덤프에는 개인정보가 있으므로 `rclone crypt` 같은 암호화 원격을 쓴다. **한 달에 한 번은 다른 PC에서 복원해 본다.**

### 외부 상태 확인

서버 안에서는 서버가 죽은 것을 알 수 없다. 외부 업타임 서비스로 `https://<도메인>/api/health`를 감시한다. 기존 GitHub Actions의 `uptime`, `staging-check`, `images`, `deploy`, `move-to-rds` 워크플로는 옛 AWS를 가리키므로 끄거나 고친다.

## 8. 평소 운영

| 할 일 | 명령 |
|---|---|
| 새 버전 배포 | `./deploy.sh v0.3.0` |
| 롤백 | `./deploy.sh <이전 sha-xxxxxxx 또는 태그>` |
| 배포 이력 | `cat deploy-history.log` |
| 로그 | `APP_TAG=$(grep ^APP_TAG= .env \| cut -d= -f2) docker compose logs -f api` |
| 수동 백업 | `./backup.sh` |
| 환경 변수 변경 | `env/prod.env` 수정 후 `APP_TAG=... docker compose up -d --force-recreate api` |

- 배포 점검에 실패하면 이전 버전으로 자동으로 되돌린다. 실패 판정까지 2분 남짓 걸리고 그동안 API가 응답하지 않는다.
- 첫 배포는 되돌릴 이전 버전이 없다.
- 배포 중에는 수십 초 동안 요청이 느려질 수 있고 실시간 연결은 다시 붙는다.
- 마이그레이션은 되돌리지 않는다. 스키마 변경 규칙은 `deploy_rules.md`를 따른다.

## 9. 한계

- 서버 한 대라 서버가 죽으면 서비스 전체가 멈춘다.
- API 프로세스는 1개를 유지한다(`deploy_rules.md`의 전제).
- 스테이징이 없다. 배포 전 확인은 로컬에서 한다.
- DB TLS는 자체 서명 인증서라 암호화만 한다. DB 포트는 밖에 열지 않는다. 인증서는 10년짜리이고 `db` 이미지를 다시 만들면 새로 생긴다.
- 서버에서 빌드하므로 2GB 서버에서는 메모리가 부족할 수 있다(측정하지 않음).

## 10. 로컬 시험 결과 (2026-12-05, Windows Docker Desktop, 가짜 키, `SITE_DOMAIN=localhost`)

| 항목 | 결과 |
|---|---|
| 첫 배포, 재배포(백업 포함), git 방식 배포(로컬 원격) | 통과 |
| HTTPS `/api/health`, 화면 200, DB TLS 접속, 마이그레이션 0070 | 통과 |
| 일부러 고장 낸 이미지 배포 | 점검 실패 뒤 이전 버전으로 자동 복귀 |
| 이 구성에서 만든 덤프 복원 | 통과 |
| 장소 적재(11-04 최종본 + 시도경계) | 199,195곳(정예 13,855곳). DB 568MB, 덤프 33MB |
| 정리 작업(dry-run), 에이전트 tick(빈 DB) | 통과 |
| 적재 뒤 메모리(요청 없는 상태) | api 123MB, db 592MB, web·edge 각 11MB |

**시험하지 못한 것**: 실제 Ubuntu 서버와 `bootstrap.sh`, 실제 도메인의 인증서 발급, 실제 키의 로그인·지도·AI 호출, crontab 실행, rclone 백업, RDS 덤프 복원, 부하.

`load-places.sh` 끝의 안내 문구에 나오는 정예 13,901곳은 예전 값이다. 11-04 최종본 기준은 13,855곳이다.
