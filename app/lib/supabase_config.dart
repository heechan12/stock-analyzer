/// Supabase 연결 설정.
///
/// anonKey는 public key로, 클라이언트에 노출되어도 안전합니다.
/// (Row Level Security가 데이터 접근 제어 — schema에서 SELECT만 허용)
/// service_role key는 절대 여기에 넣지 마세요.
class SupabaseConfig {
  static const String url = 'https://lizgwuxzjbsvjmheyjfd.supabase.co';
  static const String anonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imxpemd3dXh6amJzdmptaGV5amZkIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Nzc3MjYyMDEsImV4cCI6MjA5MzMwMjIwMX0.cGsSvWg3DP-TAP0kFsHttZfuJBiQtAPK7jf5otQaPsY';
}