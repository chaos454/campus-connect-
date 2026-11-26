# Campus Connect

Verified student network for meeting and collaborating with students at your college and across participating campuses.

**Stack:** TanStack Start · React 19 · Supabase · Tailwind CSS v4 · shadcn/ui

The pilot keeps its existing free-compatible Supabase and hosting setup. The SQL setup creates college records but does not seed student profiles. Email confirmation needs tested SMTP configuration before student invitations; see [SETUP.md](./SETUP.md).

## Quick start (local)

```bash
npm install
cp .env.example .env.local
# Fill Supabase keys in .env.local
npm run dev
```

Open [http://localhost:3000](http://localhost:3000).

See **[SETUP.md](./SETUP.md)** for database + auth setup, and **[DEPLOY.md](./DEPLOY.md)** to go live.

## Scripts

| Command | Description |
|---------|-------------|
| `npm run dev` | Dev server (port 3000) |
| `npm run build` | Production build |
| `npm start` | Run production server |
| `npm test` | Unit tests |
| `npm run typecheck` | TypeScript check |

## College emails

Students can sign up only with a domain approved in the Supabase college directory. Administrators maintain this allowlist in `public.colleges`; suffixes alone are not automatically trusted. Cross-college discovery is opt-in from Settings.

## Inter-college features

- **Explore Colleges** shows profiles from other campuses only when the student has opted into network discovery.
- **Random Connect** matches opted-in students from different colleges and reveals their profile to the match. The existing anonymous **Random chat** remains a separate same-college feature.
- Feed posts, groups, and events can be campus-only or network-visible. Database policies enforce visibility and blocks.

## Project layout

```
src/routes/          File-based routes (TanStack Start)
src/components/      UI + campus components
src/integrations/    Supabase + auth
src/lib/             Shared utilities + college directory
drizzle/migrations/  SQL schema & college directory
SETUP_ALL.sql        One-shot DB setup for Supabase
```

## Deploy

Primary target: **Vercel** (`vercel.json` included).  
Also works on Node hosts (Railway, Render, VPS) via `npm run build && npm start`.

Full steps → [DEPLOY.md](./DEPLOY.md)
