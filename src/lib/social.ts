import { queryOptions } from "@tanstack/react-query";
import { supabase } from "@/integrations/supabase/client";

export type Person = { id: string; full_name: string; username: string; branch: string | null; year: number | null; avatar_url?: string | null; college_name?: string; college_short_name?: string };
export type GroupKind = "community" | "project" | "study";

async function collegeMap(ids: string[]) {
  const unique = [...new Set(ids)];
  if (!unique.length) return new Map<string, { name: string; short_name: string }>();
  const { data, error } = await supabase.from("colleges").select("id, name, short_name").in("id", unique);
  if (error) throw error;
  return new Map((data ?? []).map((college) => [college.id, { name: college.name, short_name: college.short_name }]));
}

export async function myId() {
  const { data } = await supabase.auth.getSession();
  return data.session?.user.id ?? "";
}

export async function people(ids: string[]) {
  const uniq = [...new Set(ids)];
  if (!uniq.length) return new Map<string, Person>();
  const { data, error } = await supabase.rpc("campus_people_v2", { _ids: uniq });
  if (error) throw error;
  return new Map((data ?? []).map((p) => [p.id, p as Person]));
}

export function timeAgo(iso: string) {
  const s = (Date.now() - new Date(iso).getTime()) / 1000;
  if (s < 60) return "just now";
  if (s < 3600) return `${Math.floor(s / 60)}m`;
  if (s < 86400) return `${Math.floor(s / 3600)}h`;
  if (s < 604800) return `${Math.floor(s / 86400)}d`;
  return new Date(iso).toLocaleDateString();
}

export const feedQuery = (scope: "college" | "all") => queryOptions({
  queryKey: ["feed", scope],
  queryFn: async () => {
    const me = await myId();
    const { data: collegeId, error: collegeError } = scope === "college" ? await supabase.rpc("my_college") : { data: null, error: null };
    if (collegeError) throw collegeError;
    const base = supabase
      .from("posts")
      .select("id, body, image_url, visibility, created_at, author_id, college_id, post_likes(user_id), post_comments(id, body, created_at, author_id)");
    const query = scope === "college" && collegeId ? base.eq("college_id", collegeId) : base;
    const { data, error } = await query.order("created_at", { ascending: false }).limit(50);
    if (error) throw error;
    const rows = data ?? [];
    const [map, campuses] = await Promise.all([
      people(rows.flatMap((r) => [r.author_id, ...r.post_comments.map((c) => c.author_id)])),
      collegeMap(rows.map((r) => r.college_id)),
    ]);
    return rows.map((r) => ({
      ...r,
      colleges: campuses.get(r.college_id) ?? null,
      author: map.get(r.author_id),
      liked: r.post_likes.some((l) => l.user_id === me),
      mine: r.author_id === me,
      comments: [...r.post_comments]
        .sort((a, b) => a.created_at.localeCompare(b.created_at))
        .map((c) => ({ ...c, author: map.get(c.author_id), mine: c.author_id === me })),
    }));
  },
});

export const groupsQuery = (kind: GroupKind, scope: "college" | "all" = "all") =>
  queryOptions({
    queryKey: ["groups", kind, scope],
    queryFn: async () => {
      const me = await myId();
      const { data: collegeId, error: collegeError } = scope === "college" ? await supabase.rpc("my_college") : { data: null, error: null };
      if (collegeError) throw collegeError;
      const base = supabase
        .from("groups")
        .select("id, name, description, tags, visibility, created_by, created_at, college_id, group_members(user_id)")
        .eq("kind", kind);
      const query = scope === "college" && collegeId ? base.eq("college_id", collegeId) : base;
      const { data, error } = await query.order("created_at", { ascending: false }).limit(100);
      if (error) throw error;
      const rows = data ?? [];
      const [map, campuses] = await Promise.all([
        people(rows.flatMap((r) => [r.created_by, ...r.group_members.map((m) => m.user_id)])),
        collegeMap(rows.map((r) => r.college_id)),
      ]);
      return rows.map((r) => ({
        ...r,
        colleges: campuses.get(r.college_id) ?? null,
        owner: map.get(r.created_by),
        members: r.group_members.map((m) => map.get(m.user_id)).filter(Boolean) as Person[],
        joined: r.group_members.some((m) => m.user_id === me),
        mine: r.created_by === me,
      }));
    },
  });

export const eventsQuery = (scope: "college" | "all") => queryOptions({
  queryKey: ["events", scope],
  queryFn: async () => {
    const me = await myId();
    const { data: collegeId, error: collegeError } = scope === "college" ? await supabase.rpc("my_college") : { data: null, error: null };
    if (collegeError) throw collegeError;
    const since = new Date(Date.now() - 6 * 3600 * 1000).toISOString();
    const base = supabase
      .from("events")
      .select("id, title, description, location, starts_at, visibility, created_by, college_id, event_rsvps(user_id)")
      .gte("starts_at", since);
    const query = scope === "college" && collegeId ? base.eq("college_id", collegeId) : base;
    const { data, error } = await query.order("starts_at").limit(100);
    if (error) throw error;
    const rows = data ?? [];
      const [map, campuses] = await Promise.all([
        people(rows.map((r) => r.created_by)),
        collegeMap(rows.map((r) => r.college_id)),
      ]);
    return rows.map((r) => ({
      ...r,
        colleges: campuses.get(r.college_id) ?? null,
      host: map.get(r.created_by),
      going: r.event_rsvps.length,
      rsvped: r.event_rsvps.some((x) => x.user_id === me),
      mine: r.created_by === me,
    }));
  },
});

export const threadQuery = (other: string) =>
  queryOptions({
    queryKey: ["thread", other],
    queryFn: async () => {
      const me = await myId();
      const { data, error } = await supabase
        .from("messages")
        .select("id, body, created_at, sender_id")
        .or(`and(sender_id.eq.${me},recipient_id.eq.${other}),and(sender_id.eq.${other},recipient_id.eq.${me})`)
        .order("created_at")
        .limit(500);
      if (error) throw error;
      return (data ?? []).map((m) => ({ ...m, mine: m.sender_id === me }));
    },
  });

export const inboxQuery = queryOptions({
  queryKey: ["inbox"],
  queryFn: async () => {
    const me = await myId();
    const { data, error } = await supabase
      .from("messages")
      .select("body, created_at, sender_id, recipient_id")
      .order("created_at", { ascending: false })
      .limit(300);
    if (error) throw error;
    const last = new Map<string, { body: string; created_at: string }>();
    for (const m of data ?? []) {
      const other = m.sender_id === me ? m.recipient_id : m.sender_id;
      if (!last.has(other)) last.set(other, m);
    }
    return last;
  },
});
