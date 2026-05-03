/// `stocks` 테이블 행 모델.
class Stock {
  final int id;
  final String ticker;
  final String name;
  final String? nameEn;
  final String market;          // KOSPI / KOSDAQ / NASDAQ / NYSE
  final String? sector;
  final String? industry;
  final String currency;        // KRW / USD

  const Stock({
    required this.id,
    required this.ticker,
    required this.name,
    this.nameEn,
    required this.market,
    this.sector,
    this.industry,
    required this.currency,
  });

  factory Stock.fromJson(Map<String, dynamic> json) {
    return Stock(
      id: json['id'] as int,
      ticker: json['ticker'] as String,
      name: json['name'] as String,
      nameEn: json['name_en'] as String?,
      market: json['market'] as String,
      sector: json['sector'] as String?,
      industry: json['industry'] as String?,
      currency: json['currency'] as String,
    );
  }

  /// "삼성전자 · 005930" 형식.
  String get displayLabel => '$name · $ticker';
}
