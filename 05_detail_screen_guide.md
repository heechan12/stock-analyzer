# 종목 상세 + 가격 차트 (3.3단계)

종목을 탭하면 이동하는 상세 화면. 헤더(현재가/등락) + 기간 선택 + 가격 라인차트 + 핵심 지표 카드.

## 추가/수정된 파일

```
app/
├── pubspec.yaml                          ← fl_chart 추가
└── lib/
    ├── main.dart                         (변경 없음)
    ├── supabase_config.dart              (변경 없음)
    ├── models/
    │   ├── stock.dart                    (변경 없음)
    │   ├── period.dart                   ← 신규 (기간 enum)
    │   └── daily_price.dart              ← 신규 (가격 모델)
    ├── services/
    │   └── stock_service.dart            ← 확장 (fetchDailyPrices 추가)
    ├── screens/
    │   ├── search_screen.dart            ← 수정 (Navigator로 상세 이동)
    │   └── detail_screen.dart            ← 신규 (이번 단계 핵심)
    └── utils/
        └── format.dart                   ← 신규 (가격/시총/% 포맷)
```

## 1. fl_chart 패키지 추가

```bash
cd app
flutter pub add 'fl_chart:^0.69.0'
```

⚠️ **반드시 `^0.69.0`로 버전 지정**. 그냥 `flutter pub add fl_chart` 하면 1.x가 설치되는데, fl_chart 1.x는 Flutter 3.35+를 요구해서 (vector_math 2.1.5의 `translateByDouble` 사용) Flutter 3.32.5에서 컴파일 에러가 발생합니다.

수동으로 한다면 `pubspec.yaml`:
```yaml
dependencies:
  fl_chart: ^0.69.0
```

그 후 `flutter pub get`.

## 2. 실행

이미 `flutter run -d chrome` 떠 있으면 **R(대문자)** 키로 hot restart.
종료된 상태면 다시 `flutter run -d chrome`.

## 3. 동작 확인

1. 검색창에 `삼성전자` 입력
2. 결과 탭 → **DetailScreen으로 이동**
3. AppBar에 종목명 / 티커·시장·섹터 표시
4. 큰 글씨로 현재가 + 등락률 (1Y 기준 빨강↑/파랑↓)
5. 기간 버튼 [1M / 3M / 6M / 1Y / 5Y] — 누르면 차트 갱신
6. 가격 차트: 라인 + 하단 그라데이션
7. 차트 위에 마우스/터치 → 툴팁에 날짜·가격
8. 하단 핵심 지표 6장: 시가총액 / PER / PBR / 배당수익률 / 52주 최고 / 52주 최저
9. 뒤로가기 (브라우저 ← 또는 AppBar [<]) → 검색 화면 복귀, 검색어 유지

NASDAQ 종목 (예: AAPL) 탭 시:
- PER/PBR/시총/배당수익률은 "—" 표시 ⇒ 정상 (phase 2 안내문 자동 표시)
- 가격 차트는 정상

## 핵심 설계

### 통화별 포맷 (`utils/format.dart`)

KRW와 USD를 일관되게 다루기 위해 한 군데에 포맷 헬퍼 모음.
- `formatPrice(220500, 'KRW')` → `₩220,500`
- `formatPrice(220.5, 'USD')` → `$220.50`
- `formatMarketCap(1289e12, 'KRW')` → `1289.0조원`
- `formatMarketCap(2.5e12, 'USD')` → `$2.50T`

### 기간 → 날짜 범위 변환

`Period` enum이 days를 들고 있어서 `DateTime.now().subtract(Duration(days: period.days))`만으로 시작일 계산. 1Y = 365일이라 정확히는 약 250 거래일치 데이터가 받아져 옴.

### fl_chart x축 = `millisecondsSinceEpoch`

날짜를 double로 다루기 위해 epoch 밀리초를 x값으로 사용. 라벨 표시 시 `DateTime.fromMillisecondsSinceEpoch`로 역변환. 등간격 라벨을 위해 4구간으로 나눠 interval 설정.

### 등락률 계산

`(close_last - close_first) / close_first` — 기간 내 첫날 대비 마지막날.
한국 관례에 따라 양수=빨강, 음수=파랑.

### 52주 최고/최저

기간이 5Y면 5년치가 있으니 그중 마지막 365일 windowing. 데이터 적으면 가용한 최대치 사용. `high`/`low`가 NULL이면 `close`로 fallback.

### NULL 안전성

NASDAQ 종목은 PER/PBR/시총/배당수익률이 NULL.
- `formatRatio(null)` → `"—"`
- `formatMarketCap(0, ...)` → `"—"`
- 카드 영역에서 NULL이 보이면 하단에 안내 문구 자동 표시

## 트러블슈팅

| 증상 | 원인 / 해결 |
|---|---|
| `Target of URI doesn't exist: 'package:fl_chart/fl_chart.dart'` | fl_chart 미설치. `cd app && flutter pub add fl_chart` |
| `The getter 'surfaceContainerHighest' isn't defined` | Flutter 3.22 미만. 3.32라면 OK. 낮으면 `surfaceVariant`로 교체 |
| 차트 영역이 텅 빈 채 표시 | 해당 기간에 데이터가 없거나 stockId가 잘못됨. DevTools 네트워크 탭에서 `daily_prices` 응답 확인 |
| 1M 선택 시 데이터 너무 적음 | 정상 — 한국 영업일 22일 정도. 직선처럼 보일 수 있음 |
| `withValues` 빨간 줄 | Flutter 3.27 미만. `withOpacity(0.x)`로 교체 (deprecated이지만 동작) |
| AAPL 등 NASDAQ 종목에서 PER/PBR이 다 "—" | 정상 — 2단계에서 의도적으로 NULL로 둠. phase 2에서 분기 재무 + 종가로 계산 예정 |

## 다음 단계 (3.4)

- 산업 평균/경쟁사 비교 (같은 sector 내 평균 PER, 시총 가중평균 등)
- Cloudflare Pages에 Flutter Web 빌드 배포 (무료)
- 검색·상세에 share 가능한 URL (`/stock/{id}`) 라우팅

3.3 동작 확인되면 알려주세요.
