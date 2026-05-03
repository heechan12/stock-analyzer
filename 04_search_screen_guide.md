# 종목 검색 화면 (3.2단계)

종목명/티커 부분일치 검색 + 디바운스 + 시장별 컬러 배지 + 결과 리스트.
1단계에서 만든 pg_trgm GIN 인덱스 덕분에 ILIKE 부분일치가 빠릅니다.

## 추가된 파일

```
app/lib/
├── main.dart                           ← 교체 (HealthCheckScreen 제거, SearchScreen으로)
├── supabase_config.dart                (그대로)
├── models/
│   └── stock.dart                      ← 신규
├── services/
│   └── stock_service.dart              ← 신규
└── screens/
    └── search_screen.dart              ← 신규
```

## 실행

특별한 명령 없이 hot reload만으로 반영됩니다.

```bash
# 이미 flutter run 중이면 r 키로 hot reload
# 아니면:
cd app
flutter run -d chrome
```

## 동작 확인 (체크리스트)

1. 첫 화면이 검색창으로 시작 (자동 포커스)
2. **`삼성`** 입력 → 약 300ms 뒤 결과 — 삼성전자, 삼성바이오로직스, 삼성SDI 등이 보임
3. **`005930`** 입력 → 삼성전자 한 건만
4. **`AAPL`** 또는 **`apple`** 입력 → Apple Inc. (NASDAQ 배지)
5. 결과가 50건 넘으면 상단에 `(상한 50건)` 표시
6. 종목 한 개 탭 → SnackBar 으로 "3.3 단계에서 구현" 메시지 (정상)
7. X 버튼으로 입력 초기화

## 핵심 설계

### 디바운스 (Timer 사용)

키 입력마다 호출하면 KOSPI200+NASDAQ100=300개 종목 중에서 ILIKE 한 번씩 도는 게 무리는 아니지만, 사용자가 빠르게 타이핑하는 동안 불필요한 호출이 쌓임. `Timer`를 매 입력마다 cancel + 새로 설정해서 마지막 입력 후 300ms 뒤 한 번만 실행.

```dart
void _onChanged(String value) {
  _debounce?.cancel();
  _debounce = Timer(const Duration(milliseconds: 300), () => _runSearch(value));
}
```

### Supabase ILIKE OR 검색

`name` 또는 `ticker` 부분일치를 한 쿼리에서 처리:

```dart
.or('name.ilike.$pattern,ticker.ilike.$pattern')
```

PostgREST의 ilike 와일드카드는 `*` 사용. 사용자 입력의 `%`, `_`, `\` 는 SQL 와일드카드로 오용되지 않도록 이스케이프.

### 모델 분리

`Stock` 모델 → `StockService` (Supabase 호출) → `SearchScreen` (UI)
3단계 분리로 향후 종목 상세·비교 화면에서도 같은 모델/서비스 재사용.

### 컬러 배지

`KOSPI` 인디고, `KOSDAQ` 틸, `NASDAQ` 딥오렌지, `NYSE` 블루그레이.
`withValues(alpha: 0.1)` — Flutter 3.27+ 권장 API.

## 트러블슈팅

| 증상 | 원인 / 해결 |
|---|---|
| 검색해도 결과 없음 | `lib/supabase_config.dart`의 anon key가 RLS 정책에서 SELECT 허용되는지. SQL Editor에서 `SET ROLE anon; SELECT * FROM stocks LIMIT 1;` 으로 직접 검증 가능 |
| `Method not found: 'or'` | supabase_flutter 버전 낮음. `flutter pub upgrade supabase_flutter` |
| `withValues` 빨간 줄 | Flutter 3.27 미만. `withOpacity(0.1)`로 교체 가능 (deprecated이지만 동작) |
| Hot reload 안 먹힘 | 새 import (screens/, models/, services/) 추가했을 때 hot reload보다 hot restart(R 대문자) 필요할 수 있음 |
| 검색 시 KOSDAQ 등 다른 시장 결과 안 나옴 | 정상 — MVP 단계는 KOSPI200 + NASDAQ100만 수집 |

## 다음 단계 (3.3)

종목을 탭하면 이동할 **종목 상세 화면**.
- 가격 차트 (`fl_chart`)
- 기간 선택 (1M / 3M / 6M / 1Y / 5Y)
- 기간별 sampling (1Y면 주 단위, 5Y면 월 단위 등)
- PER/PBR/시총 등 핵심 지표 카드
