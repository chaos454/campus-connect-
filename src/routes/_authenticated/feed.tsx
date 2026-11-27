import { useState } from "react";
import { createFileRoute, Link } from "@tanstack/react-router";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Heart, ImagePlus, MessageSquare, Share2, Trash2 } from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/campus/app-shell";
import { Avatar } from "@/components/campus/bits";
import { Button } from "@/components/ui/button";
import { Textarea } from "@/components/ui/textarea";
import { Input } from "@/components/ui/input";
import { ReportContentButton } from "@/components/campus/report-content-button";
import { supabase } from "@/integrations/supabase/client";
import { feedQuery, myId, timeAgo } from "@/lib/social";

export const Route = createFileRoute("/_authenticated/feed")({
  head: () => ({ meta: [{ title: "Feed — Campus Sync" }, { name: "description", content: "Updates from students at your college." }] }),
  component: Feed,
});

function Feed() {
  const qc = useQueryClient();
  const [scope, setScope] = useState<"college" | "all">("college");
  const [image, setImage] = useState<File | null>(null);
  const { data = [], isLoading, isError, error } = useQuery(feedQuery(scope));
  const [body, setBody] = useState("");
  const refresh = () => qc.invalidateQueries({ queryKey: ["feed"] });
  const onError = () => toast.error("Something went wrong. Try again.");

  const post = useMutation({
    mutationFn: async () => {
      let image_url: string | null = null;
      let path: string | null = null;
      if (image) {
        const userId = await myId();
        if (!userId) throw new Error("Please sign in again before posting.");
        path = `${userId}/${crypto.randomUUID()}`;
        const { error: uploadError } = await supabase.storage.from("campus-post-images").upload(path, image, { contentType: image.type });
        if (uploadError) throw uploadError;
        image_url = supabase.storage.from("campus-post-images").getPublicUrl(path).data.publicUrl;
      }
      const { error } = await supabase.from("posts").insert({ body: body.trim(), image_url, visibility: scope });
      if (error && path) await supabase.storage.from("campus-post-images").remove([path]);
      if (error) throw error;
    },
    onSuccess: () => { setBody(""); setImage(null); refresh(); },
    onError,
  });

  return (
    <AppShell>
      <div className="mx-auto max-w-2xl">
        <h1 className="text-3xl font-extrabold">Feed</h1>
        <p className="mt-1 text-muted-foreground">Share with your campus or students who opted into the wider network.</p>
        <div className="mt-4 inline-flex rounded-xl border bg-card p-1" role="group" aria-label="Feed audience">
          <button type="button" aria-pressed={scope === "college"} onClick={() => setScope("college")} className={`rounded-lg px-3 py-2 text-sm ${scope === "college" ? "bg-primary text-primary-foreground" : "text-muted-foreground"}`}>My college</button>
          <button type="button" aria-pressed={scope === "all"} onClick={() => setScope("all")} className={`rounded-lg px-3 py-2 text-sm ${scope === "all" ? "bg-primary text-primary-foreground" : "text-muted-foreground"}`}>All colleges</button>
        </div>
        <div className="mt-6 rounded-2xl bg-card p-4 shadow-card">
          <Textarea value={body} onChange={(e) => setBody(e.target.value)} maxLength={2000} rows={3}
            placeholder="Share something with your campus…" className="resize-none border-0 bg-transparent p-0 shadow-none focus-visible:ring-0" />
          <div className="mt-2 flex justify-end">
            <div className="mr-auto flex min-w-0 items-center gap-2">
              <label className="inline-flex cursor-pointer items-center gap-2 rounded-lg px-2 py-2 text-xs font-medium text-muted-foreground hover:bg-secondary"><ImagePlus className="size-4" />Photo<Input className="sr-only" type="file" accept="image/jpeg,image/png,image/webp" onChange={(e) => { const file = e.target.files?.[0]; if (file && (file.size > 3_145_728 || !["image/jpeg","image/png","image/webp"].includes(file.type))) { toast.error("Choose a JPG, PNG or WebP image under 3 MB."); return; } setImage(file ?? null); }} /></label>
              {image && <span className="max-w-32 truncate text-xs text-muted-foreground">{image.name}</span>}
            </div>
            <Button disabled={!body.trim() || post.isPending} onClick={() => post.mutate()}>{post.isPending ? "Posting…" : "Post"}</Button>
          </div>
        </div>
        {isError && <p role="alert" className="mt-5 rounded-xl border border-destructive/40 bg-destructive/5 p-4 text-sm">We couldn't load posts. {(error as Error).message}</p>}
        {isLoading && <div className="mt-6 h-32 animate-pulse rounded-2xl bg-muted" />}
        {!isLoading && data.length === 0 && <p className="mt-8 text-center text-muted-foreground">Nothing here yet — be the first to post.</p>}
        <div className="mt-6 space-y-4">
          {data.map((p) => <PostCard key={p.id} p={p} refresh={refresh} onError={onError} />)}
        </div>
      </div>
    </AppShell>
  );
}

type P = Awaited<ReturnType<NonNullable<ReturnType<typeof feedQuery>["queryFn"]>>>[number];

function PostCard({ p, refresh, onError }: { p: P; refresh: () => void; onError: () => void }) {
  const qc = useQueryClient();
  const [open, setOpen] = useState(false);
  const [text, setText] = useState("");
  const like = useMutation({
    mutationFn: async () => {
      const userId = await myId();
      if (!userId) throw new Error("Please sign in again.");
      const { error } = p.liked
        ? await supabase.from("post_likes").delete().eq("post_id", p.id).eq("user_id", userId)
        : await supabase.from("post_likes").insert({ post_id: p.id });
      if (error) throw error;
    },
    onMutate: async () => {
      await qc.cancelQueries({ queryKey: ["feed"] });
      const userId = await myId();
      if (!userId) throw new Error("Please sign in again.");
      const previous = qc.getQueriesData<P[]>({ queryKey: ["feed"] });
      qc.setQueriesData<P[]>({ queryKey: ["feed"] }, (items) => items?.map((item) => {
        if (item.id !== p.id) return item;
        const post_likes = p.liked
          ? item.post_likes.filter((likeRow) => likeRow.user_id !== userId)
          : [...item.post_likes, { user_id: userId }];
        return { ...item, liked: !p.liked, post_likes };
      }));
      return { previous };
    },
    onError: (_error, _variables, context) => {
      context?.previous.forEach(([key, value]) => qc.setQueryData(key, value));
      onError();
    },
    onSettled: refresh,
  });
  const comment = useMutation({
    mutationFn: async () => {
      const { error } = await supabase.from("post_comments").insert({ post_id: p.id, body: text.trim() });
      if (error) throw error;
    },
    onSuccess: () => { setText(""); refresh(); }, onError,
  });
  const remove = useMutation({
    mutationFn: async ({ table, id }: { table: "posts" | "post_comments"; id: string }) => {
      const { error } = await supabase.from(table).delete().eq("id", id);
      if (error) throw error;
    },
    onSuccess: refresh, onError,
  });
  async function sharePost() {
    const url = `${window.location.origin}/feed#post-${p.id}`;
    try {
      if (navigator.share) await navigator.share({ title: "Campus Connect post", text: p.body.slice(0, 120), url });
      else { await navigator.clipboard.writeText(url); toast.success("Post link copied."); }
    } catch (error) {
      if (!(error instanceof DOMException && error.name === "AbortError")) toast.error("Could not share this post.");
    }
  }

  return (
    <article id={`post-${p.id}`} className="rounded-2xl bg-card p-5 shadow-card">
      <div className="flex items-center gap-3">
        <Author a={p.author} />
        <span className="ml-auto text-xs text-muted-foreground">{timeAgo(p.created_at)}</span>
        {p.mine && (
          <button aria-label="Delete post" onClick={() => remove.mutate({ table: "posts", id: p.id })} className="text-muted-foreground hover:text-destructive">
            <Trash2 className="size-4" />
          </button>
        )}
      </div>
      <p className="mt-3 whitespace-pre-wrap text-[15px] leading-relaxed">{renderPostBody(p.body)}</p>
      {p.image_url && <img src={p.image_url} alt="Image shared in this post" loading="lazy" className="mt-4 max-h-[32rem] w-full rounded-xl object-cover" />}
      {p.visibility === "all" && p.colleges?.name && <p className="mt-2 text-xs text-muted-foreground">Shared across colleges · {p.colleges.name}</p>}
      <div className="mt-4 flex gap-4 text-sm text-muted-foreground">
        <button aria-pressed={p.liked} disabled={like.isPending} onClick={() => like.mutate()} className={`flex items-center gap-1.5 disabled:opacity-60 ${p.liked ? "text-primary" : "hover:text-foreground"}`}>
          <Heart className={`size-4 ${p.liked ? "fill-current" : ""}`} /> {p.post_likes.length}
        </button>
        <button onClick={() => setOpen(!open)} className="flex items-center gap-1.5 hover:text-foreground">
          <MessageSquare className="size-4" /> {p.comments.length}
        </button>
        <button onClick={() => void sharePost()} className="flex items-center gap-1.5 hover:text-foreground" aria-label="Share post"><Share2 className="size-4" /><span className="sr-only">Share</span></button>
        <ReportContentButton kind="post" id={p.id} compact />
      </div>
      {open && (
        <div className="mt-4 space-y-3 border-t pt-4">
          {p.comments.map((c) => (
            <div key={c.id} className="flex gap-2 text-sm">
              <Avatar name={c.author?.full_name ?? "?"} src={c.author?.avatar_url} size="sm" />
              <div className="flex-1 rounded-xl bg-secondary px-3 py-2">
                <span className="font-semibold">{c.author?.full_name ?? "Student"}</span>{" "}
                <span className="whitespace-pre-wrap">{renderPostBody(c.body)}</span>
              </div>
              <ReportContentButton kind="comment" id={c.id} compact />
              {c.mine && <button aria-label="Delete comment" onClick={() => remove.mutate({ table: "post_comments", id: c.id })} className="text-muted-foreground hover:text-destructive"><Trash2 className="size-3.5" /></button>}
            </div>
          ))}
          <form className="flex gap-2" onSubmit={(e) => { e.preventDefault(); if (text.trim()) comment.mutate(); }}>
            <input value={text} onChange={(e) => setText(e.target.value)} maxLength={1000} placeholder="Write a comment…"
              className="flex-1 rounded-xl border bg-background px-3 py-2 text-sm outline-none focus:ring-2 focus:ring-ring" />
            <Button size="sm" disabled={!text.trim() || comment.isPending}>Reply</Button>
          </form>
        </div>
      )}
    </article>
  );
}

function renderPostBody(body: string) {
  return body.split(/(https?:\/\/[^\s]+)/g).map((part, index) => {
    if (/^https?:\/\//i.test(part)) return <a key={`${index}-${part}`} href={part} target="_blank" rel="noreferrer" className="break-all text-primary underline">{part}</a>;
    return part;
  });
}

export function Author({ a }: { a?: undefined | { full_name: string; username: string; branch: string | null; avatar_url?: string | null; college_short_name?: string } }) {
  if (!a) return <span className="text-sm text-muted-foreground">Student</span>;
  return (
    <Link to="/u/$username" params={{ username: a.username }} className="flex items-center gap-3">
      <Avatar name={a.full_name} src={a.avatar_url} size="sm" />
      <span>
        <span className="block text-sm font-semibold leading-tight">{a.full_name}</span>
        <span className="block text-xs text-muted-foreground">@{a.username}{a.branch ? ` · ${a.branch}` : ""}{a.college_short_name ? ` · ${a.college_short_name}` : ""}</span>
      </span>
    </Link>
  );
}
