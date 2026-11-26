import { useState } from "react";
import { useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import { Switch } from "@/components/ui/switch";
import { supabase } from "@/integrations/supabase/client";
import { findCollege, INTERESTS, LOOKING_FOR, RELATIONSHIP } from "@/lib/campus";
import { Avatar, Chip } from "./bits";

type P = {
  full_name: string; username: string; branch: string | null; year: number | null; bio: string | null;
  interests: string[]; skills: string[]; looking_for: string[]; relationship_status: string | null;
  show_relationship: boolean; discoverable: boolean; discovery_scope: string; avatar_url: string | null;
};

export function ProfileForm({ initial, mode, onDone }: { initial?: Partial<P>; mode: "create" | "edit"; onDone: () => void }) {
  const qc = useQueryClient();
  const [f, setF] = useState<P>({
    full_name: initial?.full_name ?? "",
    username: initial?.username ?? "",
    branch: initial?.branch ?? "",
    year: initial?.year ?? null,
    bio: initial?.bio ?? "",
    interests: initial?.interests ?? [],
    skills: initial?.skills ?? [],
    looking_for: initial?.looking_for ?? [],
    relationship_status: initial?.relationship_status ?? null,
    show_relationship: initial?.show_relationship ?? false,
    discoverable: initial?.discoverable ?? true,
    avatar_url: initial?.avatar_url ?? null,
    discovery_scope: initial?.discovery_scope ?? (initial?.discoverable === false ? "hidden" : "college"),
  });
  const [busy, setBusy] = useState(false);
  const set = <K extends keyof P>(k: K, v: P[K]) => setF((x) => ({ ...x, [k]: v }));
  const toggle = (k: "interests" | "looking_for", v: string) =>
    set(k, f[k].includes(v) ? f[k].filter((x) => x !== v) : [...f[k], v]);

  async function save(e: React.FormEvent) {
    e.preventDefault();
    const username = f.username.trim().toLowerCase();
    if (!f.full_name.trim() || f.full_name.trim().length > 80 || !/^[a-z0-9_]{3,24}$/.test(username)) {
      toast.error("Add your name (up to 80 characters) and a username (3–24 lowercase letters, numbers or underscores).");
      return;
    }
    setBusy(true);
    try {
      const { data: auth } = await supabase.auth.getSession();
      const user = auth.session?.user;
      if (!user) throw new Error("Please sign in again.");
      const college = await findCollege(user.email ?? "");
      if (!college) throw new Error("Your email isn't from a supported college.");
      if (!college.id) throw new Error("College verification is not ready yet. Ask the campus administrator to apply the latest database setup, then try again.");
      const profileFields = {
        full_name: f.full_name.trim(),
        username,
        branch: f.branch || null,
        year: f.year,
        bio: f.bio || null,
        interests: f.interests,
        skills: f.skills,
        looking_for: f.looking_for,
        relationship_status: f.relationship_status,
        show_relationship: f.show_relationship,
        discoverable: f.discovery_scope !== "hidden",
        discovery_scope: f.discovery_scope,
        avatar_url: f.avatar_url,
        updated_at: new Date().toISOString(),
      };
      const { error } = mode === "create"
        ? await supabase.from("profiles").insert({ ...profileFields, id: user.id, college_id: college.id })
        : await supabase.from("profiles").update(profileFields).eq("id", user.id);
      if (error) throw new Error(error.code === "23505" ? "That username is taken." : error.message);
      await qc.invalidateQueries();
      toast.success(mode === "create" ? "Welcome to Campus!" : "Profile saved");
      onDone();
    } catch (err) {
      toast.error((err as Error).message);
    } finally {
      setBusy(false);
    }
  }

  async function uploadAvatar(file: File | undefined) {
    if (!file) return;
    if (!(["image/jpeg", "image/png", "image/webp"].includes(file.type)) || file.size > 1_572_864) {
      toast.error("Choose a JPG, PNG or WebP image under 1.5 MB.");
      return;
    }
    setBusy(true);
    try {
      const { data: auth } = await supabase.auth.getSession();
      if (!auth.session?.user) throw new Error("Sign in again to update your photo.");
      const path = `${auth.session.user.id}/avatar`;
      const { error } = await supabase.storage.from("campus-avatars").upload(path, file, { upsert: true, contentType: file.type });
      if (error) throw error;
      const { data } = supabase.storage.from("campus-avatars").getPublicUrl(path);
      set("avatar_url", `${data.publicUrl}?v=${Date.now()}`);
      toast.success("Photo uploaded. Save your profile to publish it.");
    } catch (err) {
      toast.error((err as Error).message || "Photo upload failed.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <form onSubmit={save} className="space-y-6">
      <div className="flex items-center gap-4">
        <Avatar name={f.full_name || "Student"} src={f.avatar_url} size="lg" />
        <div className="space-y-1">
          <Label htmlFor="profile-photo">Profile photo</Label>
          <Input id="profile-photo" type="file" accept="image/jpeg,image/png,image/webp" onChange={(e) => uploadAvatar(e.target.files?.[0])} />
          <p className="text-xs text-muted-foreground">JPG, PNG or WebP. Maximum 1.5 MB.</p>
        </div>
      </div>
      <div className="grid gap-4 sm:grid-cols-2">
        <div className="space-y-1.5"><Label>Full name</Label><Input value={f.full_name} onChange={(e) => set("full_name", e.target.value)} /></div>
        <div className="space-y-1.5"><Label>Username</Label><Input value={f.username} maxLength={24} autoComplete="username" onChange={(e) => set("username", e.target.value)} placeholder="e.g. aarav_k" /><p className="text-xs text-muted-foreground">3–24 lowercase letters, numbers or underscores.</p></div>
        <div className="space-y-1.5"><Label>Branch</Label><Input value={f.branch ?? ""} onChange={(e) => set("branch", e.target.value)} placeholder="e.g. Computer Science" /></div>
        <div className="space-y-1.5"><Label>Year</Label>
          <div className="flex gap-1.5">{[1, 2, 3, 4, 5, 6].map((y) => <Chip key={y} active={f.year === y} onClick={() => set("year", y)}>{y}</Chip>)}</div>
        </div>
      </div>
      <div className="space-y-1.5"><Label>Bio</Label><Textarea value={f.bio ?? ""} maxLength={300} onChange={(e) => set("bio", e.target.value)} placeholder="What are you into?" /></div>
      <div className="space-y-2"><Label>Interests</Label>
        <div className="flex flex-wrap gap-1.5">{INTERESTS.map((i) => <Chip key={i} active={f.interests.includes(i)} onClick={() => toggle("interests", i)}>{i}</Chip>)}</div>
      </div>
      <div className="space-y-2"><Label>Looking for</Label>
        <div className="flex flex-wrap gap-1.5">{LOOKING_FOR.map((i) => <Chip key={i} active={f.looking_for.includes(i)} onClick={() => toggle("looking_for", i)}>{i}</Chip>)}</div>
      </div>
      <div className="space-y-1.5"><Label htmlFor="profile-skills">Skills</Label><Input id="profile-skills" value={f.skills.join(", ")} maxLength={300} onChange={(e) => set("skills", e.target.value.split(",").map((x) => x.trim()).filter(Boolean).slice(0, 12))} placeholder="e.g. React, Figma, Python" /><p className="text-xs text-muted-foreground">Separate skills with commas (up to 12).</p></div>
      <div className="space-y-2"><Label>Relationship status (optional)</Label>
        <div className="flex flex-wrap gap-1.5">{RELATIONSHIP.map((i) => <Chip key={i} active={f.relationship_status === i} onClick={() => set("relationship_status", f.relationship_status === i ? null : i)}>{i}</Chip>)}</div>
        <label className="flex items-center gap-2 text-sm text-muted-foreground"><Switch checked={f.show_relationship} onCheckedChange={(v) => set("show_relationship", v)} /> Show it on my profile</label>
      </div>
      <div className="space-y-1.5">
        <Label htmlFor="discovery-scope">Who can discover your profile?</Label>
        <select id="discovery-scope" value={f.discovery_scope} onChange={(e) => set("discovery_scope", e.target.value)} className="w-full rounded-xl border bg-background px-3 py-2.5 text-sm focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
          <option value="college">Visible only to my college</option>
          <option value="all">Discoverable by all Campus Connect colleges</option>
          <option value="hidden">Hide my profile from discovery</option>
        </select>
        <p className="text-xs text-muted-foreground">Cross-college discovery and Random Connect require the all-colleges setting.</p>
      </div>
      <Button type="submit" size="lg" disabled={busy}>{busy ? "Saving…" : mode === "create" ? "Join my campus" : "Save changes"}</Button>
    </form>
  );
}
