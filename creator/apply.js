(() => {
  const $ = (id) => document.getElementById(id);
  const client = window.KP_SUPABASE;
  const signInPanel = $("signin-panel"), applicationPanel = $("application-panel");
  const signInStatus = $("signin-status"), applicationStatus = $("application-status");
  const signInButton = $("signin"), signUpButton = $("signup"), resetButton = $("reset");
  const applicationForm = $("application-form"), submitButton = $("submit-application");

  if (!client) {
    signInStatus.textContent = window.KP_SUPABASE_ERROR || "Secure account services are unavailable.";
    signInButton.disabled = true;
    signUpButton.disabled = true;
    return;
  }

  async function refresh() {
    applicationForm.hidden = true;
    const { data, error } = await client.auth.getSession();
    if (error) {
      signInStatus.textContent = "We could not verify your session. Please retry.";
      return;
    }
    const user = data.session?.user;
    signInPanel.hidden = !!user;
    applicationPanel.hidden = !user;
    if (!user) return;

    $("signed-in-email").textContent = user.email || "Account";
    applicationStatus.textContent = "Checking your creator and application status…";
    submitButton.disabled = true;

    // Production schema uses kp_creator_members (not kp_creator_memberships).
    const { data: memberships, error: membershipError } = await client
      .from("kp_creator_members")
      .select("creator_id,membership_role,status")
      .eq("user_id", user.id)
      .eq("status", "active");

    if (membershipError) {
      applicationStatus.textContent = "We could not verify creator access. Please try again later.";
      return;
    }

    const activeMembership = (memberships || []).find(m => m.status === "active");
    if (activeMembership) {
      const { data: creator, error: creatorError } = await client
        .from("kp_creators").select("status")
        .eq("id", activeMembership.creator_id).maybeSingle();
      if (creatorError) {
        applicationStatus.textContent = "Your creator status could not be verified. Please retry.";
        return;
      }
      if (creator?.status === "active") {
        applicationStatus.textContent = "Your creator membership is active. Opening Creator Studio…";
        location.replace("dashboard.html");
        return;
      }
      applicationStatus.textContent = "Your creator membership is awaiting activation.";
      return;
    }

    // Production schema uses applicant_user_id and submitted status.
    const { data: existing, error: lookupError } = await client
      .from("kp_creator_applications")
      .select("status,display_name,created_at")
      .eq("applicant_user_id", user.id)
      .maybeSingle();

    if (lookupError) {
      applicationStatus.textContent = "Application status is temporarily unavailable. Please try again later.";
      return;
    }
    if (existing) {
      const status = String(existing.status || "submitted").replaceAll("_", " ");
      applicationStatus.textContent = "Your application is recorded as: " + status +
        ". Our team reviews every application manually. You cannot submit a second application from this account.";
      submitButton.disabled = true;
      return;
    }
    applicationStatus.textContent = "Your account is ready. Complete the form below to apply.";
    applicationForm.hidden = false;
    submitButton.disabled = false;
  }

  $("signin-form").addEventListener("submit", async (event) => {
    event.preventDefault();
    signInButton.disabled = true; signUpButton.disabled = true;
    signInStatus.textContent = "Signing in…";
    const { error } = await client.auth.signInWithPassword({
      email: $("email").value.trim(), password: $("password").value
    });
    if (error) {
      signInStatus.textContent = error.message || "Sign-in failed. Check your email and password.";
      signInButton.disabled = false; signUpButton.disabled = false; return;
    }
    await refresh();
    signInButton.disabled = false; signUpButton.disabled = false;
  });

  signUpButton.addEventListener("click", async () => {
    const email = $("email").value.trim(), password = $("password").value;
    if (!email || password.length < 8) {
      signInStatus.textContent = "Enter a valid email and a password of at least 8 characters."; return;
    }
    signUpButton.disabled = true; signInButton.disabled = true;
    signInStatus.textContent = "Creating your account…";
    const { data, error } = await client.auth.signUp({
      email, password, options: { emailRedirectTo: location.origin + location.pathname }
    });
    if (error) {
      signInStatus.textContent = error.message || "Account creation failed.";
      signUpButton.disabled = false; signInButton.disabled = false; return;
    }
    signInStatus.textContent = data.session
      ? "Account created. You can now complete your creator application."
      : "Account created. Confirm your email if required, then sign in.";
    if (data.session) await refresh();
    signUpButton.disabled = false; signInButton.disabled = false;
  });

  resetButton.addEventListener("click", async () => {
    const email = $("email").value.trim();
    if (!email) { signInStatus.textContent = "Enter your email address first."; return; }
    resetButton.disabled = true; signInStatus.textContent = "Requesting password reset…";
    const { error } = await client.auth.resetPasswordForEmail(email, {
      redirectTo: location.origin + location.pathname
    });
    signInStatus.textContent = error ? error.message :
      "If an account exists for this email, a password reset email has been requested.";
    resetButton.disabled = false;
  });

  applicationForm.addEventListener("submit", async (event) => {
    event.preventDefault();
    const { data: { user }, error: authError } = await client.auth.getUser();
    if (authError || !user) {
      applicationStatus.textContent = "Your session expired. Sign in again.";
      applicationPanel.hidden = true; signInPanel.hidden = false; return;
    }
    const payload = {
      applicant_user_id: user.id,
      display_name: $("display-name").value.trim(),
      business_name: $("business-name").value.trim() || null,
      category: $("category").value,
      bio: $("bio").value.trim(),
      public_link: $("public-link").value.trim() || null,
      location_label: $("location").value.trim() || null
    };
    submitButton.disabled = true; applicationStatus.textContent = "Submitting your application…";
    const { error } = await client.from("kp_creator_applications").insert(payload);
    if (error) {
      submitButton.disabled = false;
      applicationStatus.textContent = error.code === "23505"
        ? "An application already exists for this account. Refresh to view its status."
        : "Application could not be submitted. Please retry later.";
      if (error.code === "23505") applicationForm.hidden = true;
      return;
    }
    applicationForm.hidden = true;
    applicationStatus.textContent = "Application submitted successfully. Our team will review it manually. Creator access is not automatic.";
  });

  $("signout").addEventListener("click", async () => {
    await client.auth.signOut();
    applicationStatus.textContent = ""; applicationForm.hidden = true; await refresh();
  });
  client.auth.onAuthStateChange(() => { queueMicrotask(refresh); });
  refresh();
})();
