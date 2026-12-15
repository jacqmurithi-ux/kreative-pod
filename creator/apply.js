(() => {
  const $ = (id) => document.getElementById(id);
  const client = window.KP_SUPABASE;
  const signInPanel = $("signin-panel"), applicationPanel = $("application-panel");
  const signInStatus = $("signin-status"), applicationStatus = $("application-status");
  const signInButton = $("signin"), signUpButton = $("signup"), resetButton = $("reset");
  if (!client) { signInStatus.textContent = window.KP_SUPABASE_ERROR || "Secure account services are unavailable."; signInButton.disabled = true; signUpButton.disabled = true; return; }
  async function refresh() {
    const {data,error} = await client.auth.getSession();
    if (error) { signInStatus.textContent = "We could not verify your session. Please retry."; return; }
    const user = data.session?.user;
    signInPanel.hidden = !!user; applicationPanel.hidden = !user;
    if (!user) return;
    $("signed-in-email").textContent = user.email || "Account";
    const {data:existing,error:lookupError} = await client.from("kp_creator_applications").select("status,display_name,created_at").eq("applicant_user_id",user.id).maybeSingle();
    if (lookupError) { applicationStatus.textContent = "Application service is temporarily unavailable. Please try again later."; $("submit-application").disabled = true; return; }
    if (existing) { $("submit-application").disabled = true; applicationStatus.textContent = "Your application is recorded as: " + existing.status.replaceAll("_"," ") + ". Our team will review it manually."; }
  }
  $("signin-form").addEventListener("submit", async (event) => {
    event.preventDefault(); signInButton.disabled = true; signUpButton.disabled = true;
    signInStatus.textContent = "Signing in…";
    const email=$("email").value.trim(),password=$("password").value;
    const {error}=await client.auth.signInWithPassword({email,password});
    if(error){signInStatus.textContent=error.message||"Sign-in failed. Check your email and password.";signInButton.disabled=false;signUpButton.disabled=false;return;}
    await refresh();signInButton.disabled=false;signUpButton.disabled=false;
  });
  signUpButton.addEventListener("click", async () => {
    const email=$("email").value.trim(),password=$("password").value;
    if(!email||password.length<8){signInStatus.textContent="Enter a valid email and a password of at least 8 characters.";return;}
    signUpButton.disabled=true;signInButton.disabled=true;signInStatus.textContent="Creating your account…";
    const {data,error}=await client.auth.signUp({email,password,options:{emailRedirectTo:location.origin+location.pathname}});
    if(error){signInStatus.textContent=error.message||"Account creation failed.";signUpButton.disabled=false;signInButton.disabled=false;return;}
    if(data.session){signInStatus.textContent="Account created. You can now complete your creator application.";await refresh();}
    else signInStatus.textContent="Account created. If email confirmation is enabled on the project, confirm your address before signing in.";
    signUpButton.disabled=false;signInButton.disabled=false;
  });
  resetButton.addEventListener("click",async()=>{
    const email=$("email").value.trim();
    if(!email){signInStatus.textContent="Enter your email address first.";return;}
    resetButton.disabled=true;signInStatus.textContent="Requesting password reset…";
    const {error}=await client.auth.resetPasswordForEmail(email,{redirectTo:location.origin+location.pathname});
    signInStatus.textContent=error?error.message:"If an account exists for this email, a password reset email has been requested.";
    resetButton.disabled=false;
  });
  $("application-form").addEventListener("submit", async (event) => {
    event.preventDefault(); const {data:{user},error:authError}=await client.auth.getUser();
    if(authError||!user){applicationStatus.textContent="Your session expired. Sign in again.";applicationPanel.hidden=true;signInPanel.hidden=false;return;}
    const payload={applicant_user_id:user.id,display_name:$("display-name").value.trim(),business_name:$("business-name").value.trim()||null,category:$("category").value,bio:$("bio").value.trim(),public_link:$("public-link").value.trim()||null,location_label:$("location").value.trim()||null};
    const button=$("submit-application");button.disabled=true;applicationStatus.textContent="Submitting your application…";
    const {error}=await client.from("kp_creator_applications").insert(payload);
    if(error){button.disabled=false;applicationStatus.textContent=error.code==="23505"?"An application already exists for this account.":"Application could not be submitted. Please retry later.";return;}
    applicationStatus.textContent="Application submitted. Our team will review it manually. Creator access is not automatic.";
  });
  $("signout").addEventListener("click",async()=>{await client.auth.signOut();applicationStatus.textContent="";$("submit-application").disabled=false;await refresh();});
  client.auth.onAuthStateChange(()=>{queueMicrotask(refresh);}); refresh();
})();