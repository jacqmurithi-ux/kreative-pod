/* Shared KREATIVE POD browser client.
 * This key is intentionally publishable; authorization is enforced by Supabase Auth + RLS.
 * Never place a service-role or payment secret in browser code.
 */
(() => {
  const config = Object.freeze({
    url: "https://owvvimydkjsjlrmnzvdi.supabase.co",
    publishableKey: "sb_publishable_fLCaYsS1Pbp1Kd9blLXHSA_s-_9NNtF"
  });
  if (!window.supabase || typeof window.supabase.createClient !== "function") {
    window.KP_SUPABASE_ERROR = "The secure account service could not be loaded. Refresh and try again.";
    return;
  }
  window.KP_SUPABASE_KEY = config.publishableKey;
  window.KP_SUPABASE = window.supabase.createClient(config.url, config.publishableKey, {
    auth: {
      persistSession: true,
      autoRefreshToken: true,
      detectSessionInUrl: true,
      flowType: "pkce"
    }
  });
  window.KP_MARKETPLACE_API = config.url + "/functions/v1/kp-marketplace";
})();
