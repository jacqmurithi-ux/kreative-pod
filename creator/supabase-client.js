/* Public browser key only. Authorization is enforced by Supabase Auth + RLS. */
(() => {
  const config = Object.freeze({
    url: "https://owvvimydkjsjlrmnzvdi.supabase.co",
    publishableKey: "sb_publishable_fLCaYsS1Pbp1Kd9blLXHSA_s-_9NNtF"
  });
  if (!window.supabase?.createClient) {
    window.KP_SUPABASE_ERROR = "Secure account services could not load. Refresh and try again.";
    return;
  }
  window.KP_SUPABASE = window.supabase.createClient(config.url, config.publishableKey, {
    auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true, flowType: "pkce" }
  });
})();