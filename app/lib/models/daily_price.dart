/// `daily_prices` 테이블 행 모델.
class DailyPrice {
  final DateTime date;
  final double close;
  final double? open;
  final double? high;
  final double? low;
  final int? volume;
  final double? marketCap;
  final double? per;
  final double? pbr;
  final double? dividendYield;

  const DailyPrice({
    required this.date,
    required this.close,
    this.open,
    this.high,
    this.low,
    this.volume,
    this.marketCap,
    this.per,
    this.pbr,
    this.dividendYield,
  });

  factory DailyPrice.fromJson(Map<String, dynamic> json) {
    return DailyPrice(
      date: DateTime.parse(json['date'] as String),
      close: (json['close'] as num).toDouble(),
      open: (json['open'] as num?)?.toDouble(),
      high: (json['high'] as num?)?.toDouble(),
      low: (json['low'] as num?)?.toDouble(),
      volume: json['volume'] is int
          ? json['volume'] as int
          : (json['volume'] as num?)?.toInt(),
      marketCap: (json['market_cap'] as num?)?.toDouble(),
      per: (json['per'] as num?)?.toDouble(),
      pbr: (json['pbr'] as num?)?.toDouble(),
      dividendYield: (json['dividend_yield'] as num?)?.toDouble(),
    );
  }
}
