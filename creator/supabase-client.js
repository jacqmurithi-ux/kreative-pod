/* KREATIVE POD 2.0 browser client.
 * Runtime config is supplied by an untracked creator/supabase-config.js file.
 * Never point this rebuild at the live Timau Union FC production project.
 */
(() => {
  const config = window.KP_CONFIG;
  if (!config?.url || !config?.publishableKey || !/^https:\/\//.test(config.url)) {
    window.KP_SUPABASE_ERROR = "Development backend is not configured yet.";
    return;
  }
  if (!window.supabase?.createClient) {
    window.KP_SUPABASE_ERROR = "Supabase client could not load. Refresh and try again.";
    return;
  }
  window.KP_SUPABASE = window.supabase.createClient(config.url, config.publishableKey, {
    auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true, flowType: "pkce" }
  });
})();
