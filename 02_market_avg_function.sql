-- =====================================================
-- 시장 평균 (KOSPI / NASDAQ) PER, PBR 계산 함수
-- =====================================================
-- 사용법: Supabase 대시보드 > SQL Editor 에 전체 붙여넣고 Run
-- 멱등성: CREATE OR REPLACE — 재실행 안전
-- =====================================================


CREATE OR REPLACE FUNCTION public.get_market_averages(
  p_market TEXT,
  p_date DATE DEFAULT NULL
)
RETURNS TABLE (
  market         TEXT,
  ref_date       DATE,
  avg_per        NUMERIC,
  avg_pbr        NUMERIC,
  median_per     NUMERIC,
  median_pbr     NUMERIC,
  sample_count   INT
)
LANGUAGE plpgsql
SECURITY INVOKER
AS $$
DECLARE
  target_date DATE;
BEGIN
  -- 가장 최근 거래일을 자동 선택 (또는 지정된 날짜)
  IF p_date IS NULL THEN
    SELECT MAX(date) INTO target_date FROM daily_prices;
  ELSE
    target_date := p_date;
  END IF;

  RETURN QUERY
  SELECT
    p_market::TEXT,
    target_date,
    AVG(dp.per)::NUMERIC,
    AVG(dp.pbr)::NUMERIC,
    PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY dp.per)::NUMERIC AS median_per,
    PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY dp.pbr)::NUMERIC AS median_pbr,
    COUNT(*)::INT
  FROM stocks s
  JOIN daily_prices dp ON dp.stock_id = s.id
  WHERE s.market = p_market
    AND s.is_active
    AND dp.date = target_date
    AND dp.per IS NOT NULL AND dp.per > 0
    AND dp.pbr IS NOT NULL AND dp.pbr > 0;
END;
$$;

-- anon 권한으로 호출할 수 있도록 부여
GRANT EXECUTE ON FUNCTION public.get_market_averages(TEXT, DATE) TO anon, authenticated;


-- =====================================================
-- 동작 검증
-- =====================================================
-- KOSPI 평균 — 약 200개 종목의 PER/PBR 평균/중앙값이 나와야 함
SELECT * FROM public.get_market_averages('KOSPI');

-- NASDAQ — phase 1에서는 PER/PBR이 NULL이라 sample_count = 0
SELECT * FROM public.get_market_averages('NASDAQ');
