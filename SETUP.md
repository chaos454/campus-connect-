# Set up a Campus Connect pilot

## 1. Create a Supabase project

Create a project on the free Supabase plan. In **Project Settings → API**, copy the Project URL and the publishable (or legacy `anon`) key into `.env.local`, based on `.env.example`:

```env
VITE_SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co
VITE_SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLIC_PUBLISHABLE_KEY
```

These are public client settings protected by database RLS. Never use a `service_role` or secret key in `.env.local`, hosting variables prefixed with `VITE_`, or browser code. The app does not need a service-role key.

## 2. Create the database

For a new project, open **SQL Editor → New query**, paste all of `SETUP_ALL.sql`, and run it once. This creates the schema, access policies, college directory, social features, and anonymous-chat functions. It does not create sample student profiles.

For an existing project, apply migrations in order through `drizzle/migrations/0008_random_connect_api_refresh.sql`, including the anonymous-chat and college-directory migrations. Do not re-run the one-shot setup over an existing database.

Migration 0008 reasserts signed-in execute access for Random Connect and notifies PostgREST to reload its schema cache. If the app still reports a missing RPC, confirm the function exists in the same project URL configured in `.env.local`, then run this in the Supabase SQL Editor:

```sql
NOTIFY pgrst, 'reload schema';
```

Anonymous-chat reports are stored in `public.anonymous_chat_reports`; Random Connect and profile/content reports are stored in `public.random_connect_reports`, `public.student_reports`, and `public.community_reports`. A trusted project administrator can review the report tables and referenced chat/content in the Supabase SQL Editor. There is no in-app moderation console.

The database accepts only domains in its administrator-seeded college directory. If a legitimate campus is missing, verify and add its domain in `public.colleges` before inviting its students. Students start discoverable only within their own college; they must choose “Discoverable by all Campus Connect colleges” to appear in Explore Colleges, publish across campuses, join Random Connect, or create network-visible groups/events. They can switch back to campus-only or hidden in Settings.

Profile photos and post images use public Supabase Storage buckets for display. Anyone who obtains an image URL can load that image, so students should upload only a photo they are comfortable sharing with people who can view their profile or post.

## 3. Configure sign-in and confirmation email

In **Authentication → Providers → Email**, enable email/password sign-in and keep **Confirm email** enabled. Add `http://localhost:3000/**` under **Authentication → URL Configuration → Redirect URLs** and set the local Site URL to `http://localhost:3000`.

Do not assume the default mailer will deliver pilot signups: Supabase currently restricts its built-in sender to project team addresses and 2 emails per hour. For real student signups, configure custom SMTP in **Authentication → SMTP Settings**. A currently listed free option is Resend: its free tier lists 3,000 emails/month, 100/day, and 3 domains. Verify a domain you control, create an API key for SMTP, then enter host `smtp.resend.com`, port `465`, username `resend`, that API key as the password, and a sender address on the verified domain in Supabase. Keep the Resend account on its free plan and monitor its quota. Provider limits can change.

After configuring SMTP, test with a student address outside your Supabase organization. Until that succeeds, email confirmation is not ready for the pilot. Keep confirmation enabled; disabling it lets someone register with an email address they do not control.

## 4. Run locally

```powershell
Copy-Item .env.example .env.local
# Edit .env.local with your own Supabase URL and public key.
npm install
npm run dev
```

Open <http://localhost:3000>. Sign up with a supported college email, confirm it, then complete the profile form. The existing anonymous Random chat matches students within the same college; Random Connect is a separate, identity-visible feature that requires two opted-in students from different colleges.

## 5. Hosting

Use the existing Netlify or Vercel configuration. Set only `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY` as build environment variables. After choosing your site URL, add it to Supabase's Site URL and Redirect URLs. Do not deploy from this setup guide; deployment is a separate manual action.
