import { SunMoon } from "lucide-react";

/** The initial theme is applied by the small head script in the document shell. */
export function ThemeToggle({ className = "" }: { className?: string }) {
  function toggleTheme() {
    const root = document.documentElement;
    const isDark = !root.classList.contains("dark");
    root.classList.toggle("dark", isDark);
    root.style.colorScheme = isDark ? "dark" : "light";
    try {
      localStorage.setItem("campus-theme-v2", isDark ? "dark" : "light");
    } catch {
      // Theme still works for the current tab when storage is unavailable.
    }
  }

  return (
    <button
      type="button"
      onClick={toggleTheme}
      aria-label="Toggle light or dark theme"
      title="Toggle light or dark theme"
      className={`inline-flex size-10 items-center justify-center rounded-lg border bg-background text-foreground transition-colors hover:bg-accent focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 ${className}`}
    >
      <SunMoon aria-hidden="true" className="size-4" />
    </button>
  );
}
