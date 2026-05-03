/// 차트 분석 기간.
enum Period {
  oneMonth(label: '1M', days: 30),
  threeMonth(label: '3M', days: 90),
  sixMonth(label: '6M', days: 180),
  oneYear(label: '1Y', days: 365),
  fiveYear(label: '5Y', days: 1825);

  final String label;
  final int days;
  const Period({required this.label, required this.days});
}
