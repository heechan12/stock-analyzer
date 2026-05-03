"""종목 마스터(stocks 테이블) 수집/갱신.

KOSPI200 + NASDAQ100 구성종목의 메타데이터를 수집해서 stocks에 upsert.
유니버스가 자주 바뀌지 않으므로 주 1회 실행이면 충분.

실행:
    python -m ingestion.collect_stocks
"""
from __future__ import annotations

import time

import yfinance as yf
from pykrx import stock as krx

from .db import log_job, upsert_many
from .universe import get_kospi200_tickers, get_nasdaq100_tickers


def fetch_kospi_rows(tickers: list[str]) -> list[tuple]:
    """KOSPI 종목명 + 섹터 (KRX 산업분류).

    Returns:
        (ticker, name, name_en, market, sector, industry, currency)
    """
    rows: list[tuple] = []
    for t in tickers:
        try:
            name = krx.get_market_ticker_name(t)
            # KRX 산업분류는 별도 호출이 무거우므로 phase 2.
            rows.append((t, name, None, "KOSPI", None, None, "KRW"))
        except Exception as e:
            print(f"[warn] KOSPI {t} 조회 실패: {e}")
    return rows


def fetch_nasdaq_rows(tickers: list[str]) -> list[tuple]:
    """NASDAQ 종목명 + 섹터/업종 (yfinance.info).

    info 호출은 ticker마다 1회 + 가벼운 sleep으로 rate-limit 회피.
    100개 기준 약 1~2분 소요.
    """
    rows: list[tuple] = []
    for t in tickers:
        try:
            info = yf.Ticker(t).info or {}
            name = info.get("longName") or info.get("shortName") or t
            sector = info.get("sector")
            industry = info.get("industry")
            rows.append((t, name, name, "NASDAQ", sector, industry, "USD"))
        except Exception as e:
            print(f"[warn] NASDAQ {t} info 조회 실패: {e}")
            rows.append((t, t, t, "NASDAQ", None, None, "USD"))
        time.sleep(0.1)  # rate-limit 안전장치
    return rows


def main() -> None:
    with log_job("collect_stocks") as log:
        kospi = get_kospi200_tickers()
        nasdaq = get_nasdaq100_tickers()
        print(f"KOSPI200: {len(kospi)}개 / NASDAQ100: {len(nasdaq)}개")

        rows: list[tuple] = []
        rows.extend(fetch_kospi_rows(kospi))
        rows.extend(fetch_nasdaq_rows(nasdaq))

        affected = upsert_many(
            table="stocks",
            columns=["ticker", "name", "name_en", "market", "sector", "industry", "currency"],
            rows=rows,
            conflict_keys=["ticker", "market"],
            update_columns=["name", "name_en", "sector", "industry", "currency"],
        )
        log.records_inserted = affected
        print(f"종목 마스터 upsert 완료: {affected}개")


if __name__ == "__main__":
    main()
