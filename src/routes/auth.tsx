import { useEffect, useState } from "react";
import { createFileRoute, Link, useNavigate } from "@tanstack/react-router";
import { z } from "zod";
import { toast } from "sonner";
import { CheckCircle2, MailCheck, AlertCircle } from "lucide-react";
import { supabase } from "@/integrations/supabase/client";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Logo } from "@/components/campus/bits";
import { findCollege } from "@/lib/campus";
import { ThemeToggle } from "@/components/campus/theme-toggle";

export const Route = createFileRoute("/auth")({
  validateSearch: z.object({ mode: z.enum(["signin", "signup", "reset"]).optional() }),
  head: () => ({
    meta: [
      { title: "Sign in — Campus" },
      { name: "description", content: "Sign in or join Campus with your college email." },
      { property: "og:title", content: "Sign in — Campus" },
      { property: "og:description", content: "Sign in or join Campus with your college email." },
    ],
  }),
  component: AuthPage,
});

function AuthPage() {
  const { mode: initial } = Route.useSearch();
  const [mode, setMode] = useState<"signin" | "signup" | "reset">(initial ?? "signin");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [busy, setBusy] = useState(false);
  const [sent, setSent] = useState(false);
  const [resetSent, setResetSent] = useState(false);
  const [collegeLookup, setCollegeLookup] = useState<{ domain: string; result: { id?: string; name: string } | null } | null>(null);
  const emailLooksValid = email.includes("@") && Boolean(email.split("@")[1]?.includes("."));
  const emailDomain = emailLooksValid ? email.split("@")[1]?.trim().toLowerCase() : "";
  const college = !emailDomain ? undefined : collegeLookup?.domain === emailDomain ? collegeLookup.result : undefined;
  const navigate = useNavigate();

  useEffect(() => {
    let active = true;
    supabase.auth.getSession().then(({ data }) => {
      if (active && data.session?.user && mode !== "reset") navigate({ to: "/home", replace: true });
    });
    const { data } = supabase.auth.onAuthStateChange((event) => {
      if (event === "PASSWORD_RECOVERY") setMode("reset");
    });
    return () => { active = false; data.subscription.unsubscribe(); };
  }, [mode, navigate]);

  useEffect(() => {
    if (!emailDomain) return;
    let current = true;
    if (collegeLookup?.domain === emailDomain) return;
    const t = setTimeout(() => findCollege(`lookup@${emailDomain}`).then((value) => { if (current) setCollegeLookup({ domain: emailDomain, result: value }); }), 300);
    return () => { current = false; clearTimeout(t); };
  }, [emailDomain, collegeLookup?.domain]);

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    setBusy(true);
    try {
      if (mode === "reset") {
        if (password.length < 8) { toast.error("Password must be at least 8 characters."); return; }
        const { error } = await supabase.auth.updateUser({ password });
        if (error) throw error;
        toast.success("Password updated. You're signed in.");
        navigate({ to: "/home", replace: true });
        return;
      }
      if (mode === "signup") {
        if (!college) { toast.error("Please use your official college email."); return; }
        if (!college.id) { toast.error("Campus verification is not ready. Please ask the campus administrator to finish the Supabase database setup."); return; }
        if (password.length < 8) { toast.error("Password must be at least 8 characters."); return; }
        const { error } = await supabase.auth.signUp({
          email: email.trim().toLowerCase(),
          password,
          options: { emailRedirectTo: `${window.location.origin}/home` },
        });
        if (error) throw error;
        setSent(true);
      } else {
        const { error } = await supabase.auth.signInWithPassword({ email: email.trim().toLowerCase(), password });
        if (error) throw error;
        navigate({ to: "/home" });
      }
    } catch (err) {
      toast.error(err instanceof Error ? err.message : "Something went wrong");
    } finally {
      setBusy(false);
    }
  }

  async function requestPasswordReset() {
    if (!emailLooksValid) { toast.error("Enter your college email first."); return; }
    setBusy(true);
    try {
      const { error } = await supabase.auth.resetPasswordForEmail(email.trim().toLowerCase(), {
        redirectTo: `${window.location.origin}/auth?mode=reset`,
      });
      if (error) throw error;
      setResetSent(true);
      toast.success("Password reset instructions sent.");
    } catch (err) {
      toast.error(err instanceof Error ? err.message : "Could not send password reset instructions.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="relative grid min-h-screen md:grid-cols-2">
      <div className="absolute right-4 top-4 z-10 md:right-6 md:top-6"><ThemeToggle /></div>
      <div className="hidden flex-col justify-between bg-ink p-10 text-ink-foreground md:flex">
        <Link to="/"><Logo /></Link>
        <div>
          <h2 className="text-4xl font-extrabold leading-tight">Find your people<br />on campus.</h2>
          <p className="mt-4 max-w-sm opacity-70">Only verified students from your college can see you. Free and ad-free, always.</p>
        </div>
        <span className="font-mono text-xs opacity-50">VERIFIED · PRIVATE · AD-FREE</span>
      </div>

      <div className="flex items-center justify-center px-6 py-12">
        <div className="w-full max-w-sm animate-rise">
          <Link to="/" className="md:hidden"><Logo /></Link>
          {sent || resetSent ? (
            <div className="text-center">
              <MailCheck className="mx-auto size-10 text-primary" />
              <h1 className="mt-4 text-2xl font-bold">Check your college inbox</h1>
              <p className="mt-2 text-sm text-muted-foreground">{resetSent ? "If an account exists for " : "We sent a verification link to "}<b>{email}</b>{resetSent ? ". Follow the instructions to reset your password." : ". Click it to unlock your campus."}</p>
            </div>
          ) : (
            <>
              <h1 className="mt-6 text-3xl font-extrabold md:mt-0">{mode === "signup" ? "Join your campus" : mode === "reset" ? "Choose a new password" : "Welcome back"}</h1>
              <p className="mt-1 text-sm text-muted-foreground">
                {mode === "signup" ? "Use your official college email to get verified." : mode === "reset" ? "Set a new password for your account." : "Sign in with your college email."}
              </p>
              <form onSubmit={submit} className="mt-8 space-y-4">
                {mode !== "reset" && <div className="space-y-1.5">
                  <Label htmlFor="email">College email</Label>
                  <Input id="email" type="email" required placeholder="you@college.edu" value={email} onChange={(e) => setEmail(e.target.value)} autoComplete="email" />
                  {mode === "signup" && college !== undefined && (
                    college ? (
                      <p className={`flex items-center gap-1.5 text-xs font-medium ${college.id ? "text-primary" : "text-amber-600"}`}><CheckCircle2 className="size-3.5" /> {college.name}{!college.id && " · database setup needed"}</p>
                    ) : (
                      <p className="flex items-center gap-1.5 text-xs text-destructive"><AlertCircle className="size-3.5" /> This college isn't on Campus yet.</p>
                    )
                  )}
                </div>}
                <div className="space-y-1.5">
                  <Label htmlFor="pw">Password</Label>
                  <Input id="pw" type="password" required minLength={mode !== "signin" ? 8 : 1} value={password} onChange={(e) => setPassword(e.target.value)} autoComplete={mode === "reset" ? "new-password" : mode === "signup" ? "new-password" : "current-password"} />
                </div>
                <Button type="submit" className="w-full" size="lg" disabled={busy}>
                  {busy ? "Please wait…" : mode === "signup" ? "Create account" : mode === "reset" ? "Update password" : "Sign in"}
                </Button>
              </form>
              {mode === "signin" && <button type="button" className="mt-4 text-sm font-medium text-primary hover:underline disabled:opacity-50" onClick={requestPasswordReset} disabled={busy}>Forgot password?</button>}
              <p className="mt-6 text-center text-sm text-muted-foreground">
                {mode === "signup" ? "Already on Campus?" : mode === "reset" ? "Remember your password?" : "New here?"}{" "}
                <button type="button" className="font-semibold text-primary" onClick={() => { setMode(mode === "signup" ? "signin" : "signup"); setPassword(""); setResetSent(false); }}>
                  {mode === "signup" ? "Sign in" : mode === "reset" ? "Sign in" : "Join your campus"}
                </button>
              </p>
            </>
          )}
        </div>
      </div>
    </div>
  );
}
