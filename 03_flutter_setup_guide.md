# Flutter + Supabase 셋업 (3.1단계)

Supabase에 쌓은 데이터를 Flutter Web으로 보여주는 첫 화면을 만듭니다.
이 단계의 목표는 **연결 검증** — 종목 수, 일별 가격 row 수, 가장 최근 거래일을 화면에 표시.

---

## 폴더 구조 (이 단계 후)

```
주식 지표 프로젝트/
├── ingestion/          (Python 데이터 수집)
├── app/                (Flutter 앱) ← 이 단계에서 생성
│   ├── lib/
│   │   ├── main.dart
│   │   └── supabase_config.dart
│   ├── pubspec.yaml
│   └── ...
├── .github/
└── *.md
```

---

## 1. Flutter 프로젝트 생성

프로젝트 루트에서:

```bash
cd "주식 지표 프로젝트"
flutter create --platforms=web --org com.heechan --project-name stock_analyzer app
```

옵션 설명:
- `--platforms=web` — 일단 웹만. iOS는 phase 2에서 추가 (`flutter create --platforms=ios .` 한 줄로 가능)
- `--org com.heechan` — 패키지 prefix. 필요시 변경
- `--project-name stock_analyzer` — 폴더 이름은 `app`이지만 패키지 이름은 `stock_analyzer`
- `app` — 생성될 폴더명

성공하면 `app/` 폴더에 보일러플레이트 생성됨.

## 2. supabase_flutter 의존성 추가

```bash
cd app
flutter pub add supabase_flutter
```

`pubspec.yaml`의 `dependencies` 섹션에 자동 추가됨. 수동으로 한다면:

```yaml
dependencies:
  flutter:
    sdk: flutter
  supabase_flutter: ^2.5.0
```

그 후 `flutter pub get`.

## 3. Supabase URL과 anon key 가져오기

이미 1단계에서 메모해둔 값입니다. 다시 확인하려면:

1. Supabase 대시보드 → **Project Settings** → **API**
2. **Project URL** 과 **anon public** 키를 복사

> ⚠️ **service_role 키는 절대 여기 넣지 마세요.** anon 키는 RLS로 보호되므로 클라이언트 노출 OK.

## 4. `lib/supabase_config.dart` 생성

`app/lib/supabase_config.dart` 파일을 새로 만들고:

```dart
/// Supabase 연결 설정.
///
/// anonKey는 public key로, 클라이언트에 노출되어도 안전합니다.
/// (Row Level Security가 데이터 접근 제어 — schema에서 SELECT만 허용)
/// service_role key는 절대 여기에 넣지 마세요.
class SupabaseConfig {
  static const String url = 'https://YOUR_PROJECT_REF.supabase.co';
  static const String anonKey = 'YOUR_ANON_KEY';
}
```

`YOUR_PROJECT_REF`와 `YOUR_ANON_KEY` 부분을 실제 값으로 교체.

## 5. `lib/main.dart` 교체

기본 카운터 앱 코드를 다음으로 전체 교체:

```dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: SupabaseConfig.url,
    anonKey: SupabaseConfig.anonKey,
  );
  runApp(const StockAnalyzerApp());
}

class StockAnalyzerApp extends StatelessWidget {
  const StockAnalyzerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Stock Analyzer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: const HealthCheckScreen(),
    );
  }
}

class HealthCheckScreen extends StatefulWidget {
  const HealthCheckScreen({super.key});

  @override
  State<HealthCheckScreen> createState() => _HealthCheckScreenState();
}

class _HealthCheckScreenState extends State<HealthCheckScreen> {
  late Future<HealthCheckResult> _future;

  @override
  void initState() {
    super.initState();
    _future = _runChecks();
  }

  Future<HealthCheckResult> _runChecks() async {
    final supabase = Supabase.instance.client;

    // 종목 수 (count: exact) — 행을 받지 않고 카운트만
    final stocksCount = await supabase
        .from('stocks')
        .count(CountOption.exact);

    // 일별 가격 row 수 — 약 40만건 예상
    final dailyPricesCount = await supabase
        .from('daily_prices')
        .count(CountOption.exact);

    // 가장 최근 거래일
    final latest = await supabase
        .from('daily_prices')
        .select('date')
        .order('date', ascending: false)
        .limit(1)
        .maybeSingle();

    return HealthCheckResult(
      stocksCount: stocksCount,
      dailyPricesCount: dailyPricesCount,
      latestDate: latest?['date'] as String?,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Stock Analyzer — Health Check')),
      body: Center(
        child: FutureBuilder<HealthCheckResult>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Supabase 연결 확인 중...'),
                ],
              );
            }
            if (snapshot.hasError) {
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error, color: Colors.red, size: 56),
                    const SizedBox(height: 16),
                    const Text(
                      'Supabase 연결 실패',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    SelectableText(
                      '${snapshot.error}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              );
            }
            final r = snapshot.data!;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Icon(Icons.check_circle, color: Colors.green, size: 56),
                const SizedBox(height: 16),
                const Text(
                  'Supabase 연결 OK',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 24),
                _StatRow(label: '종목 수', value: '${r.stocksCount}'),
                _StatRow(label: '일별 가격 row', value: _formatNumber(r.dailyPricesCount)),
                _StatRow(label: '가장 최근 거래일', value: r.latestDate ?? '없음'),
              ],
            );
          },
        ),
      ),
    );
  }

  static String _formatNumber(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }
}

class _StatRow extends StatelessWidget {
  final String label;
  final String value;
  const _StatRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 160,
            child: Text(
              label,
              textAlign: TextAlign.right,
              style: const TextStyle(color: Colors.black54),
            ),
          ),
          const SizedBox(width: 16),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ],
      ),
    );
  }
}

class HealthCheckResult {
  final int stocksCount;
  final int dailyPricesCount;
  final String? latestDate;
  HealthCheckResult({
    required this.stocksCount,
    required this.dailyPricesCount,
    required this.latestDate,
  });
}
```

## 6. 실행

```bash
flutter run -d chrome
```

처음 실행 시 dependencies 컴파일 + Chrome 자동 실행까지 30초~1분 소요.

브라우저에서 다음과 같이 보이면 성공:

```
✓ Supabase 연결 OK

       종목 수: 328
  일별 가격 row: 408,712
가장 최근 거래일: 2026-04-30
```

---

## 트러블슈팅

| 증상 | 원인 / 해결 |
|---|---|
| `XMLHttpRequest error` 또는 CORS 에러 | Supabase URL이 잘못 들어갔거나 RLS 정책 누락. SQL Editor에서 `SELECT * FROM stocks LIMIT 1;` 가 anon으로 되는지 확인 |
| `Method not found: 'count'` | supabase_flutter 버전이 낮음. `flutter pub upgrade supabase_flutter` |
| 브라우저는 뜨는데 흰 화면 | DevTools Console에서 에러 확인. 보통 supabase_config.dart의 placeholder가 안 바뀐 경우 |
| `Invalid argument(s): No host specified in URI` | `SupabaseConfig.url`이 비어 있거나 `https://` 빠짐 |
| `Failed host lookup` | 인터넷 연결 또는 Supabase 프로젝트 일시중지 (대시보드에서 Restore) |

---

## 다음 단계 (3.2)

연결이 확인되면 종목 검색 화면으로 넘어갑니다.
- 검색창 (이름/티커 부분일치)
- 결과 리스트 (시장 / 섹터 / 시총 표시)
- 검색은 디바운스 적용 (입력 멈춘 후 300ms 뒤 호출)

위 단계가 다 끝나고 **Supabase 연결 OK** 화면이 보이는 것을 확인하시면 알려주세요. 종목 수와 일별 가격 row 수도 같이 공유해주시면 데이터 정합성 한 번 더 확인할 수 있습니다.
