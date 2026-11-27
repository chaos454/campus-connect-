import { createFileRoute } from "@tanstack/react-router";
import { useQuery } from "@tanstack/react-query";
import { useEffect, useState } from "react";
import { Search, SlidersHorizontal } from "lucide-react";
import { AppShell } from "@/components/campus/app-shell";
import { StudentCard } from "@/components/campus/bits";
import { Input } from "@/components/ui/input";
import { studentsQuery } from "@/lib/campus";

export const Route = createFileRoute("/_authenticated/discover")({
  head: () => ({ meta: [{ title: "Discover — Campus Sync" }] }),
  component: Discover,
});

function Discover() {
  const [q, setQ] = useState("");
  const [debounced, setDebounced] = useState("");
  const [year, setYear] = useState("");
  const [branch, setBranch] = useState("");
  useEffect(() => { const t = setTimeout(() => setDebounced(q.trim()), 300); return () => clearTimeout(t); }, [q]);
  const { data, isLoading, isError, error } = useQuery(studentsQuery(debounced));
  const branches = [...new Set((data ?? []).map((s) => s.branch).filter((x): x is string => Boolean(x)))].sort();
  const students = (data ?? []).filter((s) => (!year || String(s.year) === year) && (!branch || s.branch === branch));
  return (
    <AppShell>
      <h1 className="text-3xl font-extrabold">Discover</h1>
      <p className="mt-2 text-muted-foreground">Students at your college, best matches first.</p>
      <div className="mt-6 flex flex-wrap gap-3">
        <div className="relative min-w-60 flex-1 sm:max-w-md">
          <Search className="absolute left-3 top-1/2 size-4 -translate-y-1/2 text-muted-foreground" />
          <Input className="pl-9" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search name, branch or interest" />
        </div>
        <label className="flex items-center gap-2 rounded-xl border bg-card px-3 text-sm"><SlidersHorizontal className="size-4 text-muted-foreground" /><span className="sr-only">Filter by year</span><select aria-label="Filter by year" value={year} onChange={(e) => setYear(e.target.value)} className="bg-transparent py-2 outline-none"><option value="">All years</option>{[1, 2, 3, 4, 5, 6].map((y) => <option key={y} value={y}>{y}{y === 1 ? "st" : y === 2 ? "nd" : y === 3 ? "rd" : "th"} year</option>)}</select></label>
        <label className="rounded-xl border bg-card px-3 text-sm"><span className="sr-only">Filter by branch</span><select aria-label="Filter by branch" value={branch} onChange={(e) => setBranch(e.target.value)} className="bg-transparent py-2 outline-none"><option value="">All branches</option>{branches.map((b) => <option key={b}>{b}</option>)}</select></label>
      </div>
      <div className="mt-6 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
        {isLoading && [0, 1, 2].map((i) => <div key={i} className="h-48 animate-pulse rounded-2xl bg-muted" />)}
        {students.map((s) => <StudentCard key={s.id} s={s} />)}
      </div>
      {isError && <p role="alert" className="mt-8 rounded-xl border border-destructive/40 bg-destructive/5 p-4 text-sm">We couldn't load classmates. {(error as Error).message}</p>}
      {data && students.length === 0 && <p className="mt-10 text-center text-muted-foreground">{data.length === 0 ? "No students found yet. Invite your friends!" : "No classmates match those filters. Try another year or branch."}</p>}
    </AppShell>
  );
}
