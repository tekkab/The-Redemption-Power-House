import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: Record<string, unknown>, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ success: false, error: "Method not allowed." }, 405);

  const authorization = req.headers.get("Authorization") || "";
  const token = authorization.replace(/^Bearer\s+/i, "");
  if (!token || token === authorization) return json({ success: false, error: "Sign in as Super Admin first." }, 401);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return json({ success: false, error: "The secure invitation service is not fully configured." }, 500);
  }

  const authClient = createClient(supabaseUrl, anonKey);
  const { data: authData, error: authError } = await authClient.auth.getUser(token);
  if (authError || !authData.user) return json({ success: false, error: "Your session could not be verified. Please sign in again." }, 401);

  const adminClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  const { data: role, error: roleError } = await adminClient
    .from("admin_roles")
    .select("role")
    .eq("user_id", authData.user.id)
    .maybeSingle();
  if (roleError || role?.role !== "super_admin") {
    return json({ success: false, error: "Only a Super Admin can send member invitations." }, 403);
  }

  let applicationId = "";
  let applicantEmail = "";
  try {
    const body = await req.json();
    applicationId = String(body?.application_id || "");
    applicantEmail = String(body?.email || "").trim();
  } catch {
    return json({ success: false, error: "A valid application reference is required." }, 400);
  }
  const validId = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(applicationId);
  if (!validId && !applicantEmail) {
    return json({ success: false, error: "A valid application reference is required." }, 400);
  }

  const applicationFields = "id,full_name,phone,email,address,status,invitation_sent_at";
  let application: any = null;
  let applicationError: any = null;
  if (validId) {
    const result = await adminClient
      .from("member_applications")
      .select(applicationFields)
      .eq("id", applicationId)
      .maybeSingle();
    application = result.data;
    applicationError = result.error;
  }
  // The email is supplied from the already-visible Super Admin application row.
  // This fallback handles an ID mismatch without widening access: the caller was
  // authenticated and verified as Super Admin above.
  if (!application && !applicationError && applicantEmail) {
    const result = await adminClient
      .from("member_applications")
      .select(applicationFields)
      .eq("email", applicantEmail)
      .maybeSingle();
    application = result.data;
    applicationError = result.error;
  }
  if (applicationError) {
    console.error("Could not look up member application:", applicationError.message);
    return json({ success: false, error: "Database lookup failed: " + applicationError.message }, 500);
  }
  if (!application) {
    console.error("Member application not found for supplied reference:", { applicationId, applicantEmail });
    return json({ success: false, error: "Application not found in this Supabase project. The website and invitation function may be connected to different projects, or the application reference does not match." }, 404);
  }
  if (application.status !== "approved") return json({ success: false, error: "Approve this application before sending an invitation." }, 409);
  if (application.invitation_sent_at) return json({ success: false, error: "An invitation has already been sent for this application." }, 409);

  const { data: invited, error: inviteError } = await adminClient.auth.admin.inviteUserByEmail(
    application.email,
    {
      data: {
        full_name: application.full_name,
        phone: application.phone,
        address: application.address || "",
        trph_application_id: application.id,
      },
    },
  );
  if (inviteError || !invited.user) {
    return json({
      success: false,
      error: inviteError?.message || "Supabase did not return the invited account.",
    }, 400);
  }

  // The existing on_auth_user_created_membership trigger creates the TRPH member
  // row automatically. Save the applicant's address after that trigger has run.
  if (application.address) {
    const { error: memberError } = await adminClient
      .from("members")
      .update({ address: application.address })
      .eq("id", invited.user.id);
    if (memberError) {
      console.error("Invitation sent, but member address could not be saved:", memberError.message);
    }
  }

  const { error: trackingError } = await adminClient
    .from("member_applications")
    .update({
      invitation_sent_at: new Date().toISOString(),
      invited_by: authData.user.id,
      invited_user_id: invited.user.id,
    })
    .eq("id", application.id)
    .is("invitation_sent_at", null);

  if (trackingError) {
    console.error("Invitation sent but application tracking update failed:", trackingError.message);
    return json({ success: true, email: application.email, warning: "Invitation was sent, but the application record could not be updated. Do not send another invitation." });
  }

  return json({ success: true, email: application.email });
});
