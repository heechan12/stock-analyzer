import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/daily_price.dart';
import '../models/market_averages.dart';
import '../models/stock.dart';
import '../utils/format.dart';

/// Supabase의 `stocks`, `daily_prices` 테이블 접근 서비스.
class StockService {
  final SupabaseClient _client;

  StockService(this._client);

  /// 이름 또는 티커 부분일치 검색.
  ///
  /// pg_trgm GIN 인덱스가 ILIKE 부분일치를 빠르게 처리.
  /// PostgREST의 ilike 필터는 와일드카드로 `*`를 사용.
  Future<List<Stock>> searchStocks(String query, {int limit = 50}) async {
    final q = query.trim();
    if (q.isEmpty) return [];

    // 와일드카드/이스케이프 — 사용자 입력에 % 또는 _가 있어도 안전하게
    final safe = q.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');
    final pattern = '*$safe*';

    final response = await _client
        .from('stocks')
        .select('id, ticker, name, name_en, market, sector, industry, currency')
        .or('name.ilike.$pattern,ticker.ilike.$pattern')
        .order('market', ascending: true)
        .order('ticker', ascending: true)
        .limit(limit);

    return (response as List)
        .map((e) => Stock.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// 특정 종목의 [from] ~ [to] 일별 가격을 날짜 오름차순으로 반환.
  Future<List<DailyPrice>> fetchDailyPrices({
    required int stockId,
    required DateTime from,
    required DateTime to,
  }) async {
    final response = await _client
        .from('daily_prices')
        .select('date, open, high, low, close, volume, market_cap, per, pbr, dividend_yield')
        .eq('stock_id', stockId)
        .gte('date', formatIsoDate(from))
        .lte('date', formatIsoDate(to))
        .order('date', ascending: true);

    return (response as List)
        .map((e) => DailyPrice.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// 시장 평균(PER/PBR) — Supabase RPC 호출.
  /// `02_market_avg_function.sql`의 함수가 사전에 적용되어 있어야 함.
  /// NASDAQ은 phase 1에서 PER/PBR이 NULL이라 sample_count가 0일 수 있음 (그땐 hasData=false).
  Future<MarketAverages?> fetchMarketAverages(String market) async {
    final response = await _client.rpc(
      'get_market_averages',
      params: {'p_market': market},
    );

    if (response is List && response.isNotEmpty) {
      return MarketAverages.fromJson(response.first as Map<String, dynamic>);
    }
    return null;
  }
}
