# Hosting the Campus Connect pilot

This repository is prepared for Vercel with the Nitro adapter. The existing Netlify adapter remains available as a fallback. This guide documents the deployment; nothing has been deployed and no hosting account was changed.

## Is Vercel Hobby appropriate?

Vercel Hobby is free, but its current terms limit it to personal or non-commercial use. A small student pilot with no revenue may be non-commercial, but serving an ongoing community is not clearly a personal project. Get written confirmation from Vercel support before hosting this public pilot on Hobby. The terms also reserve broad discretion to change or disable Hobby deployments. If support does not confirm eligibility, use the existing Netlify Free setup: Netlify says its Free plan permits commercial use, with a monthly credit limit.

Vercel Hobby currently includes 100 GB fast data transfer, 1 million function invocations, 4 CPU-hours and 360 GB-hours provisioned memory. Hobby has no billing cycle; on over-limit resources, the affected feature usually pauses until the 30-day usage window allows it again. Do not upgrade, enable paid usage, or add billing details for this pilot. Check the live provider limits before launch because they can change.

## Vercel setup

1. Create/import the repository as a Vercel project. Confirm the framework preset is **TanStack Start**. `vercel.json` sets this preset, and `vite.config.ts` uses Nitro when Vercel builds the project.
2. Select Node.js 24 in project build settings. Keep the detected install/build/output settings; Vercel's TanStack Start integration detects them.
3. Add these environment variables for Production, Preview, and Development as needed:

   | Name | Value |
   |---|---|
   | `VITE_SUPABASE_URL` | Your Supabase project URL |
   | `VITE_SUPABASE_PUBLISHABLE_KEY` | Your Supabase publishable key, or legacy anon key |

   Both values are public client configuration protected by database RLS. Never add a service-role key or any other secret to a `VITE_` variable or the browser bundle. This app does not need a service-role key.

4. Deploy a preview first, then test registration, email confirmation, onboarding, messages, random chat, and Supabase redirects before inviting students. Add the chosen preview/production URL to Supabase Auth **Redirect URLs**. Set its **Site URL** to the canonical site URL.
5. Use the provider's assigned URL for the pilot. Add a custom domain only when ready for launch; no domain purchase is required for local or preview use.

Vercel's current guide for TanStack Start uses Nitro and framework detection; see [Deploy a TanStack Start app to Vercel](https://vercel.com/kb/guide/deploy-a-tanstack-start-app-to-vercel). At the time of this guide, Vercel Hobby has the constraints above. Review its [Terms](https://vercel.com/legal/terms), [Hobby limits](https://vercel.com/docs/plans/hobby), and [Fair Use Guidelines](https://vercel.com/docs/limits/fair-use-guidelines) before selecting it.

## Netlify Free fallback

The Netlify adapter remains active when `VERCEL` is not set. Import the repository into Netlify, use `npm install` and `npm run build`, and set the same two public Supabase variables. The current Netlify Free plan is $0 with 300 credits/month and a hard limit. When credits run out, projects pause until the next monthly reset; Free accounts cannot buy additional credits or enable auto-recharge. Netlify states that Free has no commercial-use restriction. Recheck the [Netlify Free plan](https://www.netlify.com/pricing/), [commercial-use terms](https://www.netlify.com/platform/), and [what happens at the limit](https://docs.netlify.com/manage/accounts-and-billing/billing/resume-paused-projects/) before launch.

## Supabase Auth and email

After choosing a host URL, set that URL as the Supabase Auth **Site URL** and add its callback/redirect patterns, including `http://localhost:3000/**`, under **Redirect URLs**. Keep email confirmation enabled. Before inviting students, configure and test custom SMTP as described in [SETUP.md](./SETUP.md). The built-in Supabase sender is not suitable for student delivery. The current free Resend allowance documented in SETUP is 3,000 emails/month and 100/day, after verifying a sender domain; confirm the provider's live limits before use. No confirmation email is considered ready until an external student address receives and completes a test message.

Stay on free tiers for Supabase, hosting, and SMTP. Monitor quotas and pause invitations if a service limit pauses signups or delivery. Do not enable paid add-ons, overages, or automatic upgrades.
