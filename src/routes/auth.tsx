
import { useEffect, useState } from "react";
import { createFileRoute, Link, useNavigate } from "@tanstack/react-router";
import { z } from "zod";
import { toast } from "sonner";
import { CheckCircle2, MailCheck, AlertCircle, ArrowLeft } from "lucide-react";
import { supabase } from "@/integrations/supabase/client";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Logo } from "@/components/campus/bits";
import { findCollege } from "@/lib/campus";
import { ThemeToggle } from "@/components/campus/theme-toggle";

export const Route = createFileRoute("/auth")({
  validateSearch: z.object({
    mode: z.enum(["signin", "signup", "reset"]).optional(),
  }),
  head: () => ({
    meta: [
      { title: "Sign in — Campus Sync" },
      {
        name: "description",
        content: "Sign in or join Campus with your college email.",
      },
      { property: "og:title", content: "Sign in — Campus" },
      {
        property: "og:description",
        content: "Sign in or join Campus with your college email.",
      },
    ],
  }),
  component: AuthPage,
});

function AuthPage() {
  const { mode: initial } = Route.useSearch();

  const [mode, setMode] = useState<"signin" | "signup" | "reset">(
    initial ?? "signin"
  );

  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [otp, setOtp] = useState("");

  const [busy, setBusy] = useState(false);
  const [sent, setSent] = useState(false);
  const [resetSent, setResetSent] = useState(false);

  const [collegeLookup, setCollegeLookup] = useState<{
    domain: string;
    result: { id?: string; name: string } | null;
  } | null>(null);

  const emailLooksValid =
    email.includes("@") && Boolean(email.split("@")[1]?.includes("."));

  const emailDomain = emailLooksValid
    ? email.split("@")[1]?.trim().toLowerCase()
    : "";

  const college = !emailDomain
    ? undefined
    : collegeLookup?.domain === emailDomain
      ? collegeLookup.result
      : undefined;

  const navigate = useNavigate();

  useEffect(() => {
    let active = true;

    supabase.auth.getSession().then(({ data }) => {
      if (
        active &&
        data.session?.user &&
        mode !== "reset" &&
        !sent
      ) {
        navigate({ to: "/home", replace: true });
      }
    });

    const { data } = supabase.auth.onAuthStateChange((event) => {
      if (event === "PASSWORD_RECOVERY") {
        setMode("reset");
      }
    });

    return () => {
      active = false;
      data.subscription.unsubscribe();
    };
  }, [mode, navigate, sent]);

  useEffect(() => {
    if (!emailDomain) return;

    let current = true;

    if (collegeLookup?.domain === emailDomain) return;

    const t = setTimeout(() => {
      findCollege(`lookup@${emailDomain}`).then((value) => {
        if (current) {
          setCollegeLookup({
            domain: emailDomain,
            result: value,
          });
        }
      });
    }, 300);

    return () => {
      current = false;
      clearTimeout(t);
    };
  }, [emailDomain, collegeLookup?.domain]);

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    setBusy(true);

    try {
      if (mode === "reset") {
        if (password.length < 8) {
          toast.error("Password must be at least 8 characters.");
          return;
        }

        const { error } = await supabase.auth.updateUser({
          password,
        });

        if (error) throw error;

        toast.success("Password updated. You're signed in.");

        navigate({ to: "/home", replace: true });
        return;
      }

      if (mode === "signup") {
        if (!college) {
          toast.error("Please use your official college email.");
          return;
        }

        if (!college.id) {
          toast.error(
            "Campus verification is not ready. Please ask the campus administrator to finish the Supabase database setup."
          );
          return;
        }

        if (password.length < 8) {
          toast.error("Password must be at least 8 characters.");
          return;
        }

        const { error } = await supabase.auth.signUp({
          email: email.trim().toLowerCase(),
          password,
          options: {
            emailRedirectTo: `${window.location.origin}/home`,
          },
        });

        if (error) throw error;

        setOtp("");
        setSent(true);

        toast.success("Verification code sent to your college email.");
      } else {
        const { error } = await supabase.auth.signInWithPassword({
          email: email.trim().toLowerCase(),
          password,
        });

        if (error) throw error;

        navigate({ to: "/home" });
      }
    } catch (err) {
      toast.error(
        err instanceof Error ? err.message : "Something went wrong"
      );
    } finally {
      setBusy(false);
    }
  }

  async function verifyEmail() {
    if (!/^\d{6}$/.test(otp)) {
      toast.error("Enter the complete 6-digit verification code.");
      return;
    }

    setBusy(true);

    try {
      const { error } = await supabase.auth.verifyOtp({
        email: email.trim().toLowerCase(),
        token: otp.trim(),
        type: "signup",
      });

      if (error) throw error;

      toast.success("Email verified successfully!");

      navigate({ to: "/home", replace: true });
    } catch (err) {
      toast.error(
        err instanceof Error
          ? err.message
          : "Invalid or expired verification code."
      );
    } finally {
      setBusy(false);
    }
  }

  async function resendOtp() {
    setBusy(true);

    try {
      const { error } = await supabase.auth.resend({
        type: "signup",
        email: email.trim().toLowerCase(),
      });

      if (error) throw error;

      setOtp("");

      toast.success("A new verification code has been sent.");
    } catch (err) {
      toast.error(
        err instanceof Error
          ? err.message
          : "Could not resend verification code."
      );
    } finally {
      setBusy(false);
    }
  }

  async function requestPasswordReset() {
    if (!emailLooksValid) {
      toast.error("Enter your college email first.");
      return;
    }

    setBusy(true);

    try {
      const { error } = await supabase.auth.resetPasswordForEmail(
        email.trim().toLowerCase(),
        {
          redirectTo: `${window.location.origin}/auth?mode=reset`,
        }
      );

      if (error) throw error;

      setResetSent(true);

      toast.success("Password reset instructions sent.");
    } catch (err) {
      toast.error(
        err instanceof Error
          ? err.message
          : "Could not send password reset instructions."
      );
    } finally {
      setBusy(false);
    }
  }

  function changeMode(nextMode: "signin" | "signup" | "reset") {
    setMode(nextMode);
    setSent(false);
    setResetSent(false);
    setOtp("");
    setPassword("");
  }

  return (
    <div className="relative grid min-h-screen bg-background md:grid-cols-[.9fr_1.1fr]">
      <div className="absolute right-4 top-4 z-10 md:right-6 md:top-6">
        <ThemeToggle />
      </div>

      <div className="relative hidden min-h-screen flex-col justify-between overflow-hidden border-r border-border bg-secondary/45 p-10 text-foreground md:flex lg:p-16">
        <div className="absolute -right-36 top-[18%] size-[28rem] rounded-full border border-primary/[0.08]" />
        <div className="absolute -right-16 top-[29%] size-[20rem] rounded-full border border-primary/[0.06]" />
        <Link to="/">
          <Logo />
        </Link>

        <div className="relative max-w-xl">
          <p className="text-[10px] uppercase tracking-[0.2em] text-muted-foreground">Your campus, connected</p>
          <h2 className="display-serif mt-6 text-6xl leading-[.98] lg:text-7xl">
            Find your people<br />on campus.
          </h2>

          <p className="mt-6 max-w-sm text-sm leading-7 text-muted-foreground">
            Join a student network for finding classmates, communities and people to build with.
          </p>
        </div>

        <span className="font-mono text-[10px] tracking-[0.14em] text-muted-foreground">
          VERIFIED · CAMPUS · COMMUNITY
        </span>
      </div>

      <div className="flex min-h-screen items-center justify-center px-5 py-16 sm:px-10">
        <div className="w-full max-w-[400px] animate-rise">
          <Link to="/" className="mb-12 inline-flex md:hidden">
            <Logo />
          </Link>

          {sent ? (
            <div className="space-y-5">
              <button
                type="button"
                onClick={() => {
                  setSent(false);
                  setOtp("");
                }}
                className="flex items-center gap-2 text-sm text-muted-foreground hover:text-primary"
              >
                <ArrowLeft className="size-4" />
                Back
              </button>

              <div className="text-center">
                <MailCheck className="mx-auto size-10 text-primary" />

                <h1 className="mt-4 text-2xl font-bold">
                  Verify your email
                </h1>

                <p className="mt-2 text-sm text-muted-foreground">
                  Enter the 6-digit verification code sent to{" "}
                  <b>{email}</b>.
                </p>
              </div>

              <div className="space-y-2">
                <Label htmlFor="otp">Verification code</Label>

                <Input
                  id="otp"
                  type="text"
                  inputMode="numeric"
                  autoComplete="one-time-code"
                  placeholder="123456"
                  maxLength={6}
                  value={otp}
                  onChange={(e) =>
                    setOtp(e.target.value.replace(/\D/g, "").slice(0, 6))
                  }
                  className="text-center text-2xl tracking-[0.5em]"
                />
              </div>

              <Button
                className="w-full"
                size="lg"
                onClick={verifyEmail}
                disabled={busy || otp.length !== 6}
              >
                {busy ? "Verifying…" : "Verify email"}
              </Button>

              <p className="text-center text-sm text-muted-foreground">
                Didn't receive your code?
              </p>

              <Button
                type="button"
                variant="outline"
                className="w-full"
                onClick={resendOtp}
                disabled={busy}
              >
                Resend verification code
              </Button>
            </div>
          ) : resetSent ? (
            <div className="text-center">
              <MailCheck className="mx-auto size-10 text-primary" />

              <h1 className="mt-4 text-2xl font-bold">
                Check your college inbox
              </h1>

              <p className="mt-2 text-sm text-muted-foreground">
                If an account exists for <b>{email}</b>, follow the
                password-reset instructions in your email.
              </p>
            </div>
          ) : (
            <>
              <p className="mb-4 text-[10px] uppercase tracking-[0.2em] text-muted-foreground">Campus Sync · Student network</p>
              <h1 className="text-3xl font-semibold tracking-tight md:mt-0">
                {mode === "signup"
                  ? "Join your campus"
                  : mode === "reset"
                    ? "Choose a new password"
                    : "Welcome back"}
              </h1>

              <p className="mt-1 text-sm text-muted-foreground">
                {mode === "signup"
                  ? "Use your official college email to get verified."
                  : mode === "reset"
                    ? "Set a new password for your account."
                    : "Sign in with your college email."}
              </p>

              <form onSubmit={submit} className="mt-8 space-y-4">
                {mode !== "reset" && (
                  <div className="space-y-1.5">
                    <Label htmlFor="email">College email</Label>

                    <Input
                      id="email"
                      type="email"
                      required
                      placeholder="you@college.edu"
                      value={email}
                      onChange={(e) => setEmail(e.target.value)}
                      autoComplete="email"
                    />

                    {mode === "signup" && college !== undefined && (
                      college ? (
                        <p
                          className={`flex items-center gap-1.5 text-xs font-medium ${
                            college.id
                              ? "text-primary"
                              : "text-amber-600"
                          }`}
                        >
                          <CheckCircle2 className="size-3.5" />
                          {college.name}
                          {!college.id && " · database setup needed"}
                        </p>
                      ) : (
                        <p className="flex items-center gap-1.5 text-xs text-destructive">
                          <AlertCircle className="size-3.5" />
                          This college isn't on Campus yet.
                        </p>
                      )
                    )}
                  </div>
                )}

                <div className="space-y-1.5">
                  <Label htmlFor="pw">Password</Label>

                  <Input
                    id="pw"
                    type="password"
                    required
                    minLength={mode !== "signin" ? 8 : 1}
                    value={password}
                    onChange={(e) => setPassword(e.target.value)}
                    autoComplete={
                      mode === "reset"
                        ? "new-password"
                        : mode === "signup"
                          ? "new-password"
                          : "current-password"
                    }
                  />
                </div>

                <Button
                  type="submit"
                  className="w-full"
                  size="lg"
                  disabled={busy}
                >
                  {busy
                    ? "Please wait…"
                    : mode === "signup"
                      ? "Create account"
                      : mode === "reset"
                        ? "Update password"
                        : "Sign in"}
                </Button>
              </form>

              {mode === "signin" && (
                <button
                  type="button"
                  className="mt-4 text-sm font-medium text-primary hover:underline disabled:opacity-50"
                  onClick={requestPasswordReset}
                  disabled={busy}
                >
                  Forgot password?
                </button>
              )}

              <p className="mt-6 text-center text-sm text-muted-foreground">
                {mode === "signup"
                  ? "Already on Campus?"
                  : mode === "reset"
                    ? "Remember your password?"
                    : "New here?"}{" "}
                <button
                  type="button"
                  className="font-semibold text-primary"
                  onClick={() =>
                    changeMode(
                      mode === "signup" ? "signin" : "signup"
                    )
                  }
                >
                  {mode === "signup"
                    ? "Sign in"
                    : mode === "reset"
                      ? "Sign in"
                      : "Join your campus"}
                </button>
              </p>
            </>
          )}
        </div>
      </div>
    </div>
  );
}
