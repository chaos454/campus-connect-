import { createFileRoute } from "@tanstack/react-router";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import { AppShell } from "@/components/campus/app-shell";
import { ProfileForm } from "@/components/campus/profile-form";
import { meQuery } from "@/lib/campus";
import { Button } from "@/components/ui/button";
import { supabase } from "@/integrations/supabase/client";

export const Route = createFileRoute("/_authenticated/settings")({
  head: () => ({ meta: [{ title: "Settings — Campus Sync" }] }),
  component: Settings,
});

function Settings() {
  const { data } = useQuery(meQuery);
  const qc = useQueryClient();
  const blocked = useQuery({ queryKey: ["blocked-students"], queryFn: async () => { const { data, error } = await supabase.rpc("my_blocked_students"); if (error) throw error; return data ?? []; } });
  const unblock = useMutation({ mutationFn: async (id: string) => { const { error } = await supabase.rpc("unblock_student", { _other: id }); if (error) throw error; }, onSuccess: () => { toast.success("Student unblocked."); void qc.invalidateQueries({ queryKey: ["blocked-students"] }); }, onError: () => toast.error("Could not unblock student.") });
  const p = data?.profile;
  return (
    <AppShell>
      <h1 className="text-3xl font-extrabold">Settings</h1>
      <p className="mt-2 text-muted-foreground">Edit your profile and privacy.</p>
      {p && <div className="mt-8 max-w-2xl rounded-2xl bg-card p-6 shadow-card"><ProfileForm mode="edit" initial={p} onDone={() => {}} /></div>}
      <section className="mt-8 max-w-2xl rounded-2xl border bg-card p-5 shadow-card">
        <h2 className="text-lg font-bold">Blocked students</h2><p className="mt-1 text-sm text-muted-foreground">Blocked students cannot discover you, send messages, or connect. You can unblock them here.</p>
        {blocked.isError && <p role="alert" className="mt-3 text-sm text-destructive">Your block list could not be loaded.</p>}
        {!blocked.isLoading && blocked.data?.length === 0 && <p className="mt-3 text-sm text-muted-foreground">You haven’t blocked anyone.</p>}
        <div className="mt-3 divide-y">{blocked.data?.map((person) => <div key={person.id} className="flex items-center justify-between gap-3 py-3"><div className="min-w-0"><p className="truncate font-medium">{person.full_name}</p><p className="truncate text-xs text-muted-foreground">@{person.username} · {person.college_short_name}</p></div><Button size="sm" variant="outline" disabled={unblock.isPending} onClick={() => unblock.mutate(person.id)}>Unblock</Button></div>)}</div>
      </section>
    </AppShell>
  );
}
