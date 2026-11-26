-- Opt-in inter-college discovery and safe Random Connect. All changes are additive.

ALTER TABLE public.profiles
  ADD COLUMN discovery_scope text NOT NULL DEFAULT 'college'
    CHECK (discovery_scope IN ('college', 'all', 'hidden')),
  ADD COLUMN avatar_url text,
  ADD COLUMN skills text[] NOT NULL DEFAULT '{}';
UPDATE public.profiles SET discovery_scope = CASE WHEN discoverable THEN 'college' ELSE 'hidden' END;

INSERT INTO storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
VALUES ('campus-avatars', 'campus-avatars', true, 1572864, ARRAY['image/jpeg','image/png','image/webp'])
ON CONFLICT (id) DO NOTHING;
DROP POLICY IF EXISTS "Students upload their own campus avatar" ON storage.objects;
DROP POLICY IF EXISTS "Students replace their own campus avatar" ON storage.objects;
DROP POLICY IF EXISTS "Students delete their own campus avatar" ON storage.objects;
CREATE POLICY "Students upload their own campus avatar" ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'campus-avatars' AND (storage.foldername(name))[1] = auth.uid()::text);
CREATE POLICY "Students replace their own campus avatar" ON storage.objects FOR UPDATE TO authenticated
  USING (bucket_id = 'campus-avatars' AND (storage.foldername(name))[1] = auth.uid()::text)
  WITH CHECK (bucket_id = 'campus-avatars' AND (storage.foldername(name))[1] = auth.uid()::text);
CREATE POLICY "Students delete their own campus avatar" ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id = 'campus-avatars' AND (storage.foldername(name))[1] = auth.uid()::text);

INSERT INTO storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
VALUES ('campus-post-images', 'campus-post-images', true, 3145728, ARRAY['image/jpeg','image/png','image/webp'])
ON CONFLICT (id) DO NOTHING;
DROP POLICY IF EXISTS "Students upload their own post images" ON storage.objects;
DROP POLICY IF EXISTS "Students replace their own post images" ON storage.objects;
DROP POLICY IF EXISTS "Students delete their own post images" ON storage.objects;
CREATE POLICY "Students upload their own post images" ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'campus-post-images' AND (storage.foldername(name))[1] = auth.uid()::text);
CREATE POLICY "Students replace their own post images" ON storage.objects FOR UPDATE TO authenticated
  USING (bucket_id = 'campus-post-images' AND (storage.foldername(name))[1] = auth.uid()::text)
  WITH CHECK (bucket_id = 'campus-post-images' AND (storage.foldername(name))[1] = auth.uid()::text);
CREATE POLICY "Students delete their own post images" ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id = 'campus-post-images' AND (storage.foldername(name))[1] = auth.uid()::text);

-- The old boolean remains for compatibility with older app clients.
CREATE OR REPLACE FUNCTION public.can_discover_profile(_profile uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT auth.uid() IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.profiles target
    WHERE target.id = _profile AND target.id <> auth.uid()
      AND target.discoverable AND target.discovery_scope <> 'hidden'
      AND (target.college_id = public.my_college() OR target.discovery_scope = 'all')
      AND NOT EXISTS (
        SELECT 1 FROM public.user_blocks b
        WHERE (b.blocker_id = auth.uid() AND b.blocked_id = target.id)
           OR (b.blocker_id = target.id AND b.blocked_id = auth.uid())
      )
  )
$$;

CREATE OR REPLACE FUNCTION public.campus_students(_search text DEFAULT NULL, _limit int DEFAULT 60)
RETURNS TABLE (id uuid, full_name text, username text, branch text, year smallint, bio text,
  interests text[], looking_for text[], relationship_status text, connection_status text, is_requester boolean, shared int)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  WITH me AS (SELECT COALESCE((SELECT interests FROM public.profiles WHERE id = auth.uid()), '{}'::text[]) AS i)
  SELECT p.id, p.full_name, p.username, p.branch, p.year, p.bio, p.interests, p.looking_for,
    CASE WHEN p.show_relationship THEN p.relationship_status END,
    c.status, (c.requester_id = auth.uid()),
    cardinality(ARRAY(SELECT unnest(p.interests) INTERSECT SELECT unnest(me.i)))::int AS shared
  FROM public.profiles p CROSS JOIN me
  LEFT JOIN public.connections c ON
    (c.requester_id = auth.uid() AND c.addressee_id = p.id) OR (c.addressee_id = auth.uid() AND c.requester_id = p.id)
  WHERE p.college_id = public.my_college() AND p.id <> auth.uid() AND p.discoverable AND p.discovery_scope <> 'hidden'
    AND NOT EXISTS (SELECT 1 FROM public.user_blocks b WHERE
      (b.blocker_id = auth.uid() AND b.blocked_id = p.id) OR (b.blocker_id = p.id AND b.blocked_id = auth.uid()))
    AND (_search IS NULL OR _search = '' OR p.full_name ILIKE '%'||_search||'%' OR p.username ILIKE '%'||_search||'%'
      OR p.branch ILIKE '%'||_search||'%' OR EXISTS (SELECT 1 FROM unnest(p.interests) x WHERE x ILIKE '%'||_search||'%'))
  ORDER BY shared DESC, p.created_at DESC
  LIMIT LEAST(GREATEST(_limit, 1), 100)
$$;

CREATE FUNCTION public.campus_students_v2(_search text DEFAULT NULL, _limit int DEFAULT 60)
RETURNS TABLE (id uuid, full_name text, username text, branch text, year smallint, bio text,
  interests text[], looking_for text[], relationship_status text, connection_status text, is_requester boolean,
  shared int, avatar_url text, college_name text, college_short_name text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  WITH me AS (SELECT COALESCE((SELECT interests FROM public.profiles WHERE id = auth.uid()), '{}'::text[]) AS i)
  SELECT p.id, p.full_name, p.username, p.branch, p.year, p.bio, p.interests, p.looking_for,
    CASE WHEN p.show_relationship THEN p.relationship_status END, c.status, (c.requester_id = auth.uid()),
    cardinality(ARRAY(SELECT unnest(p.interests) INTERSECT SELECT unnest(me.i)))::int AS shared,
    p.avatar_url, col.name, col.short_name
  FROM public.profiles p JOIN public.colleges col ON col.id = p.college_id CROSS JOIN me
  LEFT JOIN public.connections c ON
    (c.requester_id = auth.uid() AND c.addressee_id = p.id) OR (c.addressee_id = auth.uid() AND c.requester_id = p.id)
  WHERE p.college_id = public.my_college() AND p.id <> auth.uid() AND p.discoverable AND p.discovery_scope <> 'hidden'
    AND NOT EXISTS (SELECT 1 FROM public.user_blocks b WHERE
      (b.blocker_id = auth.uid() AND b.blocked_id = p.id) OR (b.blocker_id = p.id AND b.blocked_id = auth.uid()))
    AND (_search IS NULL OR _search = '' OR p.full_name ILIKE '%'||_search||'%' OR p.username ILIKE '%'||_search||'%'
      OR p.branch ILIKE '%'||_search||'%' OR EXISTS (SELECT 1 FROM unnest(p.interests) x WHERE x ILIKE '%'||_search||'%'))
  ORDER BY shared DESC, p.created_at DESC LIMIT LEAST(GREATEST(_limit, 1), 100)
$$;

CREATE OR REPLACE FUNCTION public.campus_student(_username text)
RETURNS TABLE (id uuid, full_name text, username text, branch text, year smallint, bio text,
  interests text[], looking_for text[], relationship_status text, connection_status text, is_requester boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT p.id, p.full_name, p.username, p.branch, p.year, p.bio, p.interests, p.looking_for,
    CASE WHEN p.show_relationship THEN p.relationship_status END,
    c.status, (c.requester_id = auth.uid())
  FROM public.profiles p
  LEFT JOIN public.connections c ON
    (c.requester_id = auth.uid() AND c.addressee_id = p.id) OR (c.addressee_id = auth.uid() AND c.requester_id = p.id)
  WHERE p.username = lower(_username)
    AND (p.id = auth.uid() OR public.can_discover_profile(p.id))
$$;

CREATE OR REPLACE FUNCTION public.campus_people(_ids uuid[])
RETURNS TABLE(id uuid, full_name text, username text, branch text, year smallint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT p.id, p.full_name, p.username, p.branch, p.year FROM public.profiles p
  WHERE p.id = ANY(_ids) AND (p.id = auth.uid() OR public.can_discover_profile(p.id))
$$;

CREATE FUNCTION public.campus_people_v2(_ids uuid[])
RETURNS TABLE(id uuid, full_name text, username text, branch text, year smallint,
  avatar_url text, college_name text, college_short_name text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT p.id, p.full_name, p.username, p.branch, p.year, p.avatar_url, c.name, c.short_name
  FROM public.profiles p JOIN public.colleges c ON c.id = p.college_id
  WHERE p.id = ANY(_ids) AND (p.id = auth.uid() OR public.can_discover_profile(p.id))
$$;

CREATE FUNCTION public.explore_students(
  _search text DEFAULT NULL, _college uuid DEFAULT NULL, _branch text DEFAULT NULL,
  _year smallint DEFAULT NULL, _interest text DEFAULT NULL, _limit int DEFAULT 24, _offset int DEFAULT 0
)
RETURNS TABLE (id uuid, full_name text, username text, branch text, year smallint, bio text,
  interests text[], skills text[], looking_for text[], avatar_url text, college_id uuid,
  college_name text, college_short_name text, connection_status text, is_requester boolean, shared int)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NULL OR public.my_college() IS NULL THEN RAISE EXCEPTION 'A verified campus profile is required'; END IF;
  RETURN QUERY
  WITH me AS (SELECT COALESCE((SELECT interests FROM public.profiles WHERE id = auth.uid()), '{}'::text[]) AS i)
  SELECT p.id, p.full_name, p.username, p.branch, p.year, p.bio, p.interests, p.skills, p.looking_for,
    p.avatar_url, p.college_id, col.name, col.short_name, c.status, (c.requester_id = auth.uid()),
    cardinality(ARRAY(SELECT unnest(p.interests) INTERSECT SELECT unnest(me.i)))::int
  FROM public.profiles p JOIN public.colleges col ON col.id = p.college_id CROSS JOIN me
  LEFT JOIN public.connections c ON
    (c.requester_id = auth.uid() AND c.addressee_id = p.id) OR (c.addressee_id = auth.uid() AND c.requester_id = p.id)
  WHERE p.id <> auth.uid() AND p.college_id <> public.my_college()
    AND p.discoverable AND p.discovery_scope = 'all'
    AND (_college IS NULL OR p.college_id = _college)
    AND (_branch IS NULL OR p.branch = _branch)
    AND (_year IS NULL OR p.year = _year)
    AND (_interest IS NULL OR _interest = '' OR _interest = ANY(p.interests) OR _interest = ANY(p.skills))
    AND (_search IS NULL OR _search = '' OR p.full_name ILIKE '%'||_search||'%' OR p.username ILIKE '%'||_search||'%')
    AND NOT EXISTS (SELECT 1 FROM public.user_blocks b WHERE
      (b.blocker_id = auth.uid() AND b.blocked_id = p.id) OR (b.blocker_id = p.id AND b.blocked_id = auth.uid()))
  ORDER BY shared DESC, p.created_at DESC
  LIMIT LEAST(GREATEST(_limit, 1), 50) OFFSET GREATEST(_offset, 0);
END
$$;

CREATE FUNCTION public.explore_student(_username text)
RETURNS TABLE (id uuid, full_name text, username text, branch text, year smallint, bio text,
  interests text[], skills text[], looking_for text[], avatar_url text, college_id uuid,
  college_name text, college_short_name text, connection_status text, is_requester boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT p.id, p.full_name, p.username, p.branch, p.year, p.bio, p.interests, p.skills, p.looking_for,
    p.avatar_url, p.college_id, col.name, col.short_name, c.status, (c.requester_id = auth.uid())
  FROM public.profiles p JOIN public.colleges col ON col.id = p.college_id
  LEFT JOIN public.connections c ON
    (c.requester_id = auth.uid() AND c.addressee_id = p.id) OR (c.addressee_id = auth.uid() AND c.requester_id = p.id)
  WHERE p.username = lower(_username) AND (p.id = auth.uid() OR public.can_discover_profile(p.id))
$$;

CREATE FUNCTION public.my_connections_v2()
RETURNS TABLE (connection_id uuid, status text, incoming boolean, id uuid, full_name text, username text,
  branch text, year smallint, avatar_url text, college_name text, college_short_name text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT c.id, c.status, c.addressee_id = auth.uid(), p.id, p.full_name, p.username,
    p.branch, p.year, p.avatar_url, col.name, col.short_name
  FROM public.connections c
  JOIN public.profiles p ON p.id = CASE WHEN c.requester_id = auth.uid() THEN c.addressee_id ELSE c.requester_id END
  JOIN public.colleges col ON col.id = p.college_id
  WHERE auth.uid() IN (c.requester_id, c.addressee_id)
    AND NOT EXISTS (SELECT 1 FROM public.user_blocks b WHERE
      (b.blocker_id = auth.uid() AND b.blocked_id = p.id) OR (b.blocker_id = p.id AND b.blocked_id = auth.uid()))
  ORDER BY c.created_at DESC
$$;

-- Connection endpoints are immutable for authenticated users. Only a pending
-- addressee may change status, which closes the forged-connection update path.
REVOKE UPDATE ON public.connections FROM authenticated;
GRANT UPDATE (status) ON public.connections TO authenticated;
DROP POLICY IF EXISTS "Request same-college" ON public.connections;
DROP POLICY IF EXISTS "Addressee accepts" ON public.connections;
CREATE POLICY "Request discoverable students" ON public.connections FOR INSERT TO authenticated
  WITH CHECK (requester_id = auth.uid() AND status = 'pending' AND public.can_discover_profile(addressee_id));
CREATE POLICY "Addressee accepts pending request" ON public.connections FOR UPDATE TO authenticated
  USING (addressee_id = auth.uid() AND status = 'pending')
  WITH CHECK (addressee_id = auth.uid() AND status = 'accepted');

-- Shared block action also terminates chats and removes existing connection edges.
CREATE FUNCTION public.block_student(_other uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NULL OR _other IS NULL OR _other = auth.uid() THEN RAISE EXCEPTION 'Invalid student'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = _other) THEN RAISE EXCEPTION 'Student not found'; END IF;
  INSERT INTO public.user_blocks(blocker_id, blocked_id) VALUES (auth.uid(), _other) ON CONFLICT DO NOTHING;
  DELETE FROM public.connections WHERE (requester_id = auth.uid() AND addressee_id = _other)
     OR (requester_id = _other AND addressee_id = auth.uid());
  DELETE FROM public.anonymous_chat_queue WHERE user_id IN (auth.uid(), _other);
  UPDATE public.anonymous_chat_rooms SET status = 'ended'
    WHERE status = 'active' AND auth.uid() IN (user_a, user_b) AND _other IN (user_a, user_b);
  UPDATE public.random_connect_sessions SET status = 'ended'
    WHERE status = 'active' AND auth.uid() IN (user_a, user_b) AND _other IN (user_a, user_b);
  DELETE FROM public.random_connect_queue WHERE user_id IN (auth.uid(), _other);
END
$$;

CREATE FUNCTION public.unblock_student(_other uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  DELETE FROM public.user_blocks WHERE blocker_id = auth.uid() AND blocked_id = _other;
END
$$;

CREATE FUNCTION public.user_pair_blocked(_a uuid, _b uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM public.user_blocks b WHERE
    (b.blocker_id = _a AND b.blocked_id = _b) OR (b.blocker_id = _b AND b.blocked_id = _a))
$$;

CREATE FUNCTION public.can_publish_across_colleges(_profile uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = _profile
    AND p.discovery_scope = 'all' AND p.discoverable)
$$;

CREATE FUNCTION public.my_blocked_students()
RETURNS TABLE(id uuid, full_name text, username text, college_short_name text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT p.id, p.full_name, p.username, c.short_name
  FROM public.user_blocks b JOIN public.profiles p ON p.id = b.blocked_id
  JOIN public.colleges c ON c.id = p.college_id
  WHERE b.blocker_id = auth.uid()
  ORDER BY b.created_at DESC
$$;

CREATE TABLE public.student_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  reported_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  reason text NOT NULL CHECK (char_length(reason) BETWEEN 3 AND 500),
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (reporter_id <> reported_id)
);
ALTER TABLE public.student_reports ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.student_reports FROM anon, authenticated;
GRANT ALL ON public.student_reports TO service_role;
CREATE FUNCTION public.report_student(_other uuid, _reason text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NULL OR _other = auth.uid() THEN RAISE EXCEPTION 'Invalid report'; END IF;
  IF char_length(btrim(_reason)) NOT BETWEEN 3 AND 500 THEN RAISE EXCEPTION 'Add a short report reason (3–500 characters)'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = _other) THEN RAISE EXCEPTION 'Student not found'; END IF;
  INSERT INTO public.student_reports(reporter_id, reported_id, reason) VALUES (auth.uid(), _other, btrim(_reason));
END
$$;

CREATE TABLE public.community_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  content_kind text NOT NULL CHECK (content_kind IN ('post','comment','group','event')),
  content_id uuid NOT NULL,
  reason text NOT NULL CHECK (char_length(reason) BETWEEN 3 AND 500),
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.community_reports ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.community_reports FROM anon, authenticated;
GRANT ALL ON public.community_reports TO service_role;
CREATE FUNCTION public.report_community_content(_kind text, _id uuid, _reason text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE visible boolean := false;
BEGIN
  IF auth.uid() IS NULL OR _kind NOT IN ('post','comment','group','event') THEN RAISE EXCEPTION 'Invalid report'; END IF;
  IF char_length(btrim(_reason)) NOT BETWEEN 3 AND 500 THEN RAISE EXCEPTION 'Add a short report reason (3–500 characters)'; END IF;
  IF _kind = 'post' THEN SELECT EXISTS(SELECT 1 FROM public.posts WHERE id = _id) INTO visible;
  ELSIF _kind = 'comment' THEN SELECT EXISTS(SELECT 1 FROM public.post_comments WHERE id = _id) INTO visible;
  ELSIF _kind = 'group' THEN SELECT EXISTS(SELECT 1 FROM public.groups WHERE id = _id) INTO visible;
  ELSE SELECT EXISTS(SELECT 1 FROM public.events WHERE id = _id) INTO visible;
  END IF;
  IF NOT visible THEN RAISE EXCEPTION 'Content not found'; END IF;
  INSERT INTO public.community_reports(reporter_id, content_kind, content_id, reason)
    VALUES(auth.uid(), _kind, _id, btrim(_reason));
END
$$;

-- Messages remain visible only to their two participants and become unavailable
-- to either participant after a block; sends require an accepted, unblocked edge.
DROP POLICY IF EXISTS "Participants read" ON public.messages;
DROP POLICY IF EXISTS "Message connections" ON public.messages;
CREATE POLICY "Unblocked participants read" ON public.messages FOR SELECT TO authenticated
  USING (auth.uid() IN (sender_id, recipient_id) AND NOT public.user_pair_blocked(sender_id, recipient_id));
CREATE POLICY "Message accepted unblocked connections" ON public.messages FOR INSERT TO authenticated
  WITH CHECK (sender_id = auth.uid() AND public.are_connected(recipient_id)
    AND NOT public.user_pair_blocked(auth.uid(), recipient_id));

-- A creator can publish to their campus or to the network only while opted in.
ALTER TABLE public.posts ADD COLUMN visibility text NOT NULL DEFAULT 'college' CHECK (visibility IN ('college','all'));
ALTER TABLE public.posts ADD COLUMN image_url text;
DROP POLICY IF EXISTS "Campus reads posts" ON public.posts;
DROP POLICY IF EXISTS "Write own posts" ON public.posts;
CREATE POLICY "Read visible unblocked posts" ON public.posts FOR SELECT TO authenticated
  USING ((college_id = public.my_college() OR (visibility = 'all' AND EXISTS (
      SELECT 1 WHERE public.can_discover_profile(author_id))))
    AND NOT public.user_pair_blocked(auth.uid(), author_id));
CREATE POLICY "Create visible posts" ON public.posts FOR INSERT TO authenticated
  WITH CHECK (author_id = auth.uid() AND college_id = public.my_college()
    AND (visibility = 'college' OR (visibility = 'all' AND public.can_publish_across_colleges(auth.uid()))));

ALTER TABLE public.groups ADD COLUMN visibility text NOT NULL DEFAULT 'college' CHECK (visibility IN ('college','all'));
DROP POLICY IF EXISTS "Campus reads groups" ON public.groups;
DROP POLICY IF EXISTS "Create groups" ON public.groups;
DROP POLICY IF EXISTS "Owner edits group" ON public.groups;
CREATE POLICY "Read visible groups" ON public.groups FOR SELECT TO authenticated
  USING (college_id = public.my_college() OR (visibility = 'all' AND public.can_discover_profile(created_by)));
CREATE POLICY "Create visible groups" ON public.groups FOR INSERT TO authenticated
  WITH CHECK (created_by = auth.uid() AND college_id = public.my_college()
    AND (visibility = 'college' OR (visibility = 'all' AND public.can_publish_across_colleges(auth.uid()))));
CREATE POLICY "Owner edits group" ON public.groups FOR UPDATE TO authenticated
  USING (created_by = auth.uid()) WITH CHECK (created_by = auth.uid() AND college_id = public.my_college()
    AND (visibility = 'college' OR public.can_publish_across_colleges(auth.uid())));

ALTER TABLE public.events ADD COLUMN visibility text NOT NULL DEFAULT 'college' CHECK (visibility IN ('college','all'));
DROP POLICY IF EXISTS "Campus reads events" ON public.events;
DROP POLICY IF EXISTS "Create events" ON public.events;
DROP POLICY IF EXISTS "Owner edits event" ON public.events;
CREATE POLICY "Read visible events" ON public.events FOR SELECT TO authenticated
  USING (college_id = public.my_college() OR (visibility = 'all' AND public.can_discover_profile(created_by)));
CREATE POLICY "Create visible events" ON public.events FOR INSERT TO authenticated
  WITH CHECK (created_by = auth.uid() AND college_id = public.my_college()
    AND (visibility = 'college' OR (visibility = 'all' AND public.can_publish_across_colleges(auth.uid()))));
CREATE POLICY "Owner edits event" ON public.events FOR UPDATE TO authenticated
  USING (created_by = auth.uid()) WITH CHECK (created_by = auth.uid() AND college_id = public.my_college()
    AND (visibility = 'college' OR public.can_publish_across_colleges(auth.uid())));

-- Random Connect reveals the matched profile to the other student. It is not
-- anonymous chat; it has its own queue, sessions, skip history, and reports.
CREATE TABLE public.random_connect_queue (
  user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  college_id uuid NOT NULL REFERENCES public.colleges(id) ON DELETE CASCADE,
  topics text[] NOT NULL DEFAULT '{}',
  queued_at timestamptz NOT NULL DEFAULT now(),
  last_seen_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.random_connect_sessions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_a uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  user_b uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  college_a uuid NOT NULL REFERENCES public.colleges(id),
  college_b uuid NOT NULL REFERENCES public.colleges(id),
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active','ended')),
  created_at timestamptz NOT NULL DEFAULT now(),
  last_seen_a timestamptz NOT NULL DEFAULT now(),
  last_seen_b timestamptz NOT NULL DEFAULT now(),
  CHECK (user_a <> user_b AND college_a <> college_b)
);
CREATE INDEX random_connect_session_users_idx ON public.random_connect_sessions(user_a, user_b, status);
CREATE TABLE public.random_connect_skips (
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  skipped_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, skipped_id), CHECK (user_id <> skipped_id)
);
CREATE TABLE public.random_connect_cooldowns (
  user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  until_at timestamptz NOT NULL
);
CREATE TABLE public.random_connect_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id uuid NOT NULL REFERENCES public.random_connect_sessions(id) ON DELETE CASCADE,
  reporter_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  reported_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  reason text NOT NULL CHECK (char_length(reason) BETWEEN 3 AND 500),
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.random_connect_queue ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.random_connect_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.random_connect_skips ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.random_connect_cooldowns ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.random_connect_reports ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.random_connect_queue, public.random_connect_sessions, public.random_connect_skips,
  public.random_connect_cooldowns, public.random_connect_reports FROM anon, authenticated;
GRANT ALL ON public.random_connect_queue, public.random_connect_sessions, public.random_connect_skips,
  public.random_connect_cooldowns, public.random_connect_reports TO service_role;

CREATE FUNCTION public.enforce_random_connect_opt_in()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NEW.discovery_scope <> 'all' OR NOT NEW.discoverable THEN
    DELETE FROM public.random_connect_queue WHERE user_id = NEW.id;
    UPDATE public.random_connect_sessions SET status = 'ended'
      WHERE status = 'active' AND NEW.id IN (user_a, user_b);
  END IF;
  RETURN NEW;
END
$$;
CREATE TRIGGER profiles_random_connect_opt_out
AFTER UPDATE OF discovery_scope, discoverable ON public.profiles
FOR EACH ROW EXECUTE FUNCTION public.enforce_random_connect_opt_in();

CREATE FUNCTION public.random_connect_payload(_session public.random_connect_sessions, _me uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT jsonb_build_object('status', _session.status, 'session_id', _session.id,
    'partner', jsonb_build_object('id', p.id, 'full_name', p.full_name, 'username', p.username,
      'branch', p.branch, 'year', p.year, 'bio', p.bio, 'interests', p.interests, 'skills', p.skills,
      'avatar_url', p.avatar_url, 'college_name', c.name, 'college_short_name', c.short_name))
  FROM public.profiles p JOIN public.colleges c ON c.id = p.college_id
  WHERE p.id = CASE WHEN _session.user_a = _me THEN _session.user_b ELSE _session.user_a END
$$;

CREATE FUNCTION public.random_connect_match(_topics text[] DEFAULT '{}')
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE me uuid := auth.uid(); my_college uuid; candidate public.random_connect_queue%ROWTYPE;
  session public.random_connect_sessions%ROWTYPE; my_scope text; safe_topics text[];
BEGIN
  IF me IS NULL THEN RAISE EXCEPTION 'Sign in to use Random Connect'; END IF;
  -- Single advisory lock keeps the MVP matcher atomic across both participants.
  PERFORM pg_advisory_xact_lock(hashtextextended('campus-random-connect', 0));
  SELECT p.college_id, p.discovery_scope INTO my_college, my_scope
    FROM public.profiles p WHERE p.id = me AND p.discoverable;
  IF my_college IS NULL OR my_scope <> 'all' THEN RAISE EXCEPTION 'Enable cross-college discovery in Settings to join Random Connect'; END IF;
  UPDATE public.random_connect_sessions s SET status = 'ended'
    WHERE s.status = 'active' AND (s.last_seen_a < now() - interval '90 seconds' OR s.last_seen_b < now() - interval '90 seconds');
  DELETE FROM public.random_connect_queue q WHERE q.last_seen_at < now() - interval '2 minutes';
  DELETE FROM public.random_connect_skips WHERE created_at < now() - interval '30 days';
  DELETE FROM public.random_connect_cooldowns WHERE until_at < now();
  SELECT * INTO session FROM public.random_connect_sessions s
    WHERE s.status = 'active' AND me IN (s.user_a, s.user_b)
    ORDER BY s.created_at DESC LIMIT 1 FOR UPDATE;
  IF FOUND THEN
    IF session.user_a = me THEN UPDATE public.random_connect_sessions SET last_seen_a = now() WHERE id = session.id;
    ELSE UPDATE public.random_connect_sessions SET last_seen_b = now() WHERE id = session.id; END IF;
    SELECT * INTO session FROM public.random_connect_sessions WHERE id = session.id;
    RETURN public.random_connect_payload(session, me);
  END IF;
  IF EXISTS (SELECT 1 FROM public.random_connect_cooldowns WHERE user_id = me AND until_at > now())
    AND NOT EXISTS (SELECT 1 FROM public.random_connect_queue WHERE user_id = me) THEN
    RAISE EXCEPTION 'Please wait a few seconds before matching again';
  END IF;
  SELECT COALESCE(array_agg(topic), '{}') INTO safe_topics FROM (
    SELECT DISTINCT lower(trim(t)) AS topic FROM unnest(COALESCE(_topics, '{}')) AS t
    WHERE length(trim(t)) BETWEEN 1 AND 40 LIMIT 12
  ) safe_topic_rows;
  INSERT INTO public.random_connect_queue(user_id, college_id, topics)
    VALUES (me, my_college, safe_topics)
    ON CONFLICT (user_id) DO UPDATE SET topics = EXCLUDED.topics, last_seen_at = now();
  INSERT INTO public.random_connect_cooldowns(user_id, until_at) VALUES(me, now() + interval '2 seconds')
    ON CONFLICT (user_id) DO UPDATE SET until_at = GREATEST(public.random_connect_cooldowns.until_at, EXCLUDED.until_at);
  SELECT q.* INTO candidate FROM public.random_connect_queue q
    JOIN public.profiles p ON p.id = q.user_id
    WHERE q.user_id <> me AND q.college_id <> my_college AND q.last_seen_at >= now() - interval '90 seconds'
      AND p.discoverable AND p.discovery_scope = 'all'
      AND (cardinality(safe_topics) = 0 OR cardinality(q.topics) = 0 OR q.topics && safe_topics)
      AND NOT EXISTS (SELECT 1 FROM public.user_blocks b WHERE
        (b.blocker_id = me AND b.blocked_id = q.user_id) OR (b.blocker_id = q.user_id AND b.blocked_id = me))
      AND NOT EXISTS (SELECT 1 FROM public.random_connect_skips s WHERE s.created_at > now() - interval '24 hours' AND
        ((s.user_id = me AND s.skipped_id = q.user_id) OR (s.user_id = q.user_id AND s.skipped_id = me)))
      AND NOT EXISTS (SELECT 1 FROM public.random_connect_sessions s WHERE s.status = 'active' AND
        q.user_id IN (s.user_a, s.user_b))
    ORDER BY q.queued_at FOR UPDATE OF q SKIP LOCKED LIMIT 1;
  IF NOT FOUND THEN RETURN jsonb_build_object('status', 'waiting'); END IF;
  DELETE FROM public.random_connect_queue WHERE user_id IN (me, candidate.user_id);
  INSERT INTO public.random_connect_sessions(user_a, user_b, college_a, college_b)
    VALUES(me, candidate.user_id, my_college, candidate.college_id) RETURNING * INTO session;
  RETURN public.random_connect_payload(session, me);
END
$$;

CREATE FUNCTION public.random_connect_resume()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE me uuid := auth.uid(); session public.random_connect_sessions%ROWTYPE;
BEGIN
  IF me IS NULL OR public.my_college() IS NULL THEN RAISE EXCEPTION 'A verified campus profile is required'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('campus-random-connect', 0));
  UPDATE public.random_connect_sessions SET status = 'ended'
    WHERE status = 'active' AND (last_seen_a < now() - interval '90 seconds' OR last_seen_b < now() - interval '90 seconds');
  DELETE FROM public.random_connect_queue WHERE last_seen_at < now() - interval '2 minutes';
  SELECT * INTO session FROM public.random_connect_sessions s
    WHERE s.status = 'active' AND me IN (s.user_a, s.user_b)
    ORDER BY s.created_at DESC LIMIT 1 FOR UPDATE;
  IF FOUND THEN
    IF session.user_a = me THEN UPDATE public.random_connect_sessions SET last_seen_a = now() WHERE id = session.id;
    ELSE UPDATE public.random_connect_sessions SET last_seen_b = now() WHERE id = session.id; END IF;
    SELECT * INTO session FROM public.random_connect_sessions WHERE id = session.id;
    RETURN public.random_connect_payload(session, me);
  END IF;
  IF EXISTS (SELECT 1 FROM public.random_connect_queue WHERE user_id = me) THEN
    UPDATE public.random_connect_queue SET last_seen_at = now() WHERE user_id = me;
    RETURN jsonb_build_object('status', 'waiting');
  END IF;
  RETURN jsonb_build_object('status', 'idle');
END
$$;

CREATE FUNCTION public.random_connect_end(_session uuid, _skip boolean DEFAULT false)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE other_id uuid;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('campus-random-connect', 0));
  SELECT CASE WHEN user_a = auth.uid() THEN user_b ELSE user_a END INTO other_id
    FROM public.random_connect_sessions WHERE id = _session AND auth.uid() IN (user_a, user_b) AND status = 'active' FOR UPDATE;
  IF other_id IS NULL THEN RAISE EXCEPTION 'Match has ended'; END IF;
  UPDATE public.random_connect_sessions SET status = 'ended' WHERE id = _session;
  IF _skip THEN
    INSERT INTO public.random_connect_skips(user_id, skipped_id) VALUES(auth.uid(), other_id)
      ON CONFLICT (user_id, skipped_id) DO UPDATE SET created_at = now();
    INSERT INTO public.random_connect_cooldowns(user_id, until_at) VALUES(auth.uid(), now() + interval '5 seconds')
      ON CONFLICT (user_id) DO UPDATE SET until_at = EXCLUDED.until_at;
  END IF;
END
$$;

CREATE FUNCTION public.random_connect_leave()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  DELETE FROM public.random_connect_queue WHERE user_id = auth.uid();
  UPDATE public.random_connect_sessions SET status = 'ended'
    WHERE status = 'active' AND auth.uid() IN (user_a, user_b);
END
$$;

CREATE FUNCTION public.random_connect_report(_session uuid, _reason text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE other_id uuid;
BEGIN
  IF char_length(btrim(_reason)) NOT BETWEEN 3 AND 500 THEN RAISE EXCEPTION 'Add a short report reason (3–500 characters)'; END IF;
  SELECT CASE WHEN user_a = auth.uid() THEN user_b ELSE user_a END INTO other_id
    FROM public.random_connect_sessions WHERE id = _session AND auth.uid() IN (user_a, user_b);
  IF other_id IS NULL THEN RAISE EXCEPTION 'Match not found'; END IF;
  INSERT INTO public.random_connect_reports(session_id, reporter_id, reported_id, reason)
    VALUES (_session, auth.uid(), other_id, btrim(_reason));
END
$$;

REVOKE EXECUTE ON FUNCTION public.can_discover_profile(uuid), public.explore_students(text,uuid,text,smallint,text,int,int),
  public.explore_student(text), public.campus_students_v2(text,int), public.my_connections_v2(), public.campus_people_v2(uuid[]), public.block_student(uuid), public.unblock_student(uuid), public.user_pair_blocked(uuid,uuid), public.can_publish_across_colleges(uuid), public.my_blocked_students(), public.report_student(uuid,text),
  public.random_connect_payload(public.random_connect_sessions,uuid), public.random_connect_match(text[]),
  public.random_connect_resume(), public.random_connect_end(uuid,boolean), public.random_connect_leave(),
  public.random_connect_report(uuid,text), public.report_community_content(text,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_discover_profile(uuid), public.explore_students(text,uuid,text,smallint,text,int,int),
  public.explore_student(text), public.campus_students_v2(text,int), public.my_connections_v2(), public.campus_people_v2(uuid[]), public.block_student(uuid), public.unblock_student(uuid), public.user_pair_blocked(uuid,uuid), public.can_publish_across_colleges(uuid), public.my_blocked_students(), public.report_student(uuid,text),
  public.random_connect_match(text[]), public.random_connect_resume(), public.random_connect_end(uuid,boolean),
  public.random_connect_leave(), public.random_connect_report(uuid,text),
  public.report_community_content(text,uuid,text) TO authenticated;

