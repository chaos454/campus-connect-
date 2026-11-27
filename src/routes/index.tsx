import { createFileRoute, Link } from "@tanstack/react-router";
import { ArrowDown, ArrowRight, Compass, LockKeyhole, ShieldCheck, UsersRound } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Logo } from "@/components/campus/bits";

export const Route = createFileRoute("/")({
  head: () => ({
    meta: [
      { title: "Campus Sync — Your college. Your people." },
      { name: "description", content: "Find classmates, teammates and people worth knowing — all in one place." },
      { property: "og:title", content: "Campus Sync — Your college. Your people." },
      { property: "og:description", content: "A student network for finding your people on campus." },
    ],
  }),
  component: Landing,
});

const FEATURES = [
  {
    no: "01",
    icon: ShieldCheck,
    title: "Only your college",
    detail: "A campus space for students verified with an eligible college email.",
    note: "College email verification",
  },
  {
    no: "02",
    icon: Compass,
    title: "Discover by interest",
    detail: "Find people through interests, branch, year and the things you want to do.",
    note: "People · clubs · study groups",
  },
  {
    no: "03",
    icon: UsersRound,
    title: "Connect with intent",
    detail: "Ask to connect, find teammates, or start a conversation with someone new.",
    note: "Connections · messages · events",
  },
];

function Landing() {
  return (
    <div className="min-h-screen overflow-hidden bg-background">
      <header className="glass-surface absolute inset-x-0 top-0 z-20 border-x-0 border-t-0 border-border/70 bg-background/85">
        <nav aria-label="Main navigation" className="mx-auto flex h-[76px] max-w-[1440px] items-center justify-between px-5 md:px-10">
          <Link to="/" aria-label="Campus Sync home"><Logo /></Link>
          <div className="hidden items-center gap-8 text-[13px] text-muted-foreground lg:flex">
            <a className="transition-colors hover:text-primary" href="#discover">Discover</a>
            <a className="transition-colors hover:text-primary" href="#how-it-works">How it works</a>
            <a className="transition-colors hover:text-primary" href="#privacy">Privacy</a>
          </div>
          <div className="flex items-center gap-2 sm:gap-4">
            <Button asChild variant="ghost" className="h-10 text-muted-foreground">
              <Link to="/auth">Sign in</Link>
            </Button>
            <Button asChild className="h-10 px-4">
              <Link to="/auth" search={{ mode: "signup" }}>Join your campus</Link>
            </Button>
          </div>
        </nav>
      </header>

      <main>
        <section className="relative isolate min-h-[760px] bg-background text-foreground md:min-h-[820px]">
          <div className="hero-atmosphere absolute inset-0 -z-20" />
          <div className="hero-contour absolute inset-0 -z-10 opacity-70" />
          <div className="absolute inset-0 -z-10 bg-gradient-to-r from-background via-background/85 to-transparent" />
          <div className="mx-auto grid min-h-[760px] max-w-[1440px] items-center gap-8 px-5 pb-16 pt-32 md:min-h-[820px] md:grid-cols-[1.05fr_.95fr] md:px-10 md:pb-20 md:pt-28">
            <div className="animate-rise relative z-10 max-w-2xl">
              <div className="mb-8 flex items-center gap-3 text-[10px] font-medium uppercase tracking-[0.22em] text-muted-foreground">
                <span className="size-1.5 rounded-full bg-primary" /> A more connected campus
              </div>
              <h1 className="display-serif text-[clamp(3.7rem,8vw,7.8rem)] leading-[.93] text-foreground">
                Your college.<br />Your people.<br /><span className="text-primary">Your network.</span>
              </h1>
              <p className="mt-8 max-w-lg text-base leading-7 text-muted-foreground md:text-lg md:leading-8">
                Find classmates, teammates and people worth knowing — all in one place.
              </p>
              <div className="mt-9 flex flex-wrap items-center gap-3">
                <Button asChild size="lg" className="h-12 px-6">
                  <Link to="/auth" search={{ mode: "signup" }}>Find your people <ArrowRight className="ml-2 size-4" /></Link>
                </Button>
                <Button asChild size="lg" variant="outline" className="h-12 px-5">
                  <Link to="/auth">I have an account</Link>
                </Button>
              </div>
              <a href="#discover" className="mt-16 inline-flex items-center gap-3 text-[10px] uppercase tracking-[0.2em] text-muted-foreground transition-colors hover:text-primary">
                Explore Campus Sync <ArrowDown className="size-3.5" />
              </a>
            </div>

            <div aria-label="Campus Sync feature preview" className="relative mx-auto hidden h-[520px] w-full max-w-[590px] items-center justify-center md:flex">
              <div className="absolute inset-8 rounded-full border border-primary/10" />
              <div className="absolute inset-20 rounded-full border border-primary/10" />
              <div className="absolute left-[12%] top-[17%] h-36 w-36 rounded-full bg-primary/[0.08] blur-3xl" />
              <div className="glass-surface relative w-[min(100%,420px)] rotate-[2deg] border-primary/15 bg-card/90 p-2 shadow-[0_36px_110px_-40px_rgba(15,34,56,.22)]">
                <div className="border border-border/70 bg-card p-5 sm:p-7">
                  <div className="flex items-center justify-between border-b border-border pb-5">
                    <Logo />
                    <span className="flex items-center gap-2 text-[9px] uppercase tracking-[0.18em] text-muted-foreground"><span className="size-1.5 rounded-full bg-primary" /> Student space</span>
                  </div>
                  <div className="pt-7">
                    <p className="text-[9px] uppercase tracking-[0.2em] text-muted-foreground">Find your next thing</p>
                    <h2 className="display-serif mt-2 text-3xl text-foreground">A campus full of possibility.</h2>
                    <div className="mt-6 divide-y divide-border border-y border-border">
                      <PreviewRow index="01" title="Discover people" caption="Interests, branches and shared goals" icon={<Compass className="size-4" />} />
                      <PreviewRow index="02" title="Find your community" caption="Clubs, study groups and projects" icon={<UsersRound className="size-4" />} />
                      <PreviewRow index="03" title="Start a conversation" caption="Connect first, then message" icon={<ArrowRight className="size-4" />} />
                    </div>
                  </div>
                  <div className="mt-5 flex items-center gap-2 text-[10px] text-muted-foreground"><ShieldCheck className="size-3.5 text-primary" /> College email verified</div>
                </div>
              </div>
              <div className="absolute bottom-[7%] right-[2%] h-24 w-24 rounded-full bg-primary/[0.08] blur-2xl" />
            </div>
          </div>
          <div className="absolute inset-x-0 bottom-0 h-px bg-border" />
        </section>

        <section id="discover" className="bg-background px-5 py-24 md:px-10 md:py-32">
          <div className="mx-auto max-w-[1200px]">
            <div className="grid gap-8 border-b border-border pb-12 md:grid-cols-[.7fr_1.3fr] md:items-end md:pb-16">
              <p className="text-[10px] uppercase tracking-[0.22em] text-muted-foreground">Made for campus life</p>
              <h2 className="display-serif max-w-3xl text-4xl leading-[1.05] md:text-6xl">Good things happen when you find your people.</h2>
            </div>
            <div id="how-it-works" className="grid divide-y divide-border md:grid-cols-3 md:divide-x md:divide-y-0">
              {FEATURES.map(({ no, icon: Icon, title, detail, note }) => (
                <article key={no} className="py-8 md:px-8 md:py-10 first:md:pl-0 last:md:pr-0">
                  <div className="flex items-center justify-between">
                    <span className="font-mono text-[10px] text-muted-foreground">{no}</span>
                    <Icon className="size-[18px] text-foreground/75" strokeWidth={1.5} />
                  </div>
                  <h3 className="mt-9 text-xl font-medium tracking-tight">{title}</h3>
                  <p className="mt-3 min-h-[56px] max-w-sm text-sm leading-6 text-muted-foreground">{detail}</p>
                  <p className="mt-7 border-t border-border pt-4 text-[10px] uppercase tracking-[0.14em] text-muted-foreground">{note}</p>
                </article>
              ))}
            </div>
          </div>
        </section>

        <section id="privacy" className="border-y border-border bg-secondary/45 px-5 py-20 text-foreground md:px-10 md:py-28">
          <div className="mx-auto grid max-w-[1200px] gap-12 md:grid-cols-[.75fr_1.25fr] md:items-center">
            <div>
              <div className="flex size-11 items-center justify-center border border-border bg-card"><LockKeyhole className="size-5 text-primary" strokeWidth={1.5} /></div>
              <p className="mt-7 text-[10px] uppercase tracking-[0.2em] text-muted-foreground">Your space, your call</p>
            </div>
            <div>
              <h2 className="display-serif text-4xl leading-tight md:text-6xl">A more thoughtful way to meet on campus.</h2>
              <p className="mt-6 max-w-2xl text-sm leading-7 text-muted-foreground md:text-base">
                Campus Sync is built around college email verification, connection requests and controls for managing who can discover you. Take a moment to review your visibility settings, and use block or report controls if an interaction feels wrong.
              </p>
              <Link to="/auth" search={{ mode: "signup" }} className="mt-8 inline-flex items-center gap-2 text-sm font-medium text-primary transition-colors hover:underline">
                Join your campus <ArrowRight className="size-4" />
              </Link>
            </div>
          </div>
        </section>

        <section className="px-5 py-24 md:px-10 md:py-36">
          <div className="mx-auto max-w-[1200px]">
            <p className="text-[10px] uppercase tracking-[0.22em] text-muted-foreground">Campus is more than a place</p>
            <div className="mt-6 flex flex-col items-start justify-between gap-9 md:flex-row md:items-end">
              <div>
                <h2 className="display-serif max-w-3xl text-5xl leading-[1.02] md:text-7xl">Your campus is bigger than your classroom.</h2>
                <p className="mt-6 text-sm text-muted-foreground md:text-base">Find your people. Build your network. Make campus life count.</p>
              </div>
              <Button asChild size="lg" className="h-12 shrink-0 px-6">
                <Link to="/auth" search={{ mode: "signup" }}>Join Campus Sync <ArrowRight className="ml-2 size-4" /></Link>
              </Button>
            </div>
          </div>
        </section>
      </main>

      <footer className="border-t border-border px-5 py-7 md:px-10">
        <div className="mx-auto flex max-w-[1440px] flex-col gap-4 text-xs text-muted-foreground sm:flex-row sm:items-center sm:justify-between">
          <Link to="/" aria-label="Campus Sync home"><Logo className="text-foreground" /></Link>
          <span>© {new Date().getFullYear()} Campus Sync</span>
          <div className="flex gap-5"><a href="#privacy" className="hover:text-foreground">Privacy</a><Link to="/auth" className="hover:text-foreground">Sign in</Link></div>
        </div>
      </footer>
    </div>
  );
}

function PreviewRow({ index, title, caption, icon }: { index: string; title: string; caption: string; icon: React.ReactNode }) {
  return (
    <div className="flex items-center gap-3 py-4">
      <span className="font-mono text-[9px] text-muted-foreground">{index}</span>
      <span className="grid size-9 shrink-0 place-items-center border border-border text-primary">{icon}</span>
      <div className="min-w-0 flex-1">
        <p className="text-[13px] font-medium text-foreground">{title}</p>
        <p className="mt-1 truncate text-[10px] text-muted-foreground">{caption}</p>
      </div>
      <ArrowRight className="size-3.5 text-muted-foreground" />
    </div>
  );
}
