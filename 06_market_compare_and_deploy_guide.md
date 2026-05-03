# 시장 비교 + Cloudflare Pages 배포 (3.4단계)

마지막 단계. 두 부분으로 나눠 진행합니다.
- **A**: 시장 평균(PER/PBR) 비교 섹션 추가
- **B**: Flutter Web 빌드 후 Cloudflare Pages에 무료 배포

---

## A. 시장 평균 비교

### A-1. Supabase에 함수 추가

`02_market_avg_function.sql`을 Supabase 대시보드 > **SQL Editor** > **New query**에 붙여넣고 Run.
함수 본체 + 권한 부여 + 검증 쿼리 2개가 함께 실행됩니다.

검증 결과 (마지막 두 SELECT):

| 호출 | 기대 결과 |
|---|---|
| `SELECT * FROM get_market_averages('KOSPI');` | 1행. avg_per/avg_pbr/median_per/median_pbr이 양수, sample_count ~150~200 |
| `SELECT * FROM get_market_averages('NASDAQ');` | 1행. 모든 값 NULL, sample_count = 0 (PER/PBR이 phase 2까지 비어 있어서 정상) |

### A-2. Flutter 코드 갱신

이미 다음 파일들이 변경됐습니다.
- `app/lib/models/market_averages.dart` (신규)
- `app/lib/services/stock_service.dart` (RPC 호출 메소드 추가)
- `app/lib/screens/detail_screen.dart` (시장 비교 섹션 위젯 추가)

`flutter run -d chrome` 떠 있으면 R(대문자) hot restart.

### A-3. 동작 확인

1. **삼성전자** 상세 진입 → 하단에 새 섹션 **"시장 비교 KOSPI 평균 (n=150~200)"** 보임
2. PER/PBR 카드 각각:
   - 종목: 44.55
   - 시장 평균: ~12.34
   - 시장 중앙값: ~9.50
   - 우상단에 등락률(예: +260.1%) 색상 (양수 딥오렌지, 음수 틸)
3. **AAPL** 상세 진입 → 시장 비교 카드 대신 안내문 한 줄
   - "※ NASDAQ 시장 평균 PER/PBR은 분기 재무 통합(phase 2) 후 제공됩니다"

### A-4. 핵심 설계

- **PostgreSQL RPC 활용** — 평균/중앙값을 PostgreSQL 안에서 계산. PostgREST의 averaging 한계 우회
- **단순 평균 + 중앙값 둘 다** — 단순 평균은 outlier(극단적 PER) 영향 큼. 중앙값이 더 robust한 보조지표
- **PER/PBR ≤ 0 제외** — 적자 기업의 음수 PER이 평균을 왜곡하지 않도록
- **NASDAQ 안내** — 데이터 없는 시장은 빈 화면 대신 명시적 안내문 표시
- **`SECURITY INVOKER`** — 호출자(anon) 권한으로 동작. RLS 정책에 따라 안전하게 SELECT

---

## B. Cloudflare Pages 배포

### B-1. 빌드

```bash
cd app
flutter build web --release
```

결과는 `app/build/web/`. 약 2~3MB 정도. 캔버스킷(canvaskit) 렌더러 기준.

> 참고: 빌드 옵션
> - `--web-renderer html` 더 작지만 일부 차트 렌더링 품질 차이 (fl_chart는 둘 다 OK)
> - `--web-renderer canvaskit` (기본) 더 일관된 렌더링, 약간 큼
> - 첫 배포는 기본값(canvaskit)으로 시작 권장

### B-2. Cloudflare 가입 + Pages 프로젝트 생성

1. https://dash.cloudflare.com 가입 (무료)
2. 좌측 메뉴 **Workers & Pages** → **Create application** → **Pages** 탭
3. **Upload assets** 선택 (GitHub 연동도 가능하지만 첫 배포는 직접 업로드가 빠름)
4. **Project name**: `stock-analyzer` (자유, 서브도메인이 됨: `stock-analyzer.pages.dev`)
5. **Production branch**: 그대로 두고 **Create project**
6. 다음 화면에서 `app/build/web/` 폴더 전체를 **드래그 앤 드롭**
7. **Deploy site** 클릭 → 1~2분 후 URL 발급

### B-3. 첫 배포 검증

- `https://stock-analyzer.pages.dev` 접속 → 검색 화면이 떠야 함
- `삼성` 검색 → 상세 진입 → 차트와 시장 비교까지 정상 동작
- 로컬과 동일하게 동작해야 정상

### B-4. (선택) GitHub Actions 자동 배포

매번 수동 업로드가 번거로우면 GitHub Actions로 자동화. 이건 phase 2로 미뤄도 OK.

`.github/workflows/deploy_app.yml`:

```yaml
name: Deploy Flutter Web

on:
  push:
    branches: [main]
    paths:
      - 'app/**'
      - '.github/workflows/deploy_app.yml'
  workflow_dispatch:

jobs:
  build-deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - uses: subosito/flutter-action@v2
        with:
          flutter-version: '3.32.5'
          channel: 'stable'

      - name: Build
        working-directory: app
        run: |
          flutter pub get
          flutter build web --release

      - name: Deploy to Cloudflare Pages
        uses: cloudflare/pages-action@v1
        with:
          apiToken: ${{ secrets.CLOUDFLARE_API_TOKEN }}
          accountId: ${{ secrets.CLOUDFLARE_ACCOUNT_ID }}
          projectName: stock-analyzer
          directory: app/build/web
```

이를 위해 GitHub Secrets에 `CLOUDFLARE_API_TOKEN`(Cloudflare 대시보드 > My Profile > API Tokens), `CLOUDFLARE_ACCOUNT_ID`(URL 또는 대시보드 우측에서 확인) 등록.

### B-5. 무료 tier 한계

- **Cloudflare Pages**: 빌드 500회/월 (직접 업로드는 무관), 대역폭/요청 무제한
- **Cloudflare CDN**: 자동 글로벌 CDN, 무료
- **Custom domain** 추가 시: DNS만 Cloudflare로 옮기면 무료 SSL + 무한 별칭

### B-6. 잠재적 이슈

| 증상 | 원인 / 해결 |
|---|---|
| 배포 후 흰 화면 | base href 문제. `flutter build web --release --base-href "/"` 명시. Cloudflare Pages는 보통 `/`라 기본값 OK |
| Supabase CORS 에러 | 발생하지 않을 것 — Supabase는 anon key로 요청 시 origin 검사 안 함. 발생하면 Supabase 대시보드 > Project Settings > API > "Site URL"에 배포 도메인 추가 |
| 새로고침 시 404 | SPA 라우팅 이슈. `app/web/_redirects` 파일 생성: `/* /index.html 200`. 그 후 다시 빌드/배포 |
| 빌드 사이즈 큼 | 정상. 첫 로드 후 캐시되어 재방문은 빠름 |

---

## MVP 완성 — 정리

| 단계 | 내용 | 상태 |
|---|---|---|
| 1 | Supabase 스키마 | ✓ |
| 2 | Python 데이터 수집 + GitHub Actions | ✓ |
| 3.1 | Flutter + Supabase 연결 | ✓ |
| 3.2 | 종목 검색 화면 | ✓ |
| 3.3 | 종목 상세 + 차트 + 기간 선택 | ✓ |
| 3.4 | 시장 비교 + Cloudflare Pages 배포 | ← 지금 |

이 단계가 끝나면 사용자가 발급받은 `https://stock-analyzer.pages.dev` URL을 누구든 접속해서 검색·차트·비교를 사용할 수 있습니다.

## phase 2 (다음 분기) 후보

- DART OpenAPI 통합 → KOSPI 분기 재무 (매출/영업이익/순이익)
- SEC EDGAR 통합 → NASDAQ 분기 재무 → 일별 PER/PBR 계산
- 사용자 워치리스트 (Supabase Auth + watchlists 테이블)
- 종목 상세 URL 라우팅 (`/stock/005930`) — go_router 도입
- iOS 빌드 (Apple Developer $99/년)
- 가격 알림 (Supabase Edge Function + 푸시)
- KRX 산업분류 자동 매핑 → 진짜 산업 평균 비교

---

A 단계 끝나면 시장 비교가 보이는지 알려주세요. B 단계는 시간 날 때 진행하셔도 됩니다.
