(() => {
  const $ = (id) => document.getElementById(id);
  const client = window.KP_SUPABASE;
  const signInPanel = $("signin-panel");
  const applicationPanel = $("application-panel");
  const signInStatus = $("signin-status");
  const applicationStatus = $("application-status");
  if (!client) {
    signInStatus.textContent = window.KP_SUPABASE_ERROR || "Secure sign-in is unavailable. Please refresh and try again.";
    return;
  }

  async function refresh() {
    const {data,error} = await client.auth.getSession();
    if (error) { signInStatus.textContent = "We could not verify your session. Please retry."; return; }
    const user = data.session?.user;
    signInPanel.hidden = !!user;
    applicationPanel.hidden = !user;
    if (!user) return;
    $("signed-in-email").textContent = user.email || "Verified account";
    const {data:existing,error:lookupError} = await client.from("kp_creator_applications")
      .select("status,display_name,reviewer_note,created_at").eq("applicant_user_id",user.id).maybeSingle();
    if (lookupError) {
      applicationStatus.textContent = "Your email is verified, but application services are not yet deployed. Please try again after the marketplace release.";
      $("submit-application").disabled = true;
      return;
    }
    if (existing) {
      $("submit-application").disabled = true;
      applicationStatus.textContent = "Your application is recorded as: " + existing.status.replaceAll("_"," ") + ". Our team will review it manually.";
      return;
    }
  }

  $("signin-form").addEventListener("submit", async (event) => {
    event.preventDefault();
    const email = $("email").value.trim();
    signInStatus.textContent = "Sending your secure sign-in link…";
    const {error} = await client.auth.signInWithOtp({
      email,
      options:{shouldCreateUser:true,emailRedirectTo:window.location.href.split("#")[0]}
    });
    signInStatus.textContent = error ? "Could not send the sign-in link. Please check the address and try again." : "Check your email and open the secure link on this device. Then return to this page.";
  });

  $("application-form").addEventListener("submit", async (event) => {
    event.preventDefault();
    const {data:{user},error:authError} = await client.auth.getUser();
    if (authError || !user) { applicationStatus.textContent = "Your session expired. Sign in again."; applicationPanel.hidden=true; signInPanel.hidden=false; return; }
    const payload = {
      applicant_user_id:user.id,
      display_name:$("display-name").value.trim(),
      business_name:$("business-name").value.trim() || null,
      category:$("category").value,
      bio:$("bio").value.trim(),
      public_link:$("public-link").value.trim() || null,
      location_label:$("location").value.trim() || null
    };
    const button = $("submit-application");
    button.disabled = true;
    applicationStatus.textContent = "Submitting your application…";
    const {error} = await client.from("kp_creator_applications").insert(payload);
    if (error) {
      button.disabled = false;
      applicationStatus.textContent = error.code === "23505" ? "An application already exists for this account." : "Your application could not be submitted. The creator application service may still be awaiting deployment.";
      return;
    }
    applicationStatus.textContent = "Application submitted. Thank you — our team will review it manually. Creator access is not automatic.";
  });

  $("signout").addEventListener("click", async () => {
    await client.auth.signOut();
    applicationStatus.textContent = "";
    $("submit-application").disabled = false;
    await refresh();
  });
  client.auth.onAuthStateChange(() => { setTimeout(refresh,0); });
  refresh();
})();