-- =====================================================
-- 주식 지표 분석 앱 — DB 스키마 (Supabase / PostgreSQL 15+)
-- =====================================================
-- 사용법: Supabase 대시보드 > SQL Editor 에 전체 붙여넣고 Run
-- 적용 대상: KOSPI / KOSDAQ / NASDAQ / NYSE 종목
-- 멱등성: 모든 CREATE 문에 IF NOT EXISTS 사용 → 재실행 안전
-- =====================================================


-- ─────────────────────────────────────────────────────
-- 0. 확장 (검색 성능용)
-- ─────────────────────────────────────────────────────
CREATE EXTENSION IF NOT EXISTS pg_trgm;   -- 종목명/티커 부분일치 검색용


-- ─────────────────────────────────────────────────────
-- 1. 종목 마스터
-- ─────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS stocks (
  id          BIGSERIAL PRIMARY KEY,
  ticker      TEXT NOT NULL,                                    -- '005930', 'AAPL'
  name        TEXT NOT NULL,                                    -- '삼성전자', 'Apple Inc.'
  name_en     TEXT,                                             -- 영문명 (한국 종목)
  market      TEXT NOT NULL CHECK (market IN ('KOSPI','KOSDAQ','NASDAQ','NYSE')),
  sector      TEXT,                                             -- '반도체', 'Technology'
  industry    TEXT,                                             -- 더 세부 분류
  currency    TEXT NOT NULL DEFAULT 'KRW' CHECK (currency IN ('KRW','USD')),
  is_active   BOOLEAN NOT NULL DEFAULT TRUE,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (ticker, market)
);

CREATE INDEX IF NOT EXISTS idx_stocks_market
  ON stocks(market) WHERE is_active;
CREATE INDEX IF NOT EXISTS idx_stocks_sector
  ON stocks(sector) WHERE is_active;
-- 부분일치 검색 (ILIKE '%삼성%') 빠르게
CREATE INDEX IF NOT EXISTS idx_stocks_name_trgm
  ON stocks USING gin (name gin_trgm_ops);
CREATE INDEX IF NOT EXISTS idx_stocks_ticker_trgm
  ON stocks USING gin (ticker gin_trgm_ops);


-- ─────────────────────────────────────────────────────
-- 2. 일별 가격 + 시총 + 일별 밸류에이션
-- ─────────────────────────────────────────────────────
-- pykrx는 일별 PER/PBR/배당수익률을 한 번에 반환하므로 같은 테이블에 통합.
-- 미국 종목은 yfinance에서 가격만 받고 PER/PBR은 분기 재무로부터 계산해서 채움.
CREATE TABLE IF NOT EXISTS daily_prices (
  stock_id        BIGINT NOT NULL REFERENCES stocks(id) ON DELETE CASCADE,
  date            DATE   NOT NULL,
  open            NUMERIC(20, 4),
  high            NUMERIC(20, 4),
  low             NUMERIC(20, 4),
  close           NUMERIC(20, 4) NOT NULL,
  volume          BIGINT,
  market_cap      NUMERIC(28, 2),                               -- 시가총액 (해당일 종가 기준)
  per             NUMERIC(12, 4),                               -- 주가수익비율
  pbr             NUMERIC(12, 4),                               -- 주가순자산비율
  psr             NUMERIC(12, 4),                               -- 주가매출비율 (선택)
  dividend_yield  NUMERIC(8, 4),                                -- 배당수익률 (%)
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (stock_id, date)
);

CREATE INDEX IF NOT EXISTS idx_daily_prices_date
  ON daily_prices(date DESC);


-- ─────────────────────────────────────────────────────
-- 3. 분기 재무지표 (DART OpenAPI / SEC EDGAR)
-- ─────────────────────────────────────────────────────
-- ROE/ROA/부채비율은 원자료(매출/이익/자산/자본/부채)에서 계산 가능하지만,
-- 미리 계산해서 저장해두면 차트 API 응답이 빨라집니다.
CREATE TABLE IF NOT EXISTS financials_quarterly (
  stock_id          BIGINT NOT NULL REFERENCES stocks(id) ON DELETE CASCADE,
  fiscal_year       INT  NOT NULL,
  fiscal_quarter    INT  NOT NULL CHECK (fiscal_quarter BETWEEN 1 AND 4),
  report_date       DATE,                                       -- 공시일

  -- 손익계산서 (단위: 통화 기본 단위. KRW=원, USD=달러)
  revenue           NUMERIC(24, 2),                             -- 매출액
  operating_income  NUMERIC(24, 2),                             -- 영업이익
  net_income        NUMERIC(24, 2),                             -- 당기순이익

  -- 재무상태표
  total_assets      NUMERIC(24, 2),                             -- 총자산
  total_equity      NUMERIC(24, 2),                             -- 자본총계
  total_debt        NUMERIC(24, 2),                             -- 총부채

  -- 주당지표
  eps               NUMERIC(12, 4),                             -- 주당순이익
  bps               NUMERIC(12, 4),                             -- 주당순자산

  -- 비율 지표 (사전 계산)
  roe               NUMERIC(8, 4),                              -- 자기자본이익률 (%)
  roa               NUMERIC(8, 4),                              -- 총자산이익률 (%)
  debt_ratio        NUMERIC(8, 4),                              -- 부채비율 (%)

  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (stock_id, fiscal_year, fiscal_quarter)
);

CREATE INDEX IF NOT EXISTS idx_financials_period
  ON financials_quarterly(fiscal_year DESC, fiscal_quarter DESC);


-- ─────────────────────────────────────────────────────
-- 4. 데이터 수집 로그 (디버깅 / 운영용)
-- ─────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS ingestion_log (
  id                BIGSERIAL PRIMARY KEY,
  job_name          TEXT NOT NULL,                              -- 'daily_prices_kospi', 'financials_dart' 등
  status            TEXT NOT NULL CHECK (status IN ('running','success','failed','partial')),
  started_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  finished_at       TIMESTAMPTZ,
  records_inserted  INT,
  records_updated   INT,
  error_message     TEXT
);

CREATE INDEX IF NOT EXISTS idx_ingestion_log_started
  ON ingestion_log(started_at DESC);


-- ─────────────────────────────────────────────────────
-- 5. RLS (Row Level Security) — 읽기 전용 공개 데이터
-- ─────────────────────────────────────────────────────
-- Supabase 권장: RLS는 항상 ON. 우리 데이터는 공개 시세이므로 SELECT만 누구에게나 허용.
-- INSERT/UPDATE/DELETE는 service_role 키만 (RLS를 우회) → GitHub Actions에서만 가능.
ALTER TABLE stocks                ENABLE ROW LEVEL SECURITY;
ALTER TABLE daily_prices          ENABLE ROW LEVEL SECURITY;
ALTER TABLE financials_quarterly  ENABLE ROW LEVEL SECURITY;
ALTER TABLE ingestion_log         ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "anyone can read stocks"        ON stocks;
DROP POLICY IF EXISTS "anyone can read daily_prices"  ON daily_prices;
DROP POLICY IF EXISTS "anyone can read financials"    ON financials_quarterly;

CREATE POLICY "anyone can read stocks"
  ON stocks FOR SELECT USING (true);
CREATE POLICY "anyone can read daily_prices"
  ON daily_prices FOR SELECT USING (true);
CREATE POLICY "anyone can read financials"
  ON financials_quarterly FOR SELECT USING (true);
-- ingestion_log는 정책 없음 → anon 접근 불가 (운영자만 봄)


-- ─────────────────────────────────────────────────────
-- 6. updated_at 자동 갱신 트리거
-- ─────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION trigger_set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS set_updated_at_stocks ON stocks;
CREATE TRIGGER set_updated_at_stocks
  BEFORE UPDATE ON stocks
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();


-- ─────────────────────────────────────────────────────
-- 7. (참고) 자주 쓸 쿼리 예시 — 실제 실행은 X, 주석 참고용
-- ─────────────────────────────────────────────────────
-- 종목 검색 (이름 또는 티커 부분일치)
--   SELECT id, ticker, name, market, sector
--   FROM stocks
--   WHERE is_active
--     AND (name ILIKE '%삼성%' OR ticker ILIKE '%삼성%')
--   LIMIT 20;
--
-- 1년치 일봉 + PER 추이
--   SELECT date, close, market_cap, per, pbr
--   FROM daily_prices
--   WHERE stock_id = $1
--     AND date >= CURRENT_DATE - INTERVAL '1 year'
--   ORDER BY date;
--
-- 같은 섹터 평균 PER (산업군 비교용)
--   SELECT s.sector, AVG(dp.per) AS avg_per
--   FROM stocks s
--   JOIN daily_prices dp ON dp.stock_id = s.id
--   WHERE s.sector = '반도체'
--     AND dp.date = (SELECT MAX(date) FROM daily_prices)
--   GROUP BY s.sector;


-- =====================================================
-- 끝. 실행 후 좌측 Database > Tables 에서 4개 테이블 확인.
-- =====================================================
