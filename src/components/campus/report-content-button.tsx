import { useState } from "react";
import { Flag } from "lucide-react";
import { toast } from "sonner";
import { Button } from "@/components/ui/button";
import { Textarea } from "@/components/ui/textarea";
import { supabase } from "@/integrations/supabase/client";

export function ReportContentButton({ kind, id, compact = false }: { kind: "post" | "comment" | "group" | "event"; id: string; compact?: boolean }) {
  const [open, setOpen] = useState(false);
  const [reason, setReason] = useState("");
  async function send() {
    const { error } = await supabase.rpc("report_community_content", { _kind: kind, _id: id, _reason: reason.trim() });
    if (error) { toast.error(error.message || "Could not send report."); return; }
    toast.success("Report saved for administrator review.");
    setOpen(false);
    setReason("");
  }
  return open ? (
    <div className="min-w-56 rounded-xl border bg-background p-3">
      <label htmlFor={`report-${kind}-${id}`} className="text-xs font-medium">Reason for report</label>
      <Textarea id={`report-${kind}-${id}`} value={reason} onChange={(e) => setReason(e.target.value)} maxLength={500} rows={3} className="mt-2" placeholder="Describe the concern (3–500 characters)." />
      <div className="mt-2 flex justify-end gap-2"><Button size="sm" variant="ghost" onClick={() => setOpen(false)}>Cancel</Button><Button size="sm" variant="destructive" disabled={reason.trim().length < 3} onClick={() => void send()}>Send report</Button></div>
    </div>
  ) : (
    <Button type="button" size="sm" variant="ghost" onClick={() => setOpen(true)} aria-label="Report this content">
      <Flag className="size-4" />{compact ? <span className="sr-only">Report</span> : <span>Report</span>}
    </Button>
  );
}
