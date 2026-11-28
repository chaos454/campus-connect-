import { useEffect, useState, type ReactNode } from "react";
import { Link, useNavigate } from "@tanstack/react-router";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { Compass, Home, LogOut, Settings, Users, CalendarDays, FolderKanban, BookOpen, MessageCircle, UsersRound, Radio, Newspaper, Building2, MoreHorizontal } from "lucide-react";
import { supabase } from "@/integrations/supabase/client";
import { meQuery } from "@/lib/campus";
import { Avatar, Logo } from "./bits";
import { ThemeToggle } from "./theme-toggle";

const NAV = [
  { to: "/home", label: "Home", icon: Home },
  { to: "/discover", label: "Discover", icon: Compass },
  { to: "/explore-colleges", label: "Explore Colleges", icon: Building2 },
  { to: "/connections", label: "Connections", icon: Users },
  { to: "/messages", label: "Messages", icon: MessageCircle },
  { to: "/random-connect", label: "Random Connect", icon: Radio },
  { to: "/random-chat", label: "Random chat", icon: Radio },
  { to: "/feed", label: "Feed", icon: Newspaper },
  { to: "/communities", label: "Communities", icon: UsersRound },
  { to: "/events", label: "Events", icon: CalendarDays },
  { to: "/projects", label: "Projects", icon: FolderKanban },
  { to: "/study-groups", label: "Study groups", icon: BookOpen },
  { to: "/settings", label: "Settings", icon: Settings },
] as const;

export function AppShell({ children }: { children: ReactNode }) {
  const [moreOpen, setMoreOpen] = useState(false);
  const { data, isLoading } = useQuery(meQuery);
  const navigate = useNavigate();
  const qc = useQueryClient();

  useEffect(() => {
    if (!isLoading && data && !data.profile) navigate({ to: "/onboarding", replace: true });
  }, [isLoading, data, navigate]);

  async function signOut() {
    await qc.cancelQueries();
    qc.clear();
    await supabase.auth.signOut();
    navigate({ to: "/auth", replace: true });
  }

  const profile = data?.profile;
  const college = profile?.colleges as { short_name: string } | null | undefined;

  return (
    <div className="min-h-screen bg-background md:grid md:grid-cols-[248px_1fr]">
      <aside className="sticky top-0 hidden h-screen flex-col border-r border-sidebar-border bg-sidebar px-4 py-6 md:flex">
        <Link to="/home" className="px-2 py-1"><Logo /></Link>
        {college && (
          <div className="mt-5 border-y border-sidebar-border px-3 py-3 text-xs">
            <div className="font-mono text-[9px] uppercase tracking-[0.18em] text-muted-foreground">Verified campus</div>
            <div className="mt-1 truncate font-medium">{college.short_name}</div>
          </div>
        )}
        <nav aria-label="Main navigation" className="mt-6 flex flex-1 flex-col gap-1 overflow-y-auto">
          {NAV.map((n) => (
            <Link key={n.to} to={n.to}
              className="flex items-center gap-3 rounded-md px-3 py-2.5 text-[13px] font-medium text-muted-foreground transition-colors hover:bg-sidebar-accent hover:text-sidebar-foreground"
              activeProps={{ className: "!bg-sidebar-accent !text-sidebar-foreground" }}>
              <n.icon className="size-4 opacity-75" /> {n.label}
            </Link>
          ))}
        </nav>
        <div className="mt-auto flex items-center gap-2 border-t border-sidebar-border pt-4">
          {profile && (
            <Link to="/u/$username" params={{ username: profile.username }} className="flex min-w-0 flex-1 items-center gap-2">
              <Avatar name={profile.full_name} src={profile.avatar_url} size="sm" />
              <span className="truncate text-sm font-medium">{profile.full_name}</span>
            </Link>
          )}
          <ThemeToggle />
          <button onClick={signOut} aria-label="Sign out" className="rounded-lg p-2 text-muted-foreground hover:bg-secondary hover:text-foreground">
            <LogOut className="size-4" />
          </button>
        </div>
      </aside>

      <header className="glass-surface sticky top-0 z-20 flex items-center justify-between border-b border-border/80 px-4 py-3 md:hidden">
        <Logo />
        <div className="flex items-center gap-2">
          <ThemeToggle />
          <button onClick={signOut} aria-label="Sign out" className="rounded-lg p-2 text-muted-foreground hover:bg-secondary hover:text-foreground"><LogOut className="size-4" /></button>
        </div>
      </header>

      <main className="mx-auto w-full max-w-[1440px] px-4 pb-28 pt-7 md:px-10 md:pb-12 md:pt-12">
        {isLoading || !profile ? <div className="h-40 animate-pulse rounded-2xl bg-muted" /> : <div className="page-enter">{children}</div>}
      </main>

      <nav aria-label="Main navigation" className="glass-surface mobile-glass-nav fixed inset-x-0 bottom-0 z-20 grid grid-cols-5 border-t border-border md:hidden">
        {NAV.filter((n) => ["/home", "/discover", "/random-connect", "/messages"].includes(n.to)).map((n) => (
          <Link key={n.to} to={n.to} onClick={() => setMoreOpen(false)} className="mobile-glass-nav-link flex min-h-16 min-w-0 flex-col items-center justify-center gap-1 px-1 py-2 text-[10px] font-medium text-muted-foreground"
            activeProps={{ className: "mobile-glass-nav-link-active !text-foreground" }}>
            <n.icon className="size-5" /> <span className={n.to === "/random-connect" ? "mobile-glass-nav-long-label" : "truncate"}>{n.label}</span>
          </Link>
        ))}
        <div className="relative flex min-w-0 justify-center">
          {moreOpen && <div className="glass-surface mobile-glass-nav-menu absolute bottom-full right-2 mb-2 grid w-60 gap-1 rounded-2xl p-2 shadow-xl">
            {NAV.filter((n) => !["/home", "/discover", "/random-connect", "/messages"].includes(n.to)).map((n) => <Link key={n.to} to={n.to} onClick={() => setMoreOpen(false)} className="mobile-glass-nav-menu-link flex items-center gap-3 rounded-lg px-3 py-2.5 text-sm text-muted-foreground hover:bg-secondary hover:text-foreground" activeProps={{ className: "mobile-glass-nav-menu-link-active !text-foreground" }}><n.icon className="size-4" />{n.label}</Link>)}
          </div>}
          <button type="button" onClick={() => setMoreOpen((open) => !open)} aria-expanded={moreOpen} aria-label={moreOpen ? "Close more navigation" : "More navigation"} className="mobile-glass-nav-link mobile-glass-nav-more flex min-h-16 w-full flex-col items-center justify-center gap-1 px-1 py-2 text-[10px] font-medium text-muted-foreground hover:text-foreground">
            <MoreHorizontal className="size-5" /><span>More</span>
          </button>
        </div>
      </nav>
    </div>
  );
}
