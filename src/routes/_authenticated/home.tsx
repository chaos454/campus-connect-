import { createFileRoute, Link } from "@tanstack/react-router";
import { ArrowRight, Compass, Radio, UsersRound } from "lucide-react";
import { useQuery } from "@tanstack/react-query";
import { AppShell } from "@/components/campus/app-shell";
import { StudentCard } from "@/components/campus/bits";
import { Button } from "@/components/ui/button";
import { connectionsQuery, meQuery, studentsQuery } from "@/lib/campus";

export const Route = createFileRoute("/_authenticated/home")({
  head: () => ({ meta: [{ title: "Home — Campus Sync" }] }),
  component: Home,
});

function Home() {
  const { data: me } = useQuery(meQuery);
  const { data: students = [], isLoading } = useQuery(studentsQuery(""));
  const { data: conns = [] } = useQuery(connectionsQuery);
  const pending = conns.filter((c) => c.status === "pending" && c.incoming).length;
  const friends = conns.filter((c) => c.status === "accepted").length;
  const college = me?.profile?.colleges as { name: string } | null | undefined;
  const firstName = me?.profile?.full_name.split(" ")[0];

  return (
    <AppShell>
      <section className="relative overflow-hidden border border-border bg-card px-6 py-9 sm:px-9 sm:py-12">
        <div className="absolute -right-20 -top-28 size-80 rounded-full border border-foreground/[0.06]" />
        <div className="absolute -right-5 -top-12 size-52 rounded-full border border-foreground/[0.06]" />
        <div className="relative max-w-2xl">
          <p className="text-[10px] uppercase tracking-[0.2em] text-muted-foreground">Your campus, connected</p>
          <h1 className="display-serif mt-5 text-5xl leading-[1.02] sm:text-6xl">Good to see you{firstName ? `, ${firstName}` : ""}.</h1>
          {college?.name && <p className="mt-4 text-sm text-muted-foreground">{college.name}</p>}
          <p className="mt-6 max-w-lg text-sm leading-6 text-muted-foreground">Discover classmates, find a group to build with, or start a conversation with someone new.</p>
          <div className="mt-7 flex flex-wrap gap-3">
            <Button asChild><Link to="/discover"><Compass className="mr-2 size-4" />Explore people</Link></Button>
            <Button asChild variant="outline"><Link to="/random-connect"><Radio className="mr-2 size-4" />Random Connect</Link></Button>
          </div>
        </div>
      </section>

      {(friends > 0 || pending > 0) && (
        <div className="mt-8 flex flex-wrap gap-x-8 gap-y-3 border-b border-border pb-5 text-xs text-muted-foreground">
          <Link to="/connections" className="inline-flex items-center gap-2 hover:text-foreground"><UsersRound className="size-3.5" />{friends} {friends === 1 ? "connection" : "connections"}</Link>
          {pending > 0 && <Link to="/connections" className="inline-flex items-center gap-2 hover:text-foreground"><span className="size-1.5 rounded-full bg-foreground" />{pending} request{pending === 1 ? "" : "s"} waiting</Link>}
        </div>
      )}

      <section className="mt-12 sm:mt-16">
        <div className="flex items-end justify-between gap-4 border-b border-border pb-4">
          <div>
            <p className="text-[10px] uppercase tracking-[0.18em] text-muted-foreground">A place to start</p>
            <h2 className="mt-2 text-2xl font-medium tracking-tight">People you might click with</h2>
          </div>
          <Link to="/discover" className="mb-1 inline-flex shrink-0 items-center gap-1 text-xs font-medium text-muted-foreground transition-colors hover:text-foreground">Discover all <ArrowRight className="size-3.5" /></Link>
        </div>
        {isLoading ? (
          <div className="mt-5 grid gap-3 sm:grid-cols-2 lg:grid-cols-3" aria-label="Loading people">
            {Array.from({ length: 3 }, (_, i) => <div key={i} className="h-52 animate-pulse border border-border bg-card" />)}
          </div>
        ) : students.length > 0 ? (
          <div className="mt-5 grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
            {students.slice(0, 6).map((s) => <StudentCard key={s.id} s={s} />)}
          </div>
        ) : (
          <div className="mt-5 border border-dashed border-border px-6 py-10 text-center">
            <p className="text-sm font-medium">Your campus is just getting started.</p>
            <p className="mt-2 text-sm text-muted-foreground">Invite a classmate or try Random Connect when more students join.</p>
            <Link to="/discover" className="mt-4 inline-flex items-center gap-1 text-sm font-medium hover:underline">Explore discovery <ArrowRight className="size-3.5" /></Link>
          </div>
        )}
      </section>
    </AppShell>
  );
}
