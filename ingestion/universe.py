"""대상 종목 유니버스 (KOSPI200, NASDAQ100) 정의.

KOSPI200은 pykrx로 매번 실시간 조회.
NASDAQ100은 분기마다 변동되므로 Wikipedia 동적 조회 + fallback 방식.
"""
from __future__ import annotations

from pykrx import stock as krx


# ─────────────────────────────────────────────────────
# KOSPI200
# ─────────────────────────────────────────────────────

def get_kospi200_tickers() -> list[str]:
    """KOSPI200 구성종목 6자리 코드 (pykrx에서 KRX 공식 데이터).

    인덱스 코드 1028 = KOSPI200.
    """
    return krx.get_index_portfolio_deposit_file("1028")


# ─────────────────────────────────────────────────────
# NASDAQ100 — Wikipedia 동적 조회 + 하드코딩 fallback
# ─────────────────────────────────────────────────────

NASDAQ100_FALLBACK: list[str] = [
    # 2026 초 기준 주요 구성종목 약 80개. Wikipedia 조회가 실패할 때만 사용.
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

    Wikipedia 표에서 동적 조회 시도, 실패 시 fallback.
    분기마다 종목이 변동되므로 주기적인 검증/업데이트 필요.
    """
    try:
        import pandas as pd  # noqa: WPS433  (지연 import)
        url = "https://en.wikipedia.org/wiki/Nasdaq-100"
        tables = pd.read_html(url)
        for t in tables:
            cols = set(t.columns.astype(str))
            ticker_col = next(
                (c for c in ("Ticker", "Symbol", "Ticker symbol") if c in cols), None
            )
            if not ticker_col:
                continue
            tickers = t[ticker_col].dropna().astype(str).tolist()
            # 약 100개 정도면 정상
            if 80 <= len(tickers) <= 110:
                return [t.strip().upper() for t in tickers]
        raise ValueError("NASDAQ100 구성종목 표를 찾지 못함")
    except Exception as e:
        print(f"[warn] Wikipedia 조회 실패, fallback 사용: {e}")
        return NASDAQ100_FALLBACK.copy()


if __name__ == "__main__":
    # 직접 실행하면 현재 유니버스 출력 (디버그용)
    kospi = get_kospi200_tickers()
    nasdaq = get_nasdaq100_tickers()
    print(f"KOSPI200: {len(kospi)}개 (예: {kospi[:5]})")
    print(f"NASDAQ100: {len(nasdaq)}개 (예: {nasdaq[:5]})")
