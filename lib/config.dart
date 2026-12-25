class Config {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const apiUrl =
      String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:8000');
  /// Where Google sign-in returns on Android / iOS (web returns to the same page).
  static const authRedirect = 'io.supabase.daywise://login-callback/';
}
