import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/stock.dart';
import '../services/stock_service.dart';
import 'detail_screen.dart';

/// 종목 검색 화면. 입력 디바운스 300ms 후 Supabase 호출.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  late final StockService _service = StockService(Supabase.instance.client);

  Timer? _debounce;
  List<Stock> _results = [];
  bool _isLoading = false;
  String? _error;
  String _lastQuery = '';

  @override
  void dispose() {
    _controller.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 300),
      () => _runSearch(value),
    );
  }

  Future<void> _runSearch(String query) async {
    if (query.trim().isEmpty) {
      setState(() {
        _results = [];
        _error = null;
        _lastQuery = '';
        _isLoading = false;
      });
      return;
    }
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await _service.searchStocks(query);
      if (!mounted) return;
      setState(() {
        _results = results;
        _isLoading = false;
        _lastQuery = query;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _isLoading = false;
        _lastQuery = query;
      });
    }
  }

  void _clear() {
    _controller.clear();
    _debounce?.cancel();
    _runSearch('');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('종목 검색'),
        centerTitle: false,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              controller: _controller,
              autofocus: true,
              decoration: InputDecoration(
                hintText: '종목명 또는 티커 (예: 삼성, 005930, AAPL)',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _controller.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: _clear,
                      ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                isDense: true,
              ),
              onChanged: (v) {
                setState(() {}); // suffix icon 갱신용
                _onChanged(v);
              },
              textInputAction: TextInputAction.search,
              onSubmitted: _runSearch,
            ),
          ),
          if (_lastQuery.isNotEmpty && !_isLoading && _error == null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  Text(
                    '${_results.length}건',
                    style: TextStyle(
                      color: Colors.grey.shade600,
                      fontSize: 12,
                    ),
                  ),
                  if (_results.length >= 50) ...[
                    const SizedBox(width: 8),
                    Text(
                      '(상한 50건)',
                      style: TextStyle(
                        color: Colors.orange.shade700,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, color: Colors.red.shade300, size: 40),
              const SizedBox(height: 12),
              const Text('검색 실패', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              SelectableText(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }
    if (_isLoading && _results.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_lastQuery.isEmpty) {
      return Center(
        child: Text(
          '종목명 또는 티커를 입력하세요',
          style: TextStyle(color: Colors.grey.shade600),
        ),
      );
    }
    if (_results.isEmpty) {
      return Center(
        child: Text(
          '검색 결과 없음',
          style: TextStyle(color: Colors.grey.shade600),
        ),
      );
    }
    return ListView.separated(
      itemCount: _results.length,
      separatorBuilder: (_, __) => const Divider(height: 1, indent: 80),
      itemBuilder: (context, i) {
        final s = _results[i];
        return ListTile(
          leading: _MarketBadge(market: s.market),
          title: Text(
            s.name,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
          subtitle: Text(
            [s.ticker, if (s.sector != null) s.sector].whereType<String>().join(' · '),
            style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => DetailScreen(stock: s),
              ),
            );
          },
        );
      },
    );
  }
}

class _MarketBadge extends StatelessWidget {
  final String market;
  const _MarketBadge({required this.market});

  @override
  Widget build(BuildContext context) {
    final color = _colorFor(market);
    return Container(
      width: 60,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        market,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.bold,
          fontSize: 11,
        ),
      ),
    );
  }

  static Color _colorFor(String market) {
    switch (market) {
      case 'KOSPI':
        return Colors.indigo;
      case 'KOSDAQ':
        return Colors.teal;
      case 'NASDAQ':
        return Colors.deepOrange;
      case 'NYSE':
        return Colors.blueGrey;
      default:
        return Colors.grey;
    }
  }
}
