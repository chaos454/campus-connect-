-- College email domains must match an administrator-seeded college row.
-- Do not create campuses automatically from an arbitrary academic-looking domain.
CREATE OR REPLACE FUNCTION public.college_for_email(_email text)
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT c.id FROM public.colleges c
  WHERE (lower(split_part(_email, '@', 2)) = c.domain
     OR lower(split_part(_email, '@', 2)) LIKE '%.' || c.domain)
    AND c.name NOT LIKE '% (auto)'
  ORDER BY length(c.domain) DESC LIMIT 1
$$;

REVOKE EXECUTE ON FUNCTION public.college_for_email(text) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.college_for_email(text) TO authenticated;
