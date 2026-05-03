"""DB 연결 + bulk upsert + ingestion_log 헬퍼.

Supabase는 PostgreSQL이라 표준 psycopg2로 접속 가능.
포트 6543 (PgBouncer transaction mode) 사용 권장 — GitHub Actions처럼
짧게 실행하는 작업에 적합하고 connection limit 부담이 없음.
"""
from __future__ import annotations

import os
from contextlib import contextmanager
from datetime import datetime, timezone
from typing import Iterable, Sequence

import psycopg2
import psycopg2.extras
from dotenv import load_dotenv

load_dotenv(dotenv_path=os.path.join(os.path.dirname(__file__), ".env"))

SUPABASE_DB_URL = os.environ.get("SUPABASE_DB_URL")
if not SUPABASE_DB_URL:
    raise RuntimeError(
        "SUPABASE_DB_URL 환경변수가 설정되지 않았습니다. "
        "ingestion/.env 파일을 만들거나 GitHub Secrets를 확인하세요."
    )


@contextmanager
def get_conn():
    """커밋/롤백/클로즈를 자동 처리하는 connection context."""
    conn = psycopg2.connect(SUPABASE_DB_URL)
    try:
        yield conn
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


def upsert_many(
    table: str,
    columns: Sequence[str],
    rows: Iterable[Sequence],
    conflict_keys: Sequence[str],
    update_columns: Sequence[str] | None = None,
    page_size: int = 1000,
) -> int:
    """ON CONFLICT DO UPDATE 형식의 bulk upsert.

    Args:
        table:           테이블명 (예: 'stocks')
        columns:         INSERT 할 컬럼 순서
        rows:            튜플의 iterable
        conflict_keys:   UNIQUE 제약 컬럼 (이 키 충돌 시 UPDATE)
        update_columns:  업데이트 할 컬럼. None이면 conflict_keys 외 전체.
        page_size:       한 번에 보내는 row 수 (메모리 vs RTT 트레이드오프)

    Returns:
        영향받은 row 수 (psycopg2의 rowcount, INSERT+UPDATE 합)
    """
    rows = list(rows)
    if not rows:
        return 0

    cols_sql = ", ".join(columns)
    conflict_sql = ", ".join(conflict_keys)

    if update_columns is None:
        update_columns = [c for c in columns if c not in conflict_keys]

    if update_columns:
        update_sql = ", ".join(f"{c} = EXCLUDED.{c}" for c in update_columns)
        conflict_action = f"DO UPDATE SET {update_sql}"
    else:
        conflict_action = "DO NOTHING"

    sql = (
        f"INSERT INTO {table} ({cols_sql}) VALUES %s "
        f"ON CONFLICT ({conflict_sql}) {conflict_action}"
    )

    # execute_values는 내부적으로 page_size 단위로 쪼개 보내지만 cursor.rowcount는
    # 마지막 배치 결과만 반영함 → 직접 배치를 돌려서 누적 카운트.
    total = 0
    with get_conn() as conn:
        with conn.cursor() as cur:
            for i in range(0, len(rows), page_size):
                batch = rows[i:i + page_size]
                psycopg2.extras.execute_values(cur, sql, batch)
                total += cur.rowcount
    return total


# ─────────────────────────────────────────────────────
# ingestion_log 헬퍼
# ─────────────────────────────────────────────────────

class _JobLog:
    """log_job() 컨텍스트 안에서 카운터 갱신용."""
    records_inserted: int = 0
    records_updated: int = 0


@contextmanager
def log_job(job_name: str):
    """작업 시작/종료를 ingestion_log에 자동 기록.

    사용:
        with log_job('daily_prices') as log:
            ...
            log.records_inserted = 12345
    """
    started = datetime.now(timezone.utc)

    with get_conn() as conn, conn.cursor() as cur:
        cur.execute(
            "INSERT INTO ingestion_log (job_name, status, started_at) "
            "VALUES (%s, 'running', %s) RETURNING id",
            (job_name, started),
        )
        log_id = cur.fetchone()[0]

    job_log = _JobLog()
    try:
        yield job_log
        with get_conn() as conn, conn.cursor() as cur:
            cur.execute(
                "UPDATE ingestion_log SET status='success', finished_at=NOW(), "
                "records_inserted=%s, records_updated=%s WHERE id=%s",
                (job_log.records_inserted, job_log.records_updated, log_id),
            )
    except Exception as e:
        with get_conn() as conn, conn.cursor() as cur:
            cur.execute(
                "UPDATE ingestion_log SET status='failed', finished_at=NOW(), "
                "error_message=%s WHERE id=%s",
                (str(e)[:1000], log_id),
            )
        raise


def fetch_active_tickers(market: str) -> list[str]:
    """stocks 테이블에서 활성 티커 목록 조회."""
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute(
            "SELECT ticker FROM stocks WHERE market = %s AND is_active ORDER BY ticker",
            (market,),
        )
        return [r[0] for r in cur.fetchall()]


def fetch_ticker_id_map(market: str) -> dict[str, int]:
    """{ticker: stock_id} 매핑."""
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute(
            "SELECT id, ticker FROM stocks WHERE market = %s AND is_active",
            (market,),
        )
        return {row[1]: row[0] for row in cur.fetchall()}
