import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/daily_price.dart';
import '../models/market_averages.dart';
import '../models/period.dart';
import '../models/stock.dart';
import '../services/stock_service.dart';
import '../utils/format.dart';

/// 종목 상세: 헤더(현재가/등락) + 기간 선택 + 차트 + 지표 카드.
class DetailScreen extends StatefulWidget {
  final Stock stock;

  const DetailScreen({super.key, required this.stock});

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  late final StockService _service = StockService(Supabase.instance.client);
  Period _period = Period.oneYear;
  Future<List<DailyPrice>>? _pricesFuture;
  Future<MarketAverages?>? _marketAvgFuture;

  @override
  void initState() {
    super.initState();
    _loadData();
    // 시장 평균은 종목 변경 없이 한 번만 로드
    _marketAvgFuture = _service.fetchMarketAverages(widget.stock.market);
  }

  void _loadData() {
    final to = DateTime.now();
    final from = to.subtract(Duration(days: _period.days));
    setState(() {
      _pricesFuture = _service.fetchDailyPrices(
        stockId: widget.stock.id,
        from: from,
        to: to,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final stock = widget.stock;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              stock.name,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            Text(
              '${stock.ticker} · ${stock.market}${stock.sector != null ? " · ${stock.sector}" : ""}',
              style: const TextStyle(fontSize: 11, color: Colors.black54),
            ),
          ],
        ),
        toolbarHeight: 64,
      ),
      body: FutureBuilder<List<DailyPrice>>(
        future: _pricesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: SelectableText(
                  '데이터 조회 실패: ${snapshot.error}',
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            );
          }
          final prices = snapshot.data ?? [];
          if (prices.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.bar_chart, color: Colors.grey, size: 48),
                    const SizedBox(height: 12),
                    Text(
                      '${_period.label} 기간 데이터 없음',
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
            );
          }
          return _DetailBody(
            stock: stock,
            prices: prices,
            period: _period,
            marketAvgFuture: _marketAvgFuture,
            onPeriodChanged: (p) {
              _period = p;
              _loadData();
            },
          );
        },
      ),
    );
  }
}

class _DetailBody extends StatelessWidget {
  final Stock stock;
  final List<DailyPrice> prices;
  final Period period;
  final Future<MarketAverages?>? marketAvgFuture;
  final ValueChanged<Period> onPeriodChanged;

  const _DetailBody({
    required this.stock,
    required this.prices,
    required this.period,
    required this.marketAvgFuture,
    required this.onPeriodChanged,
  });

  @override
  Widget build(BuildContext context) {
    final latest = prices.last;
    final first = prices.first;
    final pctChange = (latest.close - first.close) / first.close;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PriceHeader(
            currency: stock.currency,
            latest: latest,
            pctChange: pctChange,
            period: period,
          ),
          const SizedBox(height: 16),
          _PeriodSelector(
            selected: period,
            onChanged: onPeriodChanged,
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 280,
            child: _PriceChart(prices: prices, currency: stock.currency, period: period),
          ),
          const SizedBox(height: 24),
          _MetricsGrid(prices: prices, currency: stock.currency),
          const SizedBox(height: 24),
          _MarketCompareSection(
            future: marketAvgFuture,
            stockMarket: stock.market,
            latest: prices.last,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────
// 헤더 — 현재가 + 등락률
// ─────────────────────────────────────────────────────

class _PriceHeader extends StatelessWidget {
  final String currency;
  final DailyPrice latest;
  final double pctChange;
  final Period period;

  const _PriceHeader({
    required this.currency,
    required this.latest,
    required this.pctChange,
    required this.period,
  });

  @override
  Widget build(BuildContext context) {
    final isUp = pctChange >= 0;
    final color = isUp ? Colors.red.shade600 : Colors.blue.shade700;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          formatPrice(latest.close, currency),
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
        ),
        const SizedBox(width: 12),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            '${formatPercent(pctChange)} (${period.label})',
            style: TextStyle(color: color, fontWeight: FontWeight.w600),
          ),
        ),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            formatIsoDate(latest.date),
            style: const TextStyle(color: Colors.black45, fontSize: 12),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────
// 기간 선택
// ─────────────────────────────────────────────────────

class _PeriodSelector extends StatelessWidget {
  final Period selected;
  final ValueChanged<Period> onChanged;

  const _PeriodSelector({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<Period>(
      segments: Period.values
          .map((p) => ButtonSegment(value: p, label: Text(p.label)))
          .toList(),
      selected: {selected},
      showSelectedIcon: false,
      onSelectionChanged: (s) => onChanged(s.first),
    );
  }
}

// ─────────────────────────────────────────────────────
// 가격 차트 (fl_chart)
// ─────────────────────────────────────────────────────

class _PriceChart extends StatelessWidget {
  final List<DailyPrice> prices;
  final String currency;
  final Period period;

  const _PriceChart({
    required this.prices,
    required this.currency,
    required this.period,
  });

  @override
  Widget build(BuildContext context) {
    final spots = <FlSpot>[
      for (final p in prices)
        FlSpot(p.date.millisecondsSinceEpoch.toDouble(), p.close),
    ];

    final minY = prices.map((p) => p.close).reduce((a, b) => a < b ? a : b);
    final maxY = prices.map((p) => p.close).reduce((a, b) => a > b ? a : b);
    final yPad = (maxY - minY) * 0.08;

    final useYearMonth = period.days >= 365;
    final lineColor = Theme.of(context).colorScheme.primary;

    return LineChart(
      LineChartData(
        minY: minY - yPad,
        maxY: maxY + yPad,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: (maxY - minY) / 4,
          getDrawingHorizontalLine: (_) => FlLine(
            color: Colors.grey.shade200,
            strokeWidth: 1,
          ),
        ),
        titlesData: FlTitlesData(
          show: true,
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 56,
              getTitlesWidget: (value, _) => Text(
                _shortNumber(value, currency),
                style: const TextStyle(fontSize: 10, color: Colors.black54),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: _xAxisInterval(spots),
              getTitlesWidget: (value, _) {
                final d = DateTime.fromMillisecondsSinceEpoch(value.toInt());
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    formatShortDate(d, yearMonth: useYearMonth),
                    style: const TextStyle(fontSize: 10, color: Colors.black54),
                  ),
                );
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            // fl_chart 0.69+ : getTooltipColor 콜백 형식만 지원
            getTooltipColor: (_) => Colors.black87,
            tooltipPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            getTooltipItems: (touchedSpots) => touchedSpots.map((s) {
              final d = DateTime.fromMillisecondsSinceEpoch(s.x.toInt());
              return LineTooltipItem(
                '${formatIsoDate(d)}\n${formatPrice(s.y, currency)}',
                const TextStyle(color: Colors.white, fontSize: 12),
              );
            }).toList(),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: false,
            color: lineColor,
            barWidth: 2,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  lineColor.withValues(alpha: 0.18),
                  lineColor.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// y축 라벨 표기. KRW면 천원/만원, USD면 그냥 숫자.
  String _shortNumber(double v, String currency) {
    if (currency == 'KRW') {
      if (v >= 1e6) return '${(v / 1e6).toStringAsFixed(1)}M';
      if (v >= 1e3) return '${(v / 1e3).toStringAsFixed(0)}K';
      return v.toStringAsFixed(0);
    }
    return v.toStringAsFixed(0);
  }

  double _xAxisInterval(List<FlSpot> spots) {
    if (spots.length < 2) return 1;
    final span = spots.last.x - spots.first.x;
    return span / 4;
  }
}

// ─────────────────────────────────────────────────────
// 핵심 지표 카드
// ─────────────────────────────────────────────────────

class _MetricsGrid extends StatelessWidget {
  final List<DailyPrice> prices;
  final String currency;

  const _MetricsGrid({required this.prices, required this.currency});

  @override
  Widget build(BuildContext context) {
    final latest = prices.last;

    // 52주 (또는 기간 내) 최고/최저
    final yearOnly = prices.where((p) =>
      p.date.isAfter(DateTime.now().subtract(const Duration(days: 365))));
    final hiloPool = yearOnly.isEmpty ? prices : yearOnly.toList();
    final periodHigh = hiloPool.map((p) => p.high ?? p.close).reduce((a, b) => a > b ? a : b);
    final periodLow = hiloPool.map((p) => p.low ?? p.close).reduce((a, b) => a < b ? a : b);

    final entries = <_Metric>[
      _Metric('시가총액', latest.marketCap == null ? '—' : formatMarketCap(latest.marketCap!, currency)),
      _Metric('PER', formatRatio(latest.per)),
      _Metric('PBR', formatRatio(latest.pbr)),
      _Metric('배당수익률', latest.dividendYield == null
          ? '—'
          : '${latest.dividendYield!.toStringAsFixed(2)}%'),
      _Metric('52주 최고', formatPrice(periodHigh, currency)),
      _Metric('52주 최저', formatPrice(periodLow, currency)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            '핵심 지표',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: entries.map((m) => _MetricCard(metric: m)).toList(),
        ),
        if (latest.per == null || latest.marketCap == null)
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 4),
            child: Text(
              currency == 'USD'
                  ? '※ 미국 종목의 PER/PBR/시총은 phase 2에서 추가됩니다'
                  : '※ 일부 지표는 종목 특성상 제공되지 않을 수 있습니다',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
            ),
          ),
      ],
    );
  }
}

class _Metric {
  final String label;
  final String value;
  const _Metric(this.label, this.value);
}

class _MetricCard extends StatelessWidget {
  final _Metric metric;

  const _MetricCard({required this.metric});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 140,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            metric.label,
            style: TextStyle(color: Colors.grey.shade700, fontSize: 11),
          ),
          const SizedBox(height: 4),
          Text(
            metric.value,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────
// 시장 비교 섹션
// ─────────────────────────────────────────────────────

class _MarketCompareSection extends StatelessWidget {
  final Future<MarketAverages?>? future;
  final String stockMarket;
  final DailyPrice latest;

  const _MarketCompareSection({
    required this.future,
    required this.stockMarket,
    required this.latest,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<MarketAverages?>(
      future: future,
      builder: (context, snapshot) {
        // 로딩/에러는 조용히 무시 (메인 콘텐츠에 영향 X)
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox.shrink();
        }
        final avg = snapshot.data;
        if (avg == null || !avg.hasData) {
          // NASDAQ 등 시장 평균 데이터 없음 — 안내만
          if (stockMarket == 'NASDAQ') {
            return _emptyHint(
              '※ NASDAQ 시장 평균 PER/PBR은 분기 재무 통합(phase 2) 후 제공됩니다.',
            );
          }
          return const SizedBox.shrink();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '시장 비교',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$stockMarket 평균 (n=${avg.sampleCount})',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                  ),
                ],
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _CompareCard(
                  label: 'PER',
                  stockValue: latest.per,
                  marketAvg: avg.avgPer,
                  marketMedian: avg.medianPer,
                ),
                _CompareCard(
                  label: 'PBR',
                  stockValue: latest.pbr,
                  marketAvg: avg.avgPbr,
                  marketMedian: avg.medianPbr,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Text(
                '※ PER/PBR ≤ 0인 종목은 평균 계산에서 제외',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _emptyHint(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text,
        style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
      ),
    );
  }
}

class _CompareCard extends StatelessWidget {
  final String label;
  final double? stockValue;
  final double? marketAvg;
  final double? marketMedian;

  const _CompareCard({
    required this.label,
    required this.stockValue,
    required this.marketAvg,
    required this.marketMedian,
  });

  @override
  Widget build(BuildContext context) {
    final stock = stockValue;
    final avg = marketAvg;
    String deltaText = '—';
    Color deltaColor = Colors.grey;

    if (stock != null && stock > 0 && avg != null && avg > 0) {
      final delta = (stock - avg) / avg;
      deltaText = formatPercent(delta, decimals: 1);
      // 한국 관례: PER이 평균보다 높으면 '비싸다'(빨강) — 명목상 빨강
      // 하지만 의미는 "고평가"라 색상은 중립적으로. 일단 부호로만 구분
      deltaColor = delta >= 0 ? Colors.deepOrange : Colors.teal;
    }

    return Container(
      width: 220,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  color: Colors.grey.shade700,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Text(
                deltaText,
                style: TextStyle(
                  color: deltaColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _CompareRow(label: '종목', value: formatRatio(stockValue)),
          _CompareRow(label: '시장 평균', value: formatRatio(marketAvg)),
          _CompareRow(label: '시장 중앙값', value: formatRatio(marketMedian)),
        ],
      ),
    );
  }
}

class _CompareRow extends StatelessWidget {
  final String label;
  final String value;
  const _CompareRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: const TextStyle(color: Colors.black54, fontSize: 12),
            ),
          ),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
