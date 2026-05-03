# 데이터 수집 셋업 가이드 (2단계)

매일 장 마감 후 GitHub Actions가 자동으로 KOSPI200 + NASDAQ100 데이터를 Supabase에 적재하도록 만듭니다.

## 폴더 구조

이 단계에서 만들어진 파일은 다음과 같습니다.

```
주식 지표 프로젝트/
├── 01_supabase_setup_guide.md
├── 01_schema.sql
├── 02_data_collection_guide.md      ← 이 파일
├── .gitignore
├── ingestion/                       ← Python 수집 스크립트
│   ├── __init__.py
│   ├── requirements.txt
│   ├── .env.example
│   ├── db.py                        ← DB 연결 + bulk upsert + 로깅
│   ├── universe.py                  ← KOSPI200/NASDAQ100 티커 리스트
│   ├── collect_stocks.py            ← 종목 마스터 (주 1회)
│   └── collect_daily_prices.py      ← 일별 가격/시총/PER/PBR (매일)
└── .github/
    └── workflows/
        ├── collect_daily.yml        ← 매일 cron
        └── collect_stocks_weekly.yml ← 주 1회 cron
```

## 1. GitHub repo 만들기

1. https://github.com/new
2. Repository name: `stock-analyzer` (자유)
3. **Public 추천** — Public repo는 GitHub Actions 시간 무제한 (Private은 월 2,000분 제한)
4. README 체크 안 함 (이미 파일 있음)
5. Create repository

이 폴더(`주식 지표 프로젝트`)를 그 repo에 푸시:

```bash
cd "주식 지표 프로젝트"
git init
git add .
git commit -m "init: schema + data ingestion"
git branch -M main
git remote add origin https://github.com/<USERNAME>/stock-analyzer.git
git push -u origin main
```

## 2. GitHub Secrets 등록

1단계에서 메모해둔 Supabase 연결정보를 repo Secret에 등록.

1. GitHub repo > **Settings** > **Secrets and variables** > **Actions**
2. **New repository secret** 두 개 추가:

| Name | Value |
|---|---|
| `SUPABASE_DB_URL` | `postgresql://postgres.xxxx:[PWD]@aws-0-ap-northeast-2.pooler.supabase.com:6543/postgres` |

연결문자열은 Supabase 대시보드 > **Project Settings** > **Database** > **Connection string** > **URI** 에서 복사. `[YOUR-PASSWORD]` 부분을 실제 DB 비밀번호로 교체.

> 포트 6543(pooler, transaction mode)을 사용하세요. GitHub Actions처럼 짧게 실행하는 작업에 적합합니다.

## 3. 로컬에서 한 번 테스트 (권장)

처음 한 번은 로컬에서 직접 돌려서 동작 확인.

```bash
cd "주식 지표 프로젝트"
python -m venv .venv
source .venv/bin/activate          # Windows: .venv\Scripts\activate
pip install -r ingestion/requirements.txt

# .env 파일 생성 (커밋되지 않음)
cp ingestion/.env.example ingestion/.env
# ingestion/.env 를 편집해서 SUPABASE_DB_URL 채우기

# 1) 종목 마스터 먼저 (1회)
python -m ingestion.collect_stocks

# 2) 5년치 백필 (오래 걸림, 약 10~15분)
python -m ingestion.collect_daily_prices 1825

# 이후 매일은 5일치만 가져오면 충분
python -m ingestion.collect_daily_prices 5
```

Supabase 대시보드 > **Table Editor** > `stocks` / `daily_prices` 에서 데이터가 들어왔는지 확인.

## 4. GitHub Actions 활성화

푸시 후 자동 활성화됩니다. 수동 실행으로 먼저 검증:

1. GitHub repo > **Actions** 탭
2. 좌측 **Daily data collection** 선택
3. 우측 **Run workflow** > **Run workflow** 클릭
4. 1~3분 후 초록 체크 표시 확인

이후 cron 자동 실행 시간:
- **18:30 KST 평일** — KRX 마감(15:30) 후 1시간 여유
- **06:30 KST 평일** — NASDAQ 마감(미국 동부 16:00) 후

## 5. 수집되는 데이터 요약

### `stocks` 테이블 (주 1회 갱신)
- KOSPI200 + NASDAQ100 = 약 300개
- ticker, name, market, sector, industry, currency

### `daily_prices` 테이블 (매일 갱신)
- KOSPI: pykrx에서 가격 + 시총 + PER + PBR + 배당수익률을 한 번에 받음
- NASDAQ: yfinance로 가격만 받음 (PER/PBR은 phase 2에서 분기 재무로 채움)

## 6. MVP 범위 — 의도적으로 뺀 것들

phase 2 또는 그 이후로 미룬 항목:
- **분기 재무 (매출/영업이익/순이익 등)** — DART OpenAPI 통합이 필요
- **NASDAQ의 PER/PBR** — yfinance `.info`로 받을 수 있지만 일별 추이는 X
- **섹터 자동분류** — KOSPI는 KRX 산업분류 별도 호출, NASDAQ은 yfinance.info에서 받지만 표준화 필요
- **KOSDAQ / S&P500** — 유니버스 확장은 코드 수정만으로 가능

이 정도가 MVP 단계에서 차트로 보여주기에 충분합니다.

## 7. 무료 tier 사용량 추정

- GitHub Actions: 일 1회 × 평일 × ~3분 = 월 ~60분 (Public이면 무제한, Private 2000분 한도의 3%)
- Supabase egress: 데이터 INSERT는 egress가 아닌 ingress, 무관
- Supabase DB 용량: 5년치 + 매일 누적 → 첫 해 ~50MB, 이후 연 ~10MB 증가

## 8. 트러블슈팅

| 증상 | 원인 / 해결 |
|---|---|
| `psycopg2.OperationalError: connection refused` | `SUPABASE_DB_URL`의 비밀번호 확인. 포트 6543 (pooler) 사용 권장 |
| `pykrx`가 빈 결과 반환 | KRX 휴장일이거나 IP가 KRX 차단. GitHub Actions는 미국 IP라 보통 OK |
| `yfinance` rate limit | 짧은 시간에 너무 많이 호출. 스크립트는 `time.sleep` 포함되어 있음 |
| Actions에서 "Workflow does not exist" | `.github/workflows/` 경로와 파일명이 정확한지 확인 |
| Supabase 프로젝트 일시중지 | 7일 무활동 시 발생. 대시보드에서 "Restore" 클릭하면 즉시 복구 |

---

## 다음 단계 (3단계 미리보기)

데이터가 잘 쌓이는 게 확인되면 다음은 **백엔드 API + Flutter 프론트엔드** 입니다.
- Supabase Edge Function (또는 PostgREST 직접) 으로 종목 검색 / 차트 / 비교 API
- Flutter 프로젝트 초기화 + `fl_chart`로 첫 차트 그리기
- Cloudflare Pages 배포

이 단계에서 막히는 점이나 첫 백필 결과(레코드 수, 에러 등) 공유해주시면 3단계로 넘어가겠습니다.
