-- Anonymous campus chat. All writes and identity-bearing reads go through
-- SECURITY DEFINER functions; clients cannot query the underlying tables.
CREATE TABLE public.anonymous_chat_queue (
  user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  college_id uuid NOT NULL REFERENCES public.colleges(id) ON DELETE CASCADE,
  queued_at timestamptz NOT NULL DEFAULT now(),
  last_seen_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.anonymous_chat_rooms (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  college_id uuid NOT NULL REFERENCES public.colleges(id) ON DELETE CASCADE,
  user_a uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  user_b uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  alias_a text NOT NULL,
  alias_b text NOT NULL,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active','ended')),
  last_seen_a timestamptz NOT NULL DEFAULT now(),
  last_seen_b timestamptz NOT NULL DEFAULT now(),
  reveal_a boolean NOT NULL DEFAULT false,
  reveal_b boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (user_a <> user_b)
);
CREATE INDEX anonymous_chat_rooms_users_idx ON public.anonymous_chat_rooms(user_a, user_b, status);

CREATE TABLE public.anonymous_chat_messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id uuid NOT NULL REFERENCES public.anonymous_chat_rooms(id) ON DELETE CASCADE,
  sender_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  body text NOT NULL CHECK (char_length(body) BETWEEN 1 AND 2000),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX anonymous_chat_messages_room_idx ON public.anonymous_chat_messages(room_id, created_at);

CREATE TABLE public.user_blocks (
  blocker_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  blocked_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (blocker_id, blocked_id),
  CHECK (blocker_id <> blocked_id)
);

CREATE TABLE public.anonymous_chat_skips (
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  skipped_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, skipped_id),
  CHECK (user_id <> skipped_id)
);

CREATE TABLE public.anonymous_chat_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id uuid NOT NULL REFERENCES public.anonymous_chat_rooms(id) ON DELETE CASCADE,
  reporter_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  reported_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  reason text NOT NULL CHECK (char_length(reason) BETWEEN 3 AND 500),
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.anonymous_chat_queue ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.anonymous_chat_rooms ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.anonymous_chat_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.anonymous_chat_skips ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.anonymous_chat_reports ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.anonymous_chat_queue, public.anonymous_chat_rooms, public.anonymous_chat_messages,
  public.user_blocks, public.anonymous_chat_skips, public.anonymous_chat_reports FROM anon, authenticated;
GRANT ALL ON public.anonymous_chat_queue, public.anonymous_chat_rooms, public.anonymous_chat_messages,
  public.user_blocks, public.anonymous_chat_skips, public.anonymous_chat_reports TO service_role;

CREATE OR REPLACE FUNCTION public.anonymous_chat_payload(_room public.anonymous_chat_rooms)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  me uuid := auth.uid();
  other_id uuid;
  mine text;
  theirs text;
  a_ok boolean;
  b_ok boolean;
  identity jsonb := NULL;
BEGIN
  IF me = _room.user_a THEN
    other_id := _room.user_b; mine := _room.alias_a; theirs := _room.alias_b;
    a_ok := _room.reveal_a; b_ok := _room.reveal_b;
  ELSE
    other_id := _room.user_a; mine := _room.alias_b; theirs := _room.alias_a;
    a_ok := _room.reveal_b; b_ok := _room.reveal_a;
  END IF;
  IF a_ok AND b_ok THEN
    SELECT jsonb_build_object('full_name', p.full_name, 'username', p.username)
      INTO identity FROM public.profiles p WHERE p.id = other_id;
  END IF;
  RETURN jsonb_build_object('status', _room.status, 'room_id', _room.id,
    'my_alias', mine, 'partner_alias', theirs, 'revealed', (a_ok AND b_ok), 'identity', identity);
END;
$$;

CREATE OR REPLACE FUNCTION public.anonymous_chat_match()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  me uuid := auth.uid();
  my_college uuid;
  room public.anonymous_chat_rooms%ROWTYPE;
  candidate public.anonymous_chat_queue%ROWTYPE;
BEGIN
  IF me IS NULL THEN RAISE EXCEPTION 'Sign in to use anonymous chat'; END IF;
  SELECT p.college_id INTO my_college FROM public.profiles p WHERE p.id = me;
  IF my_college IS NULL OR my_college <> public.college_for_email(auth.jwt()->>'email') THEN
    RAISE EXCEPTION 'A verified campus profile is required';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(me::text, 0));

  UPDATE public.anonymous_chat_rooms r SET status = 'ended'
    WHERE r.status = 'active' AND (r.last_seen_a < now() - interval '90 seconds' OR r.last_seen_b < now() - interval '90 seconds');
  DELETE FROM public.anonymous_chat_queue q WHERE q.last_seen_at < now() - interval '2 minutes';

  SELECT * INTO room FROM public.anonymous_chat_rooms r
    WHERE r.status = 'active' AND me IN (r.user_a, r.user_b)
      AND r.last_seen_a >= now() - interval '90 seconds' AND r.last_seen_b >= now() - interval '90 seconds'
    ORDER BY r.created_at DESC LIMIT 1 FOR UPDATE;
  IF FOUND THEN
    IF room.user_a = me THEN UPDATE public.anonymous_chat_rooms SET last_seen_a = now() WHERE id = room.id;
    ELSE UPDATE public.anonymous_chat_rooms SET last_seen_b = now() WHERE id = room.id; END IF;
    SELECT * INTO room FROM public.anonymous_chat_rooms WHERE id = room.id;
    RETURN public.anonymous_chat_payload(room);
  END IF;

  INSERT INTO public.anonymous_chat_queue(user_id, college_id) VALUES(me, my_college)
    ON CONFLICT (user_id) DO UPDATE SET college_id = EXCLUDED.college_id, last_seen_at = now();

  SELECT q.* INTO candidate FROM public.anonymous_chat_queue q
    WHERE q.user_id <> me AND q.college_id = my_college
      AND q.last_seen_at >= now() - interval '2 minutes'
      AND NOT EXISTS (SELECT 1 FROM public.user_blocks b WHERE
        (b.blocker_id = me AND b.blocked_id = q.user_id) OR (b.blocker_id = q.user_id AND b.blocked_id = me))
      AND NOT EXISTS (SELECT 1 FROM public.anonymous_chat_skips s WHERE s.created_at > now() - interval '24 hours' AND
        ((s.user_id = me AND s.skipped_id = q.user_id) OR (s.user_id = q.user_id AND s.skipped_id = me)))
      AND NOT EXISTS (SELECT 1 FROM public.anonymous_chat_rooms r WHERE r.status = 'active' AND
        (r.user_a = q.user_id OR r.user_b = q.user_id))
    ORDER BY q.queued_at FOR UPDATE SKIP LOCKED LIMIT 1;
  IF NOT FOUND THEN RETURN jsonb_build_object('status','waiting'); END IF;

  DELETE FROM public.anonymous_chat_queue WHERE user_id IN (me, candidate.user_id);
  INSERT INTO public.anonymous_chat_rooms(college_id, user_a, user_b, alias_a, alias_b)
    VALUES(my_college, me, candidate.user_id,
      'Campus guest ' || (1000 + floor(random() * 9000))::int,
      'Campus guest ' || (1000 + floor(random() * 9000))::int)
    RETURNING * INTO room;
  RETURN public.anonymous_chat_payload(room);
END;
$$;

CREATE OR REPLACE FUNCTION public.anonymous_chat_resume()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE me uuid := auth.uid(); room public.anonymous_chat_rooms%ROWTYPE;
BEGIN
  IF me IS NULL OR public.my_college() IS NULL THEN RAISE EXCEPTION 'A verified campus profile is required'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(me::text, 0));
  UPDATE public.anonymous_chat_rooms SET status = 'ended'
    WHERE status = 'active' AND (last_seen_a < now() - interval '90 seconds' OR last_seen_b < now() - interval '90 seconds');
  DELETE FROM public.anonymous_chat_queue WHERE last_seen_at < now() - interval '2 minutes';
  SELECT * INTO room FROM public.anonymous_chat_rooms r WHERE r.status = 'active' AND me IN (r.user_a, r.user_b)
    ORDER BY r.created_at DESC LIMIT 1 FOR UPDATE;
  IF FOUND THEN
    IF room.user_a = me THEN UPDATE public.anonymous_chat_rooms SET last_seen_a = now() WHERE id = room.id;
    ELSE UPDATE public.anonymous_chat_rooms SET last_seen_b = now() WHERE id = room.id; END IF;
    SELECT * INTO room FROM public.anonymous_chat_rooms WHERE id = room.id;
    RETURN public.anonymous_chat_payload(room);
  END IF;
  IF EXISTS (SELECT 1 FROM public.anonymous_chat_queue WHERE user_id = me) THEN
    UPDATE public.anonymous_chat_queue SET last_seen_at = now() WHERE user_id = me;
    RETURN jsonb_build_object('status','waiting');
  END IF;
  RETURN jsonb_build_object('status','idle');
END;
$$;

CREATE OR REPLACE FUNCTION public.anonymous_chat_send(_room uuid, _body text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NULL OR char_length(btrim(_body)) NOT BETWEEN 1 AND 2000 THEN RAISE EXCEPTION 'Message must be 1–2000 characters'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.anonymous_chat_rooms r WHERE r.id = _room AND r.status = 'active'
      AND auth.uid() IN (r.user_a, r.user_b) AND r.last_seen_a >= now() - interval '90 seconds'
      AND r.last_seen_b >= now() - interval '90 seconds') THEN RAISE EXCEPTION 'This anonymous chat has ended'; END IF;
  INSERT INTO public.anonymous_chat_messages(room_id, sender_id, body) VALUES(_room, auth.uid(), btrim(_body));
END;
$$;

CREATE OR REPLACE FUNCTION public.anonymous_chat_read(_room uuid)
RETURNS TABLE(id uuid, alias text, body text, created_at timestamptz, mine boolean)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.anonymous_chat_rooms r WHERE r.id = _room AND auth.uid() IN (r.user_a, r.user_b)) THEN
    RAISE EXCEPTION 'Chat not found';
  END IF;
  RETURN QUERY SELECT m.id,
    CASE WHEN m.sender_id = r.user_a THEN r.alias_a ELSE r.alias_b END,
    m.body, m.created_at, m.sender_id = auth.uid()
    FROM public.anonymous_chat_messages m JOIN public.anonymous_chat_rooms r ON r.id = m.room_id
    WHERE m.room_id = _room ORDER BY m.created_at;
END;
$$;

CREATE OR REPLACE FUNCTION public.anonymous_chat_consent(_room uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE room public.anonymous_chat_rooms%ROWTYPE;
BEGIN
  UPDATE public.anonymous_chat_rooms SET
    reveal_a = CASE WHEN user_a = auth.uid() THEN true ELSE reveal_a END,
    reveal_b = CASE WHEN user_b = auth.uid() THEN true ELSE reveal_b END
    WHERE id = _room AND status = 'active' AND auth.uid() IN (user_a, user_b)
    RETURNING * INTO room;
  IF NOT FOUND THEN RAISE EXCEPTION 'This anonymous chat has ended'; END IF;
  RETURN public.anonymous_chat_payload(room);
END;
$$;

CREATE OR REPLACE FUNCTION public.anonymous_chat_end(_room uuid, _skip boolean DEFAULT false)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE other_id uuid;
BEGIN
  SELECT CASE WHEN user_a = auth.uid() THEN user_b ELSE user_a END INTO other_id
    FROM public.anonymous_chat_rooms WHERE id = _room AND auth.uid() IN (user_a, user_b) FOR UPDATE;
  IF other_id IS NULL THEN RAISE EXCEPTION 'Chat not found'; END IF;
  IF _skip THEN INSERT INTO public.anonymous_chat_skips(user_id, skipped_id) VALUES(auth.uid(), other_id)
    ON CONFLICT (user_id, skipped_id) DO UPDATE SET created_at = now(); END IF;
  UPDATE public.anonymous_chat_rooms SET status = 'ended' WHERE id = _room;
  DELETE FROM public.anonymous_chat_queue WHERE user_id IN (auth.uid(), other_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.anonymous_chat_cancel()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  DELETE FROM public.anonymous_chat_queue WHERE user_id = auth.uid();
  UPDATE public.anonymous_chat_rooms SET status = 'ended'
    WHERE status = 'active' AND auth.uid() IN (user_a, user_b);
END;
$$;

CREATE OR REPLACE FUNCTION public.anonymous_chat_block(_room uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE other_id uuid;
BEGIN
  SELECT CASE WHEN user_a = auth.uid() THEN user_b ELSE user_a END INTO other_id
    FROM public.anonymous_chat_rooms WHERE id = _room AND auth.uid() IN (user_a, user_b) FOR UPDATE;
  IF other_id IS NULL THEN RAISE EXCEPTION 'Chat not found'; END IF;
  INSERT INTO public.user_blocks(blocker_id, blocked_id) VALUES(auth.uid(), other_id) ON CONFLICT DO NOTHING;
  UPDATE public.anonymous_chat_rooms SET status = 'ended' WHERE id = _room;
  DELETE FROM public.anonymous_chat_queue WHERE user_id IN (auth.uid(), other_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.anonymous_chat_report(_room uuid, _reason text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE other_id uuid;
BEGIN
  IF char_length(btrim(_reason)) NOT BETWEEN 3 AND 500 THEN RAISE EXCEPTION 'Add a short report reason (3–500 characters)'; END IF;
  SELECT CASE WHEN user_a = auth.uid() THEN user_b ELSE user_a END INTO other_id
    FROM public.anonymous_chat_rooms WHERE id = _room AND auth.uid() IN (user_a, user_b);
  IF other_id IS NULL THEN RAISE EXCEPTION 'Chat not found'; END IF;
  INSERT INTO public.anonymous_chat_reports(room_id, reporter_id, reported_id, reason)
    VALUES(_room, auth.uid(), other_id, btrim(_reason));
END;
$$;

REVOKE EXECUTE ON FUNCTION public.anonymous_chat_payload(public.anonymous_chat_rooms),
  public.anonymous_chat_match(), public.anonymous_chat_resume(), public.anonymous_chat_send(uuid,text), public.anonymous_chat_read(uuid),
  public.anonymous_chat_consent(uuid), public.anonymous_chat_end(uuid,boolean),
  public.anonymous_chat_cancel(), public.anonymous_chat_block(uuid), public.anonymous_chat_report(uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.anonymous_chat_match(), public.anonymous_chat_resume(), public.anonymous_chat_send(uuid,text),
  public.anonymous_chat_read(uuid), public.anonymous_chat_consent(uuid),
  public.anonymous_chat_end(uuid,boolean), public.anonymous_chat_cancel(), public.anonymous_chat_block(uuid),
  public.anonymous_chat_report(uuid,text) TO authenticated;
