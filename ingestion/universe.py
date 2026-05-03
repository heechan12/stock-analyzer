"""대상 종목 유니버스 (KOSPI 시총 상위, NASDAQ100) 정의.

KOSPI200 인덱스 구성종목 API(`get_index_portfolio_deposit_file`)는
KRX 사이트 변경에 취약해서 종종 빈 결과를 반환하므로,
더 안정적인 시총 API로 우회. 시총 상위 200은 실제 KOSPI200과 ~95% 일치.

NASDAQ100은 분기마다 변동되므로 Wikipedia 동적 조회 + fallback.
"""
from __future__ import annotations

from datetime import datetime, timedelta

from pykrx import stock as krx


# ─────────────────────────────────────────────────────
# KOSPI 시총 상위 (KOSPI200 근사)
# ─────────────────────────────────────────────────────

# 최근 영업일 시총 API가 모두 실패할 때 사용할 핵심 종목 fallback (시총 상위 ~30개).
# pykrx 자체가 안 돌면 어차피 가격 수집도 안 되지만, 최소한 stocks 테이블은 채워둠.
KOSPI_TOP_FALLBACK: list[str] = [
    "005930",  # 삼성전자
    "000660",  # SK하이닉스
    "373220",  # LG에너지솔루션
    "207940",  # 삼성바이오로직스
    "005380",  # 현대차
    "005935",  # 삼성전자우
    "000270",  # 기아
    "068270",  # 셀트리온
    "035420",  # NAVER
    "012450",  # 한화에어로스페이스
    "035720",  # 카카오
    "105560",  # KB금융
    "028260",  # 삼성물산
    "055550",  # 신한지주
    "032830",  # 삼성생명
    "066570",  # LG전자
    "086790",  # 하나금융지주
    "015760",  # 한국전력
    "017670",  # SK텔레콤
    "316140",  # 우리금융지주
    "138040",  # 메리츠금융지주
    "033780",  # KT&G
    "003550",  # LG
    "010130",  # 고려아연
    "024110",  # 기업은행
    "030200",  # KT
    "009150",  # 삼성전기
    "011200",  # HMM
    "267260",  # HD현대일렉트릭
    "010950",  # S-Oil
]


def get_kospi200_tickers() -> list[str]:
    """KOSPI 시총 상위 ~200개 종목 (KOSPI200 근사).

    KRX 인덱스 API보다 시총 API가 안정적. 최근 7일 중 데이터가 있는 영업일을
    찾아서 시총 상위 200개를 반환. 모두 실패하면 fallback 리스트 사용.
    """
    last_err: Exception | None = None
    for offset in range(0, 7):
        d = datetime.now() - timedelta(days=offset)
        date_str = d.strftime("%Y%m%d")
        try:
            df = krx.get_market_cap(date_str, market="KOSPI")
            if df is None or df.empty or "시가총액" not in df.columns:
                continue
            tickers = df.nlargest(200, "시가총액").index.astype(str).tolist()
            print(f"  KOSPI 시총 기준 {len(tickers)}개 ({date_str} 기준)")
            return tickers
        except Exception as e:
            last_err = e
            continue

    print(f"[warn] pykrx KOSPI 시총 조회가 7일 동안 모두 실패. fallback 사용. "
          f"마지막 에러: {last_err}")
    return KOSPI_TOP_FALLBACK.copy()


# ─────────────────────────────────────────────────────
# NASDAQ100
# ─────────────────────────────────────────────────────

NASDAQ100_FALLBACK: list[str] = [
    "AAPL", "MSFT", "GOOGL", "GOOG", "AMZN", "NVDA", "META", "TSLA",
    "AVGO", "COST", "ASML", "AMD", "NFLX", "ADBE", "PEP", "CSCO",
    "TMUS", "INTC", "CMCSA", "QCOM", "AMGN", "INTU", "TXN", "AMAT",
    "HON", "BKNG", "ISRG", "VRTX", "SBUX", "GILD", "LRCX", "MDLZ",
    "ADI", "REGN", "MU", "PANW", "KLAC", "ABNB", "SNPS", "CDNS",
    "MELI", "ADP", "MAR", "FTNT", "CRWD", "ORLY", "MNST", "KDP",
    "PYPL", "CTAS", "NXPI", "CSX", "AEP", "MRVL", "PCAR", "ROST",
    "ADSK", "LULU", "ODFL", "BIIB", "EXC", "IDXX", "AZN", "KHC",
    "DXCM", "FAST", "EA", "CTSH", "VRSK", "ON", "ANSS", "DDOG",
    "ILMN", "CDW", "XEL", "WBD", "ZS", "DLTR", "GEHC", "FANG",
    "TEAM", "MCHP", "BKR", "ALGN",
]


def get_nasdaq100_tickers() -> list[str]:
    """NASDAQ100 구성종목.

    Wikipedia 표 동적 조회 시도, 실패 시 fallback.
    분기마다 종목 변동 있으므로 정기적인 검증 권장.
    """
    try:
        import io  # noqa: WPS433
        import pandas as pd  # noqa: WPS433
        import requests  # noqa: WPS433

        url = "https://en.wikipedia.org/wiki/Nasdaq-100"
        # Wikipedia는 default User-Agent를 차단 → 명시 필요
        resp = requests.get(
            url,
            headers={"User-Agent": "Mozilla/5.0 stock-analyzer/1.0"},
            timeout=15,
        )
        resp.raise_for_status()
        tables = pd.read_html(io.StringIO(resp.text))
        for t in tables:
            cols = set(t.columns.astype(str))
            ticker_col = next(
                (c for c in ("Ticker", "Symbol", "Ticker symbol") if c in cols), None
            )
            if not ticker_col:
                continue
            tickers = t[ticker_col].dropna().astype(str).tolist()
            if 80 <= len(tickers) <= 110:
                return [t.strip().upper() for t in tickers]
        raise ValueError("NASDAQ100 구성종목 표를 찾지 못함")
    except Exception as e:
        print(f"[warn] Wikipedia 조회 실패, fallback 사용: {e}")
        return NASDAQ100_FALLBACK.copy()


if __name__ == "__main__":
    kospi = get_kospi200_tickers()
    nasdaq = get_nasdaq100_tickers()
    print(f"KOSPI: {len(kospi)}개 (예: {kospi[:5]})")
    print(f"NASDAQ100: {len(nasdaq)}개 (예: {nasdaq[:5]})")
