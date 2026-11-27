import { useEffect, useState } from "react";
import { createFileRoute, Link } from "@tanstack/react-router";
import { useQuery } from "@tanstack/react-query";
import { Building2, Search, Users } from "lucide-react";
import { AppShell } from "@/components/campus/app-shell";
import { Avatar, Chip } from "@/components/campus/bits";
import { StudentSafetyActions } from "@/components/campus/student-safety-actions";
import { ConnectButton } from "@/components/campus/connect-button";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { INTERESTS, exploreStudentsQuery, yearLabel, type Student } from "@/lib/campus";
import { supabase } from "@/integrations/supabase/client";

export const Route = createFileRoute("/_authenticated/explore-colleges")({
  head: () => ({ meta: [{ title: "Explore Colleges — Campus Sync" }, { name: "description", content: "Meet students across Campus Connect colleges." }] }),
  component: ExploreColleges,
});

function ExploreColleges() {
  const [search, setSearch] = useState("");
  const [debounced, setDebounced] = useState("");
  const [college, setCollege] = useState("");
  const [branch, setBranch] = useState("");
  const [year, setYear] = useState("");
  const [interest, setInterest] = useState("");
  const [offset, setOffset] = useState(0);
  useEffect(() => { const t = setTimeout(() => { setDebounced(search.trim()); setOffset(0); }, 250); return () => clearTimeout(t); }, [search]);
  const filters = { search: debounced, college, branch, year, interest, offset };
  const students = useQuery(exploreStudentsQuery(filters));
  const colleges = useQuery({
    queryKey: ["college-directory"],
    queryFn: async () => {
      const { data, error } = await supabase.from("colleges").select("id,name,short_name,city").order("name");
      if (error) throw error;
      return data ?? [];
    },
  });
  const items = students.data ?? [];

  function resetFilter(setter: (value: string) => void, value: string) { setter(value); setOffset(0); }

  return (
    <AppShell>
      <div className="mx-auto max-w-5xl">
        <div className="flex items-start gap-3">
          <div className="rounded-2xl bg-primary/10 p-3 text-primary"><Building2 className="size-6" /></div>
          <div><h1 className="text-3xl font-extrabold">Explore Colleges</h1><p className="mt-1 text-muted-foreground">Find collaborators and friends across verified campuses.</p></div>
        </div>
        <div className="mt-6 grid gap-3 rounded-2xl border bg-card p-4 sm:grid-cols-2 lg:grid-cols-5">
          <div className="relative sm:col-span-2 lg:col-span-2"><Search className="absolute left-3 top-1/2 size-4 -translate-y-1/2 text-muted-foreground" /><Input className="pl-9" value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Search name or username" aria-label="Search students" /></div>
          <select aria-label="Filter by college" value={college} onChange={(e) => resetFilter(setCollege, e.target.value)} className="min-w-0 rounded-xl border bg-background px-3 py-2 text-sm">
            <option value="">All colleges</option>{(colleges.data ?? []).map((c) => <option key={c.id} value={c.id}>{c.short_name}</option>)}
          </select>
          <Input value={branch} onChange={(e) => resetFilter(setBranch, e.target.value)} placeholder="Branch or course" aria-label="Filter by branch or course" />
          <select aria-label="Filter by year" value={year} onChange={(e) => resetFilter(setYear, e.target.value)} className="rounded-xl border bg-background px-3 py-2 text-sm">
            <option value="">All years</option>{[1,2,3,4,5,6].map((y) => <option key={y} value={y}>{yearLabel(y)}</option>)}
          </select>
          <select aria-label="Filter by interest or skill" value={interest} onChange={(e) => resetFilter(setInterest, e.target.value)} className="rounded-xl border bg-background px-3 py-2 text-sm sm:col-span-2 lg:col-span-2">
            <option value="">All interests and skills</option>{INTERESTS.map((i) => <option key={i}>{i}</option>)}
          </select>
        </div>

        {students.isError && <div role="alert" className="mt-6 rounded-xl border border-destructive/40 bg-destructive/5 p-4 text-sm">We couldn't load students. {(students.error as Error).message}</div>}
        {colleges.isError && <p role="alert" className="mt-3 text-sm text-destructive">College filters could not be loaded.</p>}
        {students.isLoading && <div className="mt-6 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">{[0,1,2].map((x) => <div key={x} className="h-56 animate-pulse rounded-2xl bg-muted" />)}</div>}
        {!students.isLoading && items.length === 0 && !students.isError && <div className="mt-8 rounded-2xl border bg-card p-8 text-center"><Users className="mx-auto size-8 text-muted-foreground" /><h2 className="mt-3 text-lg font-semibold">No students match yet</h2><p className="mt-1 text-sm text-muted-foreground">Students appear here after they opt into all-college discovery in Settings.</p><Button className="mt-4" variant="outline" onClick={() => { setSearch(""); setCollege(""); setBranch(""); setYear(""); setInterest(""); setOffset(0); }}>Clear filters</Button></div>}

        <div className="mt-6 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          {items.map((student) => <ExploreCard key={student.id} student={student} />)}
        </div>
        <div className="mt-6 flex justify-center gap-3">
          <Button variant="outline" disabled={offset === 0 || students.isFetching} onClick={() => setOffset(Math.max(0, offset - 24))}>Previous</Button>
          <Button variant="outline" disabled={items.length < 24 || students.isFetching} onClick={() => setOffset(offset + 24)}>More students</Button>
        </div>
      </div>
    </AppShell>
  );
}

function ExploreCard({ student }: { student: Student }) {
  return (
    <article className="flex min-w-0 flex-col rounded-2xl border bg-card p-5 shadow-card">
      <div className="flex min-w-0 items-center gap-3">
        <Avatar name={student.full_name} src={student.avatar_url} />
        <div className="min-w-0 flex-1"><h2 className="truncate font-semibold">{student.full_name}</h2><p className="truncate text-xs text-muted-foreground">@{student.username} · {student.college_short_name}</p></div>
      </div>
      <div className="mt-3 rounded-lg bg-secondary/70 px-3 py-2 text-xs font-medium">{student.college_name}</div>
      <p className="mt-3 text-sm text-muted-foreground">{[student.branch, yearLabel(student.year)].filter(Boolean).join(" · ") || "Student"}</p>
      {student.bio && <p className="mt-2 line-clamp-3 text-sm">{student.bio}</p>}
      <div className="mt-3 flex flex-wrap gap-1.5">{[...(student.interests ?? []), ...(student.skills ?? [])].slice(0, 5).map((tag) => <Chip key={tag}>{tag}</Chip>)}</div>
      <div className="mt-auto flex flex-wrap items-center gap-2 pt-4">
        <ConnectButton s={student} />
        <Button asChild size="sm" variant="outline"><Link to="/u/$username" params={{ username: student.username }}>View profile</Link></Button>
        <StudentSafetyActions userId={student.id} name={student.full_name} compact />
      </div>
    </article>
  );
}
