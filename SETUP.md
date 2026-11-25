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

For an existing project, apply migrations in order through `drizzle/migrations/0006_allowlisted_colleges.sql`, including the anonymous-chat and college-directory migrations. Do not re-run the one-shot setup over an existing database.

Anonymous-chat reports are stored in `public.anonymous_chat_reports`; the referenced room and `public.anonymous_chat_messages` retain the context for review. There is no in-app admin console yet. A trusted project administrator can review reports and their chat rows in the Supabase SQL Editor.

The database accepts only domains in its administrator-seeded college directory. If a legitimate campus is missing, verify and add its domain in `public.colleges` before inviting its students. This avoids treating arbitrary academic-looking domains as approved campuses.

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

Open <http://localhost:3000>. Sign up with a verified campus email, confirm it, then complete the profile form. Random chat requires at least two active students from the same college to match.

## 5. Hosting

Use the existing Netlify or Vercel configuration. Set only `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY` as build environment variables. After choosing your site URL, add it to Supabase's Site URL and Redirect URLs. Do not deploy from this setup guide; deployment is a separate manual action.
