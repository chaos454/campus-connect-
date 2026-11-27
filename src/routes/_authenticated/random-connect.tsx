import { useRef, useState } from "react";
import { createFileRoute, Link } from "@tanstack/react-router";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Building2, Flag, Radio, ShieldCheck, SkipForward, UserRoundX, Users, X } from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/campus/app-shell";
import { Avatar, Chip } from "@/components/campus/bits";
import { StudentSafetyActions } from "@/components/campus/student-safety-actions";
import { ConnectButton } from "@/components/campus/connect-button";
import { Button } from "@/components/ui/button";
import { Textarea } from "@/components/ui/textarea";
import { INTERESTS, type Student } from "@/lib/campus";
import { supabase } from "@/integrations/supabase/client";

type RandomState = { status: "idle" | "waiting" | "active"; session_id?: string; partner?: Student & { college_name: string; college_short_name: string } };

function explainRandomConnectError(error: unknown) {
  const message = typeof error === "object" && error !== null && "message" in error
    ? String((error as { message?: unknown }).message ?? "")
    : String(error ?? "");
  if (/PGRST202|random_connect_(resume|match)|schema cache/i.test(message)) {
    return {
      message: "The Random Connect database function is missing from this Supabase project’s API schema.",
      action: "Ask a project administrator to apply drizzle/migrations/0007_intercollege_network.sql, then 0008_random_connect_api_refresh.sql. Confirm the app points to that same Supabase project, then reload this page.",
    };
  }
  if (/Enable cross-college discovery/i.test(message)) {
    return {
      message: "Turn on “Discoverable by all Campus Connect colleges” in Settings to use Random Connect.",
      action: "Your name, photo, and college are shown to your cross-college match.",
    };
  }
  return {
    message: "Could not reconnect to Random Connect. Refresh this page and try again.",
    action: "If the problem continues, ask the project administrator to check Supabase logs and confirm migration 0007 is installed.",
  };
}

export const Route = createFileRoute("/_authenticated/random-connect")({
  head: () => ({ meta: [{ title: "Random Connect — Campus Sync" }, { name: "description", content: "Meet a student from another college." }] }),
  component: RandomConnect,
});

function RandomConnect() {
  const qc = useQueryClient();
  const matchingRef = useRef(false);
  const [topics, setTopics] = useState<string[]>([]);
  const [reason, setReason] = useState("");
  const chat = useQuery<RandomState>({
    queryKey: ["random-connect-state"],
    queryFn: async () => {
      const { data, error } = await supabase.rpc(matchingRef.current ? "random_connect_match" : "random_connect_resume", matchingRef.current ? { _topics: topics } : undefined);
      if (error) throw error;
      const next = data as unknown as RandomState;
      if (next.status === "waiting" || next.status === "active") matchingRef.current = true;
      return next;
    },
    refetchInterval: 5000,
    retry: false,
  });
  const state = chat.data;
  const partner = state?.partner;
  const chatError = chat.isError ? explainRandomConnectError(chat.error) : null;
  const start = useMutation({
    mutationFn: async () => {
      matchingRef.current = true;
      const { data, error } = await supabase.rpc("random_connect_match", { _topics: topics });
      if (error) throw error;
      return data as unknown as RandomState;
    },
    onSuccess: (next) => qc.setQueryData(["random-connect-state"], next),
    onError: (error) => { matchingRef.current = false; toast.error(error.message); },
  });
  const stop = useMutation({
    mutationFn: async () => {
      const { error } = await supabase.rpc("random_connect_leave");
      if (error) throw error;
    },
    onSuccess: async () => { matchingRef.current = false; await qc.invalidateQueries({ queryKey: ["random-connect-state"] }); },
    onError: () => toast.error("Could not leave the queue. Try again."),
  });
  const skip = useMutation({
    mutationFn: async () => {
      if (!state?.session_id) return;
      const { error } = await supabase.rpc("random_connect_end", { _session: state.session_id, _skip: true });
      if (error) throw error;
      await new Promise((resolve) => setTimeout(resolve, 5200));
      const { data, error: matchError } = await supabase.rpc("random_connect_match", { _topics: topics });
      if (matchError) throw matchError;
      return data as unknown as RandomState;
    },
    onSuccess: async (next) => { if (next) qc.setQueryData(["random-connect-state"], next); else await qc.invalidateQueries({ queryKey: ["random-connect-state"] }); },
    onError: (error) => toast.error(error.message || "Could not skip this match."),
  });
  const report = useMutation({
    mutationFn: async () => {
      if (!state?.session_id) throw new Error("Match not found");
      const { error } = await supabase.rpc("random_connect_report", { _session: state.session_id, _reason: reason.trim() });
      if (error) throw error;
      const { error: endError } = await supabase.rpc("random_connect_end", { _session: state.session_id, _skip: false });
      if (endError) throw endError;
    },
    onSuccess: async () => { toast.success("Report sent for administrator review."); matchingRef.current = false; setReason(""); await qc.invalidateQueries({ queryKey: ["random-connect-state"] }); },
    onError: () => toast.error("Could not send the report. Try again."),
  });
  const active = state?.status === "active" && partner;

  return (
    <AppShell>
      <div className="mx-auto max-w-3xl">
        <div className="flex items-start gap-3"><div className="rounded-2xl bg-primary/10 p-3 text-primary"><Radio className="size-6" /></div><div><h1 className="text-3xl font-extrabold">Random Connect</h1><p className="mt-1 text-muted-foreground">Meet a student from a different college, then choose whether to connect.</p></div></div>
        <div className="mt-6 flex gap-3 rounded-2xl border border-emerald-600/20 bg-emerald-600/5 p-4 text-sm"><ShieldCheck className="mt-0.5 size-5 shrink-0 text-emerald-700" /><p>Matches are cross-college and profile-visible. Your photo, name and college are shown to your match. You can skip, leave, block or report at any time.</p></div>
        {chatError && <div role="alert" className="mt-5 rounded-xl border border-destructive/40 bg-destructive/5 p-4 text-sm"><b>Random Connect is unavailable.</b> <span>{chatError.message}</span><p className="mt-1 text-muted-foreground">{chatError.action}</p><Button className="mt-3" variant="outline" size="sm" onClick={() => chat.refetch()} disabled={chat.isFetching}>{chat.isFetching ? "Checking…" : "Retry connection"}</Button></div>}

        {!active && !chat.isError && <section className="mt-6 rounded-2xl border bg-card p-5 shadow-card sm:p-7">
          <h2 className="text-lg font-bold">Choose what you’d like to talk about</h2><p className="mt-1 text-sm text-muted-foreground">We’ll prefer people who picked at least one of the same topics.</p>
          <div className="mt-4 flex flex-wrap gap-2">{INTERESTS.map((topic) => <Chip key={topic} active={topics.includes(topic)} onClick={() => setTopics((current) => current.includes(topic) ? current.filter((x) => x !== topic) : [...current, topic].slice(0, 5))}>{topic}</Chip>)}</div>
          {state?.status === "waiting" ? <div className="mt-6 rounded-xl bg-secondary/70 p-4 text-center"><Radio className="mx-auto size-6 animate-pulse text-primary" /><p className="mt-2 font-semibold">Finding someone at another college…</p><p className="mt-1 text-sm text-muted-foreground">You can leave the queue whenever you want.</p><Button className="mt-4" variant="outline" onClick={() => stop.mutate()} disabled={stop.isPending}><X className="mr-2 size-4" />Leave queue</Button></div>
            : <Button className="mt-6 w-full sm:w-auto" onClick={() => start.mutate()} disabled={start.isPending || chat.isLoading}><Radio className="mr-2 size-4" />Start connecting</Button>}
        </section>}

        {active && <section className="mt-6 rounded-2xl border bg-card p-5 shadow-card sm:p-7">
          <div className="flex flex-col gap-5 sm:flex-row sm:items-start">
            <Avatar name={partner.full_name} src={partner.avatar_url} size="lg" />
            <div className="min-w-0 flex-1"><p className="text-xs font-mono uppercase tracking-wider text-primary">Your cross-college match</p><h2 className="mt-1 text-2xl font-bold">{partner.full_name}</h2><p className="text-sm text-muted-foreground">@{partner.username} · {[partner.branch, partner.year ? `${partner.year}${partner.year === 1 ? "st" : partner.year === 2 ? "nd" : partner.year === 3 ? "rd" : "th"} year` : null].filter(Boolean).join(" · ")}</p><div className="mt-3 inline-flex items-center gap-2 rounded-lg bg-secondary px-3 py-2 text-sm font-medium"><Building2 className="size-4" />{partner.college_name}</div>
              {partner.bio && <p className="mt-3 text-sm">{partner.bio}</p>}
              <div className="mt-3 flex flex-wrap gap-1.5">{[...(partner.interests ?? []), ...(partner.skills ?? [])].slice(0, 8).map((tag) => <Chip key={tag}>{tag}</Chip>)}</div>
              <div className="mt-5 flex flex-wrap gap-2"><ConnectButton s={{ ...partner, connection_status: null, is_requester: false }} /><Button asChild variant="outline" size="sm"><Link to="/u/$username" params={{ username: partner.username }}>View profile</Link></Button><Button variant="outline" size="sm" onClick={() => skip.mutate()} disabled={skip.isPending}><SkipForward className="mr-1.5 size-4" />Skip</Button></div>
            </div>
          </div>
          <div className="mt-6 border-t pt-4"><div className="flex flex-wrap items-center gap-2"><Users className="size-4 text-muted-foreground" /><p className="text-sm font-medium">A connection request only goes out if you choose Connect.</p><StudentSafetyActions userId={partner.id} name={partner.full_name} compact onBlocked={() => { matchingRef.current = false; }} /></div>
            {reason.length >= 0 && <div className="mt-3 grid gap-2 sm:grid-cols-[1fr_auto]"><Textarea aria-label="Report reason" value={reason} onChange={(e) => setReason(e.target.value)} maxLength={500} rows={2} placeholder="Report a safety concern (3–500 characters)…" /><Button variant="destructive" disabled={reason.trim().length < 3 || report.isPending} onClick={() => report.mutate()}><Flag className="mr-2 size-4" />Report</Button></div>}
          </div>
        </section>}
      </div>
    </AppShell>
  );
}
