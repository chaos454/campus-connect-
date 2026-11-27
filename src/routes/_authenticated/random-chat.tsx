import { useRef, useState } from "react";
import { createFileRoute, Link } from "@tanstack/react-router";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Flag, HeartHandshake, LockKeyhole, MessageCircle, Radio, ShieldAlert, SkipForward, Square, UserRoundX } from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/campus/app-shell";
import { Button } from "@/components/ui/button";
import { Textarea } from "@/components/ui/textarea";
import { supabase } from "@/integrations/supabase/client";

type ChatState = { status: "idle" | "waiting" | "active" | "ended"; room_id?: string; my_alias?: string; partner_alias?: string; revealed?: boolean; identity?: { full_name: string; username: string } | null };
type ChatMessage = { id: string; alias: string; body: string; created_at: string; mine: boolean };
type ChatAction =
  | { name: "anonymous_chat_send"; room: string; body: string }
  | { name: "anonymous_chat_end"; room: string; skip: boolean }
  | { name: "anonymous_chat_cancel" }
  | { name: "anonymous_chat_block"; room: string }
  | { name: "anonymous_chat_report"; room: string; reason: string }
  | { name: "anonymous_chat_consent"; room: string };

async function executeAction(action: ChatAction) {
  let error: { message: string } | null = null;
  switch (action.name) {
    case "anonymous_chat_send": ({ error } = await supabase.rpc(action.name, { _room: action.room, _body: action.body })); break;
    case "anonymous_chat_end": ({ error } = await supabase.rpc(action.name, { _room: action.room, _skip: action.skip })); break;
    case "anonymous_chat_cancel": ({ error } = await supabase.rpc(action.name)); break;
    case "anonymous_chat_block": ({ error } = await supabase.rpc(action.name, { _room: action.room })); break;
    case "anonymous_chat_report": ({ error } = await supabase.rpc(action.name, { _room: action.room, _reason: action.reason })); break;
    case "anonymous_chat_consent": ({ error } = await supabase.rpc(action.name, { _room: action.room })); break;
  }
  if (error) throw error;
}

export const Route = createFileRoute("/_authenticated/random-chat")({
  head: () => ({ meta: [{ title: "Random chat — Campus Sync" }, { name: "description", content: "Anonymous, same-campus conversations." }] }),
  component: RandomChat,
});

function RandomChat() {
  const qc = useQueryClient();
  const [body, setBody] = useState("");
  const [reason, setReason] = useState("");
  const searchingRef = useRef(false);
  const chat = useQuery<ChatState>({
    queryKey: ["anonymous-chat-state"],
    queryFn: async () => {
      const { data, error } = await supabase.rpc(searchingRef.current ? "anonymous_chat_match" : "anonymous_chat_resume");
      if (error) throw error;
      const next = data as unknown as ChatState;
      if (next.status === "active" || next.status === "waiting") searchingRef.current = true;
      return next;
    },
    refetchInterval: 5000,
    retry: false,
  });
  const state = chat.data;
  const room = state?.room_id;
  const messages = useQuery<ChatMessage[]>({
    queryKey: ["anonymous-chat-messages", room],
    enabled: Boolean(room && state?.status === "active"),
    queryFn: async () => {
      if (!room) throw new Error("No active anonymous chat");
      const { data, error } = await supabase.rpc("anonymous_chat_read", { _room: room });
      if (error) throw error;
      return data ?? [];
    },
    refetchInterval: 2500,
  });

  const run = useMutation({
    mutationFn: executeAction,
    onSuccess: async (_data, action) => {
      setBody("");
      setReason("");
      if (action.name === "anonymous_chat_report") toast.success("Report saved for campus admin review.");
      if (action.name === "anonymous_chat_block") toast.success("Student blocked. You won't be matched again.");
      if (action.name === "anonymous_chat_cancel" || action.name === "anonymous_chat_block" || (action.name === "anonymous_chat_end" && !action.skip)) searchingRef.current = false;
      if (action.name === "anonymous_chat_end" && action.skip) searchingRef.current = true;
      await qc.invalidateQueries({ queryKey: ["anonymous-chat-state"] });
      await qc.invalidateQueries({ queryKey: ["anonymous-chat-messages"] });
    },
    onError: (error) => toast.error(error.message || "That action could not be completed."),
  });

  async function findSomeone() {
    searchingRef.current = true;
    const { data, error } = await supabase.rpc("anonymous_chat_match");
    if (error) { searchingRef.current = false; toast.error(error.message); return; }
    qc.setQueryData(["anonymous-chat-state"], data as unknown as ChatState);
  }

  const activeState = state?.status === "active" ? state : null;
  const active = Boolean(activeState);
  const waiting = state?.status === "waiting";

  return (
    <AppShell>
      <div className="mx-auto max-w-3xl">
        <div className="flex items-start gap-3">
          <div className="rounded-2xl bg-primary/10 p-3 text-primary"><Radio className="size-6" /></div>
          <div><h1 className="text-3xl font-extrabold">Random chat</h1><p className="mt-1 text-muted-foreground">Meet a verified student from your college, anonymously.</p></div>
        </div>

        <div className="mt-6 flex gap-3 rounded-2xl border border-amber-500/30 bg-amber-500/5 p-4 text-sm">
          <ShieldAlert className="mt-0.5 size-5 shrink-0 text-amber-600" />
          <div><p className="font-semibold">Keep it kind and protect your privacy.</p><p className="mt-1 text-muted-foreground">Your name, username, photo and profile stay hidden. Don’t share personal details. Leave, skip, block or report at any time. Reports are saved for campus administrators to review.</p></div>
        </div>

        {chat.isError && <div role="alert" className="mt-6 rounded-xl border border-destructive/40 bg-destructive/5 p-4 text-sm"><b>Chat setup is unavailable.</b> {chat.error.message}<p className="mt-1 text-muted-foreground">The Supabase administrator needs to apply the latest database migration and confirm your profile is verified.</p><Button className="mt-3" variant="outline" onClick={() => chat.refetch()}>Try again</Button></div>}

        {!active && !chat.isError && <section className="mt-6 rounded-2xl bg-card p-6 shadow-card">
          <div className="flex items-center gap-3"><div className={`size-2.5 rounded-full ${waiting ? "animate-pulse bg-amber-500" : "bg-muted-foreground"}`} /><div className="font-semibold">{chat.isLoading ? "Connecting…" : waiting ? "Looking for a classmate…" : state?.status === "ended" ? "That chat has ended." : "Ready when you are."}</div></div>
          <p className="mt-2 text-sm text-muted-foreground">{waiting ? "We’ll connect you when another student from your campus is available." : "Matching is limited to verified students from your college."}</p>
          {waiting && <Button className="mt-5" variant="outline" disabled={run.isPending} onClick={() => run.mutate({ name: "anonymous_chat_cancel" })}><Square className="mr-2 size-4" />Stop searching</Button>}
          {!waiting && <Button className="mt-5" disabled={chat.isLoading} onClick={findSomeone}><Radio className="mr-2 size-4" />Find someone</Button>}
        </section>}

        {activeState && room && <section className="mt-6 overflow-hidden rounded-2xl bg-card shadow-card">
          <div className="flex flex-wrap items-center justify-between gap-3 border-b p-4">
            <div><div className="font-semibold">{activeState.my_alias} <span className="text-muted-foreground">chatting with</span> {activeState.partner_alias}</div><p className="mt-0.5 text-xs text-muted-foreground">Anonymous · same college</p></div>
            <div className="flex flex-wrap gap-2">
              <Button size="sm" variant="outline" disabled={run.isPending || activeState.revealed} onClick={() => run.mutate({ name: "anonymous_chat_consent", room })}><HeartHandshake className="mr-1.5 size-4" />{activeState.revealed ? "Identity revealed" : "Ask to reveal"}</Button>
              <Button size="sm" variant="outline" disabled={run.isPending} onClick={() => run.mutate({ name: "anonymous_chat_end", room, skip: true })}><SkipForward className="mr-1.5 size-4" />Skip</Button>
              <Button size="sm" variant="outline" disabled={run.isPending} onClick={() => run.mutate({ name: "anonymous_chat_end", room, skip: false })}><Square className="mr-1.5 size-4" />Leave</Button>
              <Button size="sm" variant="outline" disabled={run.isPending} onClick={() => run.mutate({ name: "anonymous_chat_block", room })}><UserRoundX className="mr-1.5 size-4" />Block</Button>
            </div>
          </div>
          {activeState.revealed && activeState.identity && <div className="border-b bg-primary/5 px-4 py-3 text-sm"><LockKeyhole className="mr-2 inline size-4" />You both agreed to reveal. {activeState.identity.full_name} · <Link className="font-semibold text-primary" to="/u/$username" params={{ username: activeState.identity.username }}>@{activeState.identity.username}</Link></div>}
          <div className="flex min-h-[280px] max-h-[48vh] flex-col gap-2 overflow-y-auto p-4">
            {messages.isError && <p role="alert" className="text-sm text-destructive">Messages could not be loaded. Please retry.</p>}
            {messages.isLoading && <p className="text-center text-sm text-muted-foreground">Loading chat…</p>}
            {!messages.isLoading && messages.data?.length === 0 && <p className="m-auto flex items-center gap-2 text-center text-sm text-muted-foreground"><MessageCircle className="size-4" />Say hello. Your identity stays hidden unless you both agree.</p>}
            {messages.data?.map((m) => <div key={m.id} className={`flex ${m.mine ? "justify-end" : ""}`}><div className={`max-w-[80%] rounded-2xl px-3.5 py-2 text-sm ${m.mine ? "bg-primary text-primary-foreground" : "bg-secondary"}`}><div className="mb-1 text-[10px] opacity-70">{m.alias}</div><p className="whitespace-pre-wrap break-words">{m.body}</p></div></div>)}
          </div>
          <form className="flex gap-2 border-t p-3" onSubmit={(e) => { e.preventDefault(); const value = body.trim(); if (value && room) run.mutate({ name: "anonymous_chat_send", room, body: value }); }}>
            <Textarea aria-label="Anonymous chat message" value={body} onChange={(e) => setBody(e.target.value)} maxLength={2000} rows={2} placeholder="Write a message…" />
            <Button className="self-end" disabled={!body.trim() || run.isPending}>Send</Button>
          </form>
          <div className="grid gap-3 border-t p-4 sm:grid-cols-[1fr_auto]">
            <Textarea aria-label="Report reason" value={reason} onChange={(e) => setReason(e.target.value)} maxLength={500} rows={2} placeholder="Report a safety concern (3–500 characters)…" />
            <Button variant="destructive" disabled={reason.trim().length < 3 || run.isPending || !room} className="self-end" onClick={() => room && run.mutate({ name: "anonymous_chat_report", room, reason })}><Flag className="mr-2 size-4" />Report</Button>
          </div>
        </section>}
      </div>
    </AppShell>
  );
}
