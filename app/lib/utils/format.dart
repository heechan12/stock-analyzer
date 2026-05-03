/// 숫자/통화/시총/날짜 포맷 헬퍼.

/// 천단위 콤마: 1234567 → "1,234,567"
String formatThousands(num n) {
  final isNeg = n < 0;
  final s = n.abs().toStringAsFixed(0);
  final buf = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return isNeg ? '-$buf' : buf.toString();
}

/// 통화별 가격 표기.
/// KRW: "₩220,500"
/// USD: "$220.50"
String formatPrice(num price, String currency) {
  if (currency == 'KRW') {
    return '₩${formatThousands(price)}';
  }
  return '\$${price.toStringAsFixed(2)}';
}

/// 시총 표기.
/// KRW: 1289조원, 5400억원
/// USD: $1.50T, $250.3B
String formatMarketCap(num cap, String currency) {
  if (cap <= 0) return '—';
  if (currency == 'KRW') {
    if (cap >= 1e12) return '${(cap / 1e12).toStringAsFixed(1)}조원';
    if (cap >= 1e8) return '${(cap / 1e8).toStringAsFixed(0)}억원';
    return formatThousands(cap);
  }
  if (cap >= 1e12) return '\$${(cap / 1e12).toStringAsFixed(2)}T';
  if (cap >= 1e9) return '\$${(cap / 1e9).toStringAsFixed(1)}B';
  if (cap >= 1e6) return '\$${(cap / 1e6).toStringAsFixed(0)}M';
  return '\$${formatThousands(cap)}';
}

/// 등락률: 0.0234 → "+2.34%", -0.0123 → "-1.23%"
String formatPercent(num pct, {int decimals = 2}) {
  final sign = pct > 0 ? '+' : '';
  return '$sign${(pct * 100).toStringAsFixed(decimals)}%';
}

/// 비율 지표 (PER/PBR 등): 44.5567 → "44.56"
String formatRatio(num? r, {int decimals = 2}) {
  if (r == null || r <= 0) return '—';
  return r.toStringAsFixed(decimals);
}

/// 날짜를 YYYY-MM-DD 로.
String formatIsoDate(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

/// 짧은 날짜 (차트 라벨용). 기간이 짧으면 MM/DD, 길면 YY/MM.
String formatShortDate(DateTime d, {bool yearMonth = false}) {
  String two(int v) => v.toString().padLeft(2, '0');
  if (yearMonth) {
    return '${d.year.toString().substring(2)}/${two(d.month)}';
  }
  return '${two(d.month)}/${two(d.day)}';
}
