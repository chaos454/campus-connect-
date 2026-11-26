-- Reassert the authenticated RPC grants and refresh PostgREST after 0007.
DO $$
BEGIN
  IF to_regprocedure('public.random_connect_match(text[])') IS NULL
     OR to_regprocedure('public.random_connect_resume()') IS NULL
     OR to_regprocedure('public.random_connect_end(uuid,boolean)') IS NULL
     OR to_regprocedure('public.random_connect_leave()') IS NULL
     OR to_regprocedure('public.random_connect_report(uuid,text)') IS NULL THEN
    RAISE EXCEPTION 'Random Connect functions are missing; apply 0007_intercollege_network.sql first.';
  END IF;
END
$$;

REVOKE EXECUTE ON FUNCTION public.random_connect_match(text[]), public.random_connect_resume(),
  public.random_connect_end(uuid,boolean), public.random_connect_leave(), public.random_connect_report(uuid,text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.random_connect_match(text[]), public.random_connect_resume(),
  public.random_connect_end(uuid,boolean), public.random_connect_leave(), public.random_connect_report(uuid,text)
  TO authenticated;

NOTIFY pgrst, 'reload schema';
