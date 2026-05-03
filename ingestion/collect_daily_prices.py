"""일별 가격/시총/PER/PBR 수집.

KOSPI: pykrx로 OHLCV + 시총 + PER/PBR/배당수익률을 한 번에 수집.
NASDAQ: yfinance.download로 가격 batch 수집 (PER/PBR은 phase 2).

실행:
    python -m ingestion.collect_daily_prices [DAYS]

DAYS: 오늘 기준 며칠치를 가져올지. 기본 5 (주말/휴장일 보정).
초기 백필은 1825 (5년) 정도로 한 번 실행.
"""
from __future__ import annotations

import sys
import time
from datetime import date, timedelta

import pandas as pd
import yfinance as yf
from pykrx import stock as krx

from .db import fetch_ticker_id_map, log_job, upsert_many


# ─────────────────────────────────────────────────────
# KOSPI
# ─────────────────────────────────────────────────────

def fetch_kospi_daily(start: date, end: date) -> list[tuple]:
    """KOSPI 일별 가격 + 시총 + PER + PBR + 배당수익률.

    pykrx는 종목당 3회 호출(OHLCV, market_cap, fundamental)이 필요하지만
    KRX 데이터를 가장 안정적으로 가져올 수 있는 라이브러리.
    """
    id_map = fetch_ticker_id_map("KOSPI")
    if not id_map:
        print("[warn] stocks 테이블에 KOSPI 종목이 없음. collect_stocks 먼저 실행.")
        return []

    start_str = start.strftime("%Y%m%d")
    end_str = end.strftime("%Y%m%d")
    rows: list[tuple] = []

    for i, (ticker, sid) in enumerate(id_map.items(), 1):
        try:
            ohlcv = krx.get_market_ohlcv(start_str, end_str, ticker)
            cap = krx.get_market_cap(start_str, end_str, ticker)
            fund = krx.get_market_fundamental(start_str, end_str, ticker)

            if ohlcv.empty:
                continue

            df = ohlcv.join(cap[["시가총액"]], how="left").join(
                fund[["PER", "PBR", "DIV"]], how="left"
            )

            for d, r in df.iterrows():
                close = r.get("종가")
                if pd.isna(close):
                    continue
                rows.append((
                    sid,
                    d.date() if hasattr(d, "date") else d,
                    _safe_float(r.get("시가")),
                    _safe_float(r.get("고가")),
                    _safe_float(r.get("저가")),
                    float(close),
                    _safe_int(r.get("거래량")),
                    _safe_float(r.get("시가총액")),
                    _safe_float(r.get("PER")),
                    _safe_float(r.get("PBR")),
                    _safe_float(r.get("DIV")),
                ))
        except Exception as e:
            print(f"[warn] KOSPI {ticker} 조회 실패: {e}")

        if i % 20 == 0:
            print(f"  KOSPI 진행 {i}/{len(id_map)} ...")
        time.sleep(0.05)  # KRX 친화적 호출 간격

    return rows


# ─────────────────────────────────────────────────────
# NASDAQ
# ─────────────────────────────────────────────────────

def fetch_nasdaq_daily(start: date, end: date) -> list[tuple]:
    """NASDAQ 일별 OHLCV (yfinance batch download).

    PER/PBR은 일별 시계열로는 yfinance가 제공하지 않으므로
    phase 2에서 분기 재무 + 일별 종가로 자체 계산 예정.
    """
    id_map = fetch_ticker_id_map("NASDAQ")
    if not id_map:
        print("[warn] stocks 테이블에 NASDAQ 종목이 없음.")
        return []

    tickers = list(id_map.keys())
    print(f"  NASDAQ batch download: {len(tickers)}개 종목, "
          f"{start} ~ {end}")

    data = yf.download(
        tickers=" ".join(tickers),
        start=start,
        end=end + timedelta(days=1),  # yfinance end는 exclusive
        group_by="ticker",
        auto_adjust=False,
        progress=False,
        threads=True,
    )

    rows: list[tuple] = []
    for t in tickers:
        sid = id_map[t]
        try:
            df = data[t] if len(tickers) > 1 else data
        except KeyError:
            continue
        if df is None or df.empty:
            continue

        for d, r in df.iterrows():
            close = r.get("Close")
            if pd.isna(close):
                continue
            rows.append((
                sid,
                d.date() if hasattr(d, "date") else d,
                _safe_float(r.get("Open")),
                _safe_float(r.get("High")),
                _safe_float(r.get("Low")),
                float(close),
                _safe_int(r.get("Volume")),
                None,  # market_cap (phase 2)
                None,  # PER (phase 2)
                None,  # PBR (phase 2)
                None,  # dividend_yield (phase 2)
            ))

    return rows


# ─────────────────────────────────────────────────────
# helpers
# ─────────────────────────────────────────────────────

def _safe_float(v):
    if v is None or pd.isna(v):
        return None
    try:
        f = float(v)
        return f if f != 0 else None
    except (TypeError, ValueError):
        return None


def _safe_int(v):
    if v is None or pd.isna(v):
        return None
    try:
        return int(v)
    except (TypeError, ValueError):
        return None


# ─────────────────────────────────────────────────────
# main
# ─────────────────────────────────────────────────────

def main(days: int = 5) -> None:
    end = date.today()
    start = end - timedelta(days=days)
    print(f"수집 기간: {start} ~ {end} ({days}일)")

    with log_job("collect_daily_prices") as log:
        rows: list[tuple] = []
        rows.extend(fetch_kospi_daily(start, end))
        rows.extend(fetch_nasdaq_daily(start, end))

        print(f"총 {len(rows)} row 수집, upsert 중 ...")
        affected = upsert_many(
            table="daily_prices",
            columns=[
                "stock_id", "date", "open", "high", "low", "close",
                "volume", "market_cap", "per", "pbr", "dividend_yield",
            ],
            rows=rows,
            conflict_keys=["stock_id", "date"],
        )
        log.records_inserted = affected
        print(f"daily_prices upsert 완료: {affected}개")


if __name__ == "__main__":
    days = int(sys.argv[1]) if len(sys.argv) > 1 else 5
    main(days)
