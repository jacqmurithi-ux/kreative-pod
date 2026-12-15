import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
export const SUPABASE_URL = "https://owvvimydkjsjlrmnzvdi.supabase.co";
export const SUPABASE_ANON_KEY = "sb_publishable_fLCaYsS1Pbp1Kd9blLXHSA_s-_9NNtF";
export const supabase = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
  auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true }
});
export const siteUrl = () => new URL("../", document.baseURI).origin;
