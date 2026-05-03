/// 시장(KOSPI/NASDAQ) 단위 PER/PBR 평균/중앙값.
class MarketAverages {
  final String market;
  final DateTime refDate;
  final double? avgPer;
  final double? avgPbr;
  final double? medianPer;
  final double? medianPbr;
  final int sampleCount;

  const MarketAverages({
    required this.market,
    required this.refDate,
    required this.avgPer,
    required this.avgPbr,
    required this.medianPer,
    required this.medianPbr,
    required this.sampleCount,
  });

  bool get hasData => sampleCount > 0;

  factory MarketAverages.fromJson(Map<String, dynamic> json) {
    return MarketAverages(
      market: json['market'] as String,
      refDate: DateTime.parse(json['ref_date'] as String),
      avgPer: (json['avg_per'] as num?)?.toDouble(),
      avgPbr: (json['avg_pbr'] as num?)?.toDouble(),
      medianPer: (json['median_per'] as num?)?.toDouble(),
      medianPbr: (json['median_pbr'] as num?)?.toDouble(),
      sampleCount: (json['sample_count'] as num?)?.toInt() ?? 0,
    );
  }
}
