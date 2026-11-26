import { useState } from "react";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { Flag, UserRoundX } from "lucide-react";
import { toast } from "sonner";
import { Button } from "@/components/ui/button";
import { Textarea } from "@/components/ui/textarea";
import { supabase } from "@/integrations/supabase/client";

export function StudentSafetyActions({ userId, name, compact = false, onBlocked }: { userId: string; name: string; compact?: boolean; onBlocked?: () => void }) {
  const qc = useQueryClient();
  const [reporting, setReporting] = useState(false);
  const [reason, setReason] = useState("");
  const block = useMutation({
    mutationFn: async () => {
      const { error } = await supabase.rpc("block_student", { _other: userId });
      if (error) throw error;
    },
    onSuccess: () => { toast.success(`${name} was blocked.`); onBlocked?.(); void qc.invalidateQueries(); },
    onError: () => toast.error("Could not block this student. Try again."),
  });
  const report = useMutation({
    mutationFn: async () => {
      const { error } = await supabase.rpc("report_student", { _other: userId, _reason: reason.trim() });
      if (error) throw error;
    },
    onSuccess: () => { toast.success("Report sent for administrator review."); setReason(""); setReporting(false); },
    onError: () => toast.error("Could not send the report. Try again."),
  });

  return (
    <div className="flex flex-wrap items-center gap-2">
      <Button type="button" size={compact ? "sm" : "default"} variant="ghost" onClick={() => {
        if (window.confirm(`Block ${name}? This removes your connection and prevents future discovery and messages.`)) block.mutate();
      }} disabled={block.isPending} aria-label={`Block ${name}`}>
        <UserRoundX className="size-4" /> <span className={compact ? "sr-only sm:not-sr-only" : ""}>Block</span>
      </Button>
      {!reporting ? (
        <Button type="button" size={compact ? "sm" : "default"} variant="ghost" onClick={() => setReporting(true)} aria-label={`Report ${name}`}>
          <Flag className="size-4" /> <span className={compact ? "sr-only sm:not-sr-only" : ""}>Report</span>
        </Button>
      ) : (
        <div className="w-full space-y-2 rounded-xl border bg-background p-3">
          <label className="block text-sm font-medium" htmlFor={`report-${userId}`}>Why are you reporting {name}?</label>
          <Textarea id={`report-${userId}`} value={reason} onChange={(e) => setReason(e.target.value)} maxLength={500} rows={3} placeholder="Describe the concern (3–500 characters)." />
          <div className="flex justify-end gap-2">
            <Button type="button" size="sm" variant="ghost" onClick={() => { setReporting(false); setReason(""); }}>Cancel</Button>
            <Button type="button" size="sm" variant="destructive" disabled={reason.trim().length < 3 || report.isPending} onClick={() => report.mutate()}>Send report</Button>
          </div>
        </div>
      )}
    </div>
  );
}
