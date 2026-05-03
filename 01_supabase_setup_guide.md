# Supabase 셋업 가이드 (1단계)

주식 지표 분석 앱의 DB·인증·API를 무료로 한 번에 묶어줄 BaaS로 Supabase를 사용합니다.
이 문서대로 따라하면 약 10분 안에 DB까지 셋업이 완료됩니다.

---

## 1. 계정 생성 & 프로젝트 만들기

1. https://supabase.com 접속 → **Start your project** → GitHub로 가입(권장)
2. 대시보드에서 **New project** 클릭
3. 입력값
   - **Organization**: 개인이면 자동 생성된 것 그대로 사용
   - **Project name**: `stock-analyzer` (자유)
   - **Database Password**: 강력한 비밀번호 생성 → **반드시 별도 저장**
     (분실 시 복구 불가, 비밀번호 재설정만 가능)
   - **Region**: `Northeast Asia (Seoul)` 선택 — 한국 사용자 응답 속도 ↑
   - **Pricing Plan**: `Free`
4. **Create new project** → 약 1~2분 후 준비 완료

---

## 2. 프로젝트 키 확인 (중요)

좌측 메뉴 **Project Settings** → **API** 에서 다음 값들을 안전하게 메모해두세요.

| 키 | 용도 | 노출 가능 여부 |
|---|---|---|
| **Project URL** (`https://xxxx.supabase.co`) | 모든 요청의 base URL | OK |
| **anon (public) key** | Flutter 앱 등 클라이언트에서 사용 | OK (공개되어도 RLS가 보호) |
| **service_role key** | GitHub Actions 등 서버 측 데이터 INSERT 용 | **절대 비공개** — GitHub Secrets에만 저장 |

> service_role 키가 노출되면 누구나 DB를 INSERT/UPDATE/DELETE 할 수 있습니다. 코드/커밋/스크린샷에 절대 포함하지 마세요.

---

## 3. 스키마 적용

1. 좌측 메뉴 **SQL Editor** → **New query**
2. 같은 폴더의 `01_schema.sql` 파일 내용을 **전체 복사** 후 붙여넣기
3. 우측 상단 **Run** (또는 `Cmd+Enter`) 클릭
4. 하단에 `Success. No rows returned` 표시되면 성공
5. 좌측 **Database** → **Tables** 에서 다음 4개 테이블 확인:
   - `stocks`
   - `daily_prices`
   - `financials_quarterly`
   - `ingestion_log`

---

## 4. 무료 tier 한계 — 미리 알아두기

| 항목 | 한계 | 우리 프로젝트 영향 |
|---|---|---|
| Database | 500 MB | KOSPI200+NASDAQ100 5년치 일봉 ≈ 50 MB 정도, 여유 있음 |
| Egress (송신) | 5 GB/월 | 차트 API 응답이 작아서 사용자 1,000명/월까지는 무난 |
| Auth users | 50,000 MAU | MVP에서 인증 안 쓰면 무관 |
| **자동 일시중지** | **활동 없으면 7일 후 일시중지** | GitHub Actions가 매일 INSERT 하므로 자동으로 active 유지됨 |
| Edge Functions | 500K 호출/월 | 일 1만 요청까지 가능 |

> 프로젝트가 일시중지되면 대시보드에서 "Restore" 한 번 누르면 즉시 복구됩니다 (데이터는 보존).

---

## 5. (선택) Connection String 확인

추후 Python 스크립트에서 직접 SQL로 INSERT 할 때 필요합니다.

**Project Settings** → **Database** → **Connection string** → **URI** 복사
- 형식: `postgresql://postgres:[YOUR-PASSWORD]@db.xxxxx.supabase.co:5432/postgres`
- 비밀번호 부분은 1단계에서 저장해둔 DB 비밀번호로 교체

GitHub Actions Secret 이름 추천:
- `SUPABASE_URL` → Project URL
- `SUPABASE_SERVICE_ROLE_KEY` → service_role key
- `SUPABASE_DB_URL` → Connection string (Python 스크립트용)

---

## 6. 잘 됐는지 확인 (간단 테스트)

SQL Editor에서 아래 쿼리 실행:

```sql
-- 테이블 목록 확인
SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'public'
ORDER BY table_name;

-- 더미 데이터 1건 INSERT
INSERT INTO stocks (ticker, name, market, sector, currency)
VALUES ('005930', '삼성전자', 'KOSPI', '반도체', 'KRW');

-- 조회
SELECT * FROM stocks;

-- 정리 (테스트 데이터 삭제)
DELETE FROM stocks WHERE ticker = '005930';
```

4개 테이블이 보이고 INSERT/SELECT가 정상 동작하면 1단계 완료입니다.

---

## 7. 다음 단계 미리보기

2단계에서는 이 DB에 실제 데이터를 채우는 작업을 합니다.
- Python 데이터 수집 스크립트 (`pykrx`, `yfinance`, `DART OpenAPI`)
- GitHub Actions cron 등록 (매일 장 마감 후 자동 실행)
- 첫 실행 시 5년치 백필(backfill)

---

막히는 부분이 있거나 1~2단계가 끝나면 알려주세요. 데이터 수집 스크립트로 넘어가겠습니다.
