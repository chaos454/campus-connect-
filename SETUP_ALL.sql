-- Campus Connect — full database setup (run once in Supabase SQL Editor)
-- Generated: 2026-10-08

-- ===== 0000_migration =====
CREATE TABLE public.colleges (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  short_name text NOT NULL,
  city text,
  domain text NOT NULL UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT ON public.colleges TO anon, authenticated;
GRANT ALL ON public.colleges TO service_role;
ALTER TABLE public.colleges ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Colleges are public" ON public.colleges FOR SELECT TO anon, authenticated USING (true);

CREATE OR REPLACE FUNCTION public.college_for_email(_email text)
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT c.id FROM public.colleges c
  WHERE lower(split_part(_email,'@',2)) = c.domain
     OR lower(split_part(_email,'@',2)) LIKE '%.' || c.domain
  ORDER BY length(c.domain) DESC LIMIT 1
$$;

CREATE TABLE public.profiles (
  id uuid PRIMARY KEY,
  college_id uuid NOT NULL REFERENCES public.colleges(id),
  full_name text NOT NULL CHECK (char_length(full_name) BETWEEN 1 AND 80),
  username text NOT NULL UNIQUE CHECK (username ~ '^[a-z0-9_]{3,24}$'),
  branch text,
  year smallint CHECK (year BETWEEN 1 AND 6),
  bio text CHECK (char_length(bio) <= 300),
  interests text[] NOT NULL DEFAULT '{}',
  looking_for text[] NOT NULL DEFAULT '{}',
  relationship_status text,
  show_relationship boolean NOT NULL DEFAULT false,
  discoverable boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX profiles_college_idx ON public.profiles(college_id);
GRANT SELECT, INSERT, UPDATE ON public.profiles TO authenticated;
GRANT ALL ON public.profiles TO service_role;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Read own profile" ON public.profiles FOR SELECT TO authenticated USING (id = auth.uid());
CREATE POLICY "Create own verified profile" ON public.profiles FOR INSERT TO authenticated
  WITH CHECK (id = auth.uid() AND college_id = public.college_for_email(auth.jwt()->>'email'));
CREATE POLICY "Update own profile" ON public.profiles FOR UPDATE TO authenticated
  USING (id = auth.uid())
  WITH CHECK (id = auth.uid() AND college_id = public.college_for_email(auth.jwt()->>'email'));

CREATE OR REPLACE FUNCTION public.my_college()
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT college_id FROM public.profiles WHERE id = auth.uid()
$$;

CREATE OR REPLACE FUNCTION public.in_my_college(_profile uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM public.profiles WHERE id = _profile AND college_id = public.my_college())
$$;

CREATE TABLE public.connections (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  requester_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  addressee_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','accepted')),
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (requester_id <> addressee_id)
);
CREATE UNIQUE INDEX connections_pair_idx ON public.connections (LEAST(requester_id,addressee_id), GREATEST(requester_id,addressee_id));
GRANT SELECT, INSERT, UPDATE, DELETE ON public.connections TO authenticated;
GRANT ALL ON public.connections TO service_role;
ALTER TABLE public.connections ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Participants read" ON public.connections FOR SELECT TO authenticated
  USING (auth.uid() IN (requester_id, addressee_id));
CREATE POLICY "Request same-college" ON public.connections FOR INSERT TO authenticated
  WITH CHECK (requester_id = auth.uid() AND status = 'pending' AND public.in_my_college(addressee_id));
CREATE POLICY "Addressee accepts" ON public.connections FOR UPDATE TO authenticated
  USING (addressee_id = auth.uid()) WITH CHECK (addressee_id = auth.uid() AND status = 'accepted');
CREATE POLICY "Either removes" ON public.connections FOR DELETE TO authenticated
  USING (auth.uid() IN (requester_id, addressee_id));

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
  WHERE p.college_id = public.my_college() AND p.id <> auth.uid() AND p.discoverable
    AND (_search IS NULL OR _search = '' OR p.full_name ILIKE '%'||_search||'%' OR p.username ILIKE '%'||_search||'%'
      OR p.branch ILIKE '%'||_search||'%' OR EXISTS (SELECT 1 FROM unnest(p.interests) x WHERE x ILIKE '%'||_search||'%'))
  ORDER BY shared DESC, p.created_at DESC
  LIMIT LEAST(_limit, 100)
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
  WHERE p.college_id = public.my_college() AND p.username = lower(_username)
$$;

CREATE OR REPLACE FUNCTION public.my_connections()
RETURNS TABLE (connection_id uuid, status text, incoming boolean, id uuid, full_name text, username text, branch text, year smallint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT c.id, c.status, c.addressee_id = auth.uid(), p.id, p.full_name, p.username, p.branch, p.year
  FROM public.connections c
  JOIN public.profiles p ON p.id = CASE WHEN c.requester_id = auth.uid() THEN c.addressee_id ELSE c.requester_id END
  WHERE auth.uid() IN (c.requester_id, c.addressee_id)
  ORDER BY c.created_at DESC
$$;

REVOKE EXECUTE ON FUNCTION public.campus_students(text,int), public.campus_student(text), public.my_connections(), public.in_my_college(uuid), public.my_college(), public.college_for_email(text) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.campus_students(text,int), public.campus_student(text), public.my_connections(), public.in_my_college(uuid), public.my_college(), public.college_for_email(text) TO authenticated;

INSERT INTO public.colleges (name, short_name, city, domain) VALUES
 ('Indian Institute of Technology Bombay','IIT Bombay','Mumbai','iitb.ac.in'),
 ('Indian Institute of Technology Delhi','IIT Delhi','New Delhi','iitd.ac.in'),
 ('Indian Institute of Technology Kharagpur','IIT Kharagpur','Kharagpur','iitkgp.ac.in'),
 ('Jadavpur University','JU','Kolkata','jaduniv.edu.in'),
 ('BITS Pilani','BITS','Pilani','pilani.bits-pilani.ac.in'),
 ('Delhi Technological University','DTU','New Delhi','dtu.ac.in');
-- ===== 0001_social_features =====
CREATE OR REPLACE FUNCTION public.campus_people(_ids uuid[])
RETURNS TABLE(id uuid, full_name text, username text, branch text, year smallint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT p.id, p.full_name, p.username, p.branch, p.year FROM public.profiles p
  WHERE p.id = ANY(_ids) AND p.college_id = public.my_college()
$$;

CREATE OR REPLACE FUNCTION public.are_connected(_other uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM public.connections c WHERE c.status = 'accepted'
    AND ((c.requester_id = auth.uid() AND c.addressee_id = _other) OR (c.addressee_id = auth.uid() AND c.requester_id = _other)))
$$;

CREATE TABLE public.posts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  author_id uuid NOT NULL DEFAULT auth.uid() REFERENCES public.profiles(id) ON DELETE CASCADE,
  college_id uuid NOT NULL DEFAULT public.my_college() REFERENCES public.colleges(id),
  body text NOT NULL CHECK (char_length(body) BETWEEN 1 AND 2000),
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, DELETE ON public.posts TO authenticated;
GRANT ALL ON public.posts TO service_role;
ALTER TABLE public.posts ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Campus reads posts" ON public.posts FOR SELECT TO authenticated USING (college_id = public.my_college());
CREATE POLICY "Write own posts" ON public.posts FOR INSERT TO authenticated WITH CHECK (author_id = auth.uid() AND college_id = public.my_college());
CREATE POLICY "Delete own posts" ON public.posts FOR DELETE TO authenticated USING (author_id = auth.uid());

CREATE TABLE public.post_likes (
  post_id uuid NOT NULL REFERENCES public.posts(id) ON DELETE CASCADE,
  user_id uuid NOT NULL DEFAULT auth.uid() REFERENCES public.profiles(id) ON DELETE CASCADE,
  PRIMARY KEY (post_id, user_id)
);
GRANT SELECT, INSERT, DELETE ON public.post_likes TO authenticated;
GRANT ALL ON public.post_likes TO service_role;
ALTER TABLE public.post_likes ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Read likes" ON public.post_likes FOR SELECT TO authenticated USING (EXISTS (SELECT 1 FROM public.posts p WHERE p.id = post_id));
CREATE POLICY "Like" ON public.post_likes FOR INSERT TO authenticated WITH CHECK (user_id = auth.uid() AND EXISTS (SELECT 1 FROM public.posts p WHERE p.id = post_id));
CREATE POLICY "Unlike" ON public.post_likes FOR DELETE TO authenticated USING (user_id = auth.uid());

CREATE TABLE public.post_comments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  post_id uuid NOT NULL REFERENCES public.posts(id) ON DELETE CASCADE,
  author_id uuid NOT NULL DEFAULT auth.uid() REFERENCES public.profiles(id) ON DELETE CASCADE,
  body text NOT NULL CHECK (char_length(body) BETWEEN 1 AND 1000),
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, DELETE ON public.post_comments TO authenticated;
GRANT ALL ON public.post_comments TO service_role;
ALTER TABLE public.post_comments ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Read comments" ON public.post_comments FOR SELECT TO authenticated USING (EXISTS (SELECT 1 FROM public.posts p WHERE p.id = post_id));
CREATE POLICY "Comment" ON public.post_comments FOR INSERT TO authenticated WITH CHECK (author_id = auth.uid() AND EXISTS (SELECT 1 FROM public.posts p WHERE p.id = post_id));
CREATE POLICY "Delete own comment" ON public.post_comments FOR DELETE TO authenticated USING (author_id = auth.uid());

CREATE TABLE public.messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sender_id uuid NOT NULL DEFAULT auth.uid() REFERENCES public.profiles(id) ON DELETE CASCADE,
  recipient_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  body text NOT NULL CHECK (char_length(body) BETWEEN 1 AND 4000),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX messages_pair_idx ON public.messages (sender_id, recipient_id, created_at);
GRANT SELECT, INSERT ON public.messages TO authenticated;
GRANT ALL ON public.messages TO service_role;
ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Participants read" ON public.messages FOR SELECT TO authenticated USING (auth.uid() IN (sender_id, recipient_id));
CREATE POLICY "Message connections" ON public.messages FOR INSERT TO authenticated WITH CHECK (sender_id = auth.uid() AND public.are_connected(recipient_id));
ALTER PUBLICATION supabase_realtime ADD TABLE public.messages;

CREATE TABLE public.groups (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  college_id uuid NOT NULL DEFAULT public.my_college() REFERENCES public.colleges(id),
  kind text NOT NULL CHECK (kind IN ('community','project','study')),
  name text NOT NULL CHECK (char_length(name) BETWEEN 2 AND 80),
  description text CHECK (char_length(description) <= 1000),
  tags text[] NOT NULL DEFAULT '{}',
  created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.groups TO authenticated;
GRANT ALL ON public.groups TO service_role;
ALTER TABLE public.groups ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Campus reads groups" ON public.groups FOR SELECT TO authenticated USING (college_id = public.my_college());
CREATE POLICY "Create groups" ON public.groups FOR INSERT TO authenticated WITH CHECK (created_by = auth.uid() AND college_id = public.my_college());
CREATE POLICY "Owner edits group" ON public.groups FOR UPDATE TO authenticated USING (created_by = auth.uid()) WITH CHECK (created_by = auth.uid() AND college_id = public.my_college());
CREATE POLICY "Owner deletes group" ON public.groups FOR DELETE TO authenticated USING (created_by = auth.uid());

CREATE TABLE public.group_members (
  group_id uuid NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
  user_id uuid NOT NULL DEFAULT auth.uid() REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (group_id, user_id)
);
GRANT SELECT, INSERT, DELETE ON public.group_members TO authenticated;
GRANT ALL ON public.group_members TO service_role;
ALTER TABLE public.group_members ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Read members" ON public.group_members FOR SELECT TO authenticated USING (EXISTS (SELECT 1 FROM public.groups g WHERE g.id = group_id));
CREATE POLICY "Join" ON public.group_members FOR INSERT TO authenticated WITH CHECK (user_id = auth.uid() AND EXISTS (SELECT 1 FROM public.groups g WHERE g.id = group_id));
CREATE POLICY "Leave" ON public.group_members FOR DELETE TO authenticated USING (user_id = auth.uid());

CREATE TABLE public.events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  college_id uuid NOT NULL DEFAULT public.my_college() REFERENCES public.colleges(id),
  title text NOT NULL CHECK (char_length(title) BETWEEN 2 AND 120),
  description text CHECK (char_length(description) <= 2000),
  location text,
  starts_at timestamptz NOT NULL,
  created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.events TO authenticated;
GRANT ALL ON public.events TO service_role;
ALTER TABLE public.events ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Campus reads events" ON public.events FOR SELECT TO authenticated USING (college_id = public.my_college());
CREATE POLICY "Create events" ON public.events FOR INSERT TO authenticated WITH CHECK (created_by = auth.uid() AND college_id = public.my_college());
CREATE POLICY "Owner edits event" ON public.events FOR UPDATE TO authenticated USING (created_by = auth.uid()) WITH CHECK (created_by = auth.uid() AND college_id = public.my_college());
CREATE POLICY "Owner deletes event" ON public.events FOR DELETE TO authenticated USING (created_by = auth.uid());

CREATE TABLE public.event_rsvps (
  event_id uuid NOT NULL REFERENCES public.events(id) ON DELETE CASCADE,
  user_id uuid NOT NULL DEFAULT auth.uid() REFERENCES public.profiles(id) ON DELETE CASCADE,
  PRIMARY KEY (event_id, user_id)
);
GRANT SELECT, INSERT, DELETE ON public.event_rsvps TO authenticated;
GRANT ALL ON public.event_rsvps TO service_role;
ALTER TABLE public.event_rsvps ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Read rsvps" ON public.event_rsvps FOR SELECT TO authenticated USING (EXISTS (SELECT 1 FROM public.events e WHERE e.id = event_id));
CREATE POLICY "RSVP" ON public.event_rsvps FOR INSERT TO authenticated WITH CHECK (user_id = auth.uid() AND EXISTS (SELECT 1 FROM public.events e WHERE e.id = event_id));
CREATE POLICY "Un-RSVP" ON public.event_rsvps FOR DELETE TO authenticated USING (user_id = auth.uid());
-- ===== 0002_india_colleges =====
-- Expand the Indian college directory. The final 0006 migration below disables
-- automatic acceptance for domains that are not in the administrator-seeded list.

-- Major IITs
INSERT INTO public.colleges (name, short_name, city, domain) VALUES
 ('Indian Institute of Technology Madras', 'IIT Madras', 'Chennai', 'iitm.ac.in'),
 ('Indian Institute of Technology Kanpur', 'IIT Kanpur', 'Kanpur', 'iitk.ac.in'),
 ('Indian Institute of Technology Roorkee', 'IIT Roorkee', 'Roorkee', 'iitr.ac.in'),
 ('Indian Institute of Technology Guwahati', 'IIT Guwahati', 'Guwahati', 'iitg.ac.in'),
 ('Indian Institute of Technology Hyderabad', 'IIT Hyderabad', 'Hyderabad', 'iith.ac.in'),
 ('Indian Institute of Technology Indore', 'IIT Indore', 'Indore', 'iiti.ac.in'),
 ('Indian Institute of Technology BHU', 'IIT BHU', 'Varanasi', 'iitbhu.ac.in'),
 ('Indian Institute of Technology Ropar', 'IIT Ropar', 'Ropar', 'iitrpr.ac.in'),
 ('Indian Institute of Technology Mandi', 'IIT Mandi', 'Mandi', 'iitmandi.ac.in'),
 ('Indian Institute of Technology Gandhinagar', 'IIT Gandhinagar', 'Gandhinagar', 'iitgn.ac.in'),
 ('Indian Institute of Technology Jodhpur', 'IIT Jodhpur', 'Jodhpur', 'iitj.ac.in'),
 ('Indian Institute of Technology Patna', 'IIT Patna', 'Patna', 'iitp.ac.in'),
 ('Indian Institute of Technology Bhubaneswar', 'IIT Bhubaneswar', 'Bhubaneswar', 'iitbbs.ac.in'),
 ('Indian Institute of Technology Tirupati', 'IIT Tirupati', 'Tirupati', 'iittp.ac.in'),
 ('Indian Institute of Technology Palakkad', 'IIT Palakkad', 'Palakkad', 'iitpkd.ac.in'),
 ('Indian Institute of Technology Dhanbad', 'IIT ISM Dhanbad', 'Dhanbad', 'iitism.ac.in'),
 ('Indian Institute of Technology Jammu', 'IIT Jammu', 'Jammu', 'iitjammu.ac.in'),
 ('Indian Institute of Technology Bhilai', 'IIT Bhilai', 'Bhilai', 'iitbhilai.ac.in'),
 ('Indian Institute of Technology Goa', 'IIT Goa', 'Goa', 'iitgoa.ac.in'),
 ('Indian Institute of Technology Dharwad', 'IIT Dharwad', 'Dharwad', 'iitdh.ac.in')
ON CONFLICT (domain) DO NOTHING;

-- NITs
INSERT INTO public.colleges (name, short_name, city, domain) VALUES
 ('National Institute of Technology Trichy', 'NIT Trichy', 'Tiruchirappalli', 'nitt.edu'),
 ('National Institute of Technology Karnataka', 'NITK Surathkal', 'Surathkal', 'nitk.edu.in'),
 ('National Institute of Technology Warangal', 'NIT Warangal', 'Warangal', 'nitw.ac.in'),
 ('National Institute of Technology Calicut', 'NIT Calicut', 'Calicut', 'nitc.ac.in'),
 ('National Institute of Technology Rourkela', 'NIT Rourkela', 'Rourkela', 'nitrkl.ac.in'),
 ('National Institute of Technology Durgapur', 'NIT Durgapur', 'Durgapur', 'nitdgp.ac.in'),
 ('National Institute of Technology Kurukshetra', 'NIT Kurukshetra', 'Kurukshetra', 'nitkkr.ac.in'),
 ('National Institute of Technology Jaipur', 'MNIT Jaipur', 'Jaipur', 'mnit.ac.in'),
 ('National Institute of Technology Allahabad', 'MNNIT Allahabad', 'Prayagraj', 'mnnit.ac.in'),
 ('National Institute of Technology Bhopal', 'MANIT Bhopal', 'Bhopal', 'manit.ac.in'),
 ('National Institute of Technology Jalandhar', 'NIT Jalandhar', 'Jalandhar', 'nitj.ac.in'),
 ('National Institute of Technology Hamirpur', 'NIT Hamirpur', 'Hamirpur', 'nith.ac.in'),
 ('National Institute of Technology Jamshedpur', 'NIT Jamshedpur', 'Jamshedpur', 'nitjsr.ac.in'),
 ('National Institute of Technology Patna', 'NIT Patna', 'Patna', 'nitp.ac.in'),
 ('National Institute of Technology Raipur', 'NIT Raipur', 'Raipur', 'nitrr.ac.in'),
 ('National Institute of Technology Silchar', 'NIT Silchar', 'Silchar', 'nits.ac.in'),
 ('National Institute of Technology Srinagar', 'NIT Srinagar', 'Srinagar', 'nitsri.ac.in'),
 ('National Institute of Technology Agartala', 'NIT Agartala', 'Agartala', 'nita.ac.in'),
 ('National Institute of Technology Meghalaya', 'NIT Meghalaya', 'Shillong', 'nitm.ac.in'),
 ('National Institute of Technology Goa', 'NIT Goa', 'Goa', 'nitgoa.ac.in'),
 ('National Institute of Technology Puducherry', 'NIT Puducherry', 'Puducherry', 'nitpy.ac.in'),
 ('National Institute of Technology Delhi', 'NIT Delhi', 'New Delhi', 'nitdelhi.ac.in'),
 ('National Institute of Technology Uttarakhand', 'NIT Uttarakhand', 'Srinagar Garhwal', 'nituk.ac.in'),
 ('National Institute of Technology Andhra Pradesh', 'NIT Andhra', 'Tadepalligudem', 'nitandhra.ac.in')
ON CONFLICT (domain) DO NOTHING;

-- IIITs
INSERT INTO public.colleges (name, short_name, city, domain) VALUES
 ('International Institute of Information Technology Hyderabad', 'IIIT Hyderabad', 'Hyderabad', 'iiit.ac.in'),
 ('Indian Institute of Information Technology Allahabad', 'IIIT Allahabad', 'Prayagraj', 'iiita.ac.in'),
 ('ABV Indian Institute of Information Technology and Management', 'ABV-IIITM Gwalior', 'Gwalior', 'iiitm.ac.in'),
 ('Indian Institute of Information Technology Design and Manufacturing Kancheepuram', 'IIITDM Kancheepuram', 'Chennai', 'iiitdm.ac.in'),
 ('Indian Institute of Information Technology Design and Manufacturing Jabalpur', 'IIITDM Jabalpur', 'Jabalpur', 'iiitdmj.ac.in'),
 ('Indian Institute of Information Technology Bangalore', 'IIIT Bangalore', 'Bengaluru', 'iiitb.ac.in'),
 ('Indian Institute of Information Technology Guwahati', 'IIIT Guwahati', 'Guwahati', 'iiitg.ac.in'),
 ('Indian Institute of Information Technology Delhi', 'IIIT Delhi', 'New Delhi', 'iiitd.ac.in'),
 ('Indian Institute of Information Technology Lucknow', 'IIIT Lucknow', 'Lucknow', 'iiitl.ac.in'),
 ('Indian Institute of Information Technology Pune', 'IIIT Pune', 'Pune', 'iiitp.ac.in'),
 ('Indian Institute of Information Technology Kota', 'IIIT Kota', 'Kota', 'iiitkota.ac.in'),
 ('Indian Institute of Information Technology Una', 'IIIT Una', 'Una', 'iiitu.ac.in'),
 ('Indian Institute of Information Technology Sri City', 'IIIT Sri City', 'Sri City', 'iiits.ac.in'),
 ('Indian Institute of Information Technology Vadodara', 'IIIT Vadodara', 'Vadodara', 'iiitvadodara.ac.in'),
 ('Indian Institute of Information Technology Kalyani', 'IIIT Kalyani', 'Kalyani', 'iiitkalyani.ac.in'),
 ('Indian Institute of Information Technology Nagpur', 'IIIT Nagpur', 'Nagpur', 'iiitn.ac.in'),
 ('Indian Institute of Information Technology Ranchi', 'IIIT Ranchi', 'Ranchi', 'iiitranchi.ac.in'),
 ('Indian Institute of Information Technology Bhagalpur', 'IIIT Bhagalpur', 'Bhagalpur', 'iiitbh.ac.in'),
 ('Indian Institute of Information Technology Bhopal', 'IIIT Bhopal', 'Bhopal', 'iiitbhopal.ac.in'),
 ('Indian Institute of Information Technology Surat', 'IIIT Surat', 'Surat', 'iiitsurat.ac.in'),
 ('Indian Institute of Information Technology Agartala', 'IIIT Agartala', 'Agartala', 'iiitagartala.ac.in'),
 ('Indian Institute of Information Technology Dharwad', 'IIIT Dharwad', 'Dharwad', 'iiitdwd.ac.in'),
 ('Indian Institute of Information Technology Kottayam', 'IIIT Kottayam', 'Kottayam', 'iiitkottayam.ac.in'),
 ('Indian Institute of Information Technology Manipur', 'IIIT Manipur', 'Imphal', 'iiitmanipur.ac.in'),
 ('Indian Institute of Information Technology Tiruchirappalli', 'IIIT Trichy', 'Tiruchirappalli', 'iiitt.ac.in'),
 ('Indian Institute of Information Technology Sonepat', 'IIIT Sonepat', 'Sonepat', 'iiitsonepat.ac.in')
ON CONFLICT (domain) DO NOTHING;

-- IISc, IISERs, NISER, ISI, etc.
INSERT INTO public.colleges (name, short_name, city, domain) VALUES
 ('Indian Institute of Science', 'IISc Bangalore', 'Bengaluru', 'iisc.ac.in'),
 ('Indian Institute of Science Education and Research Pune', 'IISER Pune', 'Pune', 'iiserpune.ac.in'),
 ('Indian Institute of Science Education and Research Kolkata', 'IISER Kolkata', 'Kolkata', 'iiserkol.ac.in'),
 ('Indian Institute of Science Education and Research Mohali', 'IISER Mohali', 'Mohali', 'iisermohali.ac.in'),
 ('Indian Institute of Science Education and Research Bhopal', 'IISER Bhopal', 'Bhopal', 'iiserb.ac.in'),
 ('Indian Institute of Science Education and Research Thiruvananthapuram', 'IISER TVM', 'Thiruvananthapuram', 'iisertvm.ac.in'),
 ('Indian Institute of Science Education and Research Tirupati', 'IISER Tirupati', 'Tirupati', 'iisertirupati.ac.in'),
 ('Indian Institute of Science Education and Research Berhampur', 'IISER Berhampur', 'Berhampur', 'iiserbpr.ac.in'),
 ('National Institute of Science Education and Research', 'NISER', 'Bhubaneswar', 'niser.ac.in'),
 ('Indian Statistical Institute', 'ISI Kolkata', 'Kolkata', 'isical.ac.in'),
 ('Indian Statistical Institute Bangalore', 'ISI Bangalore', 'Bengaluru', 'isibang.ac.in'),
 ('Indian Statistical Institute Delhi', 'ISI Delhi', 'New Delhi', 'isid.ac.in')
ON CONFLICT (domain) DO NOTHING;

-- Central & major state universities
INSERT INTO public.colleges (name, short_name, city, domain) VALUES
 ('University of Delhi', 'DU', 'New Delhi', 'du.ac.in'),
 ('Jawaharlal Nehru University', 'JNU', 'New Delhi', 'jnu.ac.in'),
 ('Banaras Hindu University', 'BHU', 'Varanasi', 'bhu.ac.in'),
 ('University of Hyderabad', 'UoH', 'Hyderabad', 'uohyd.ac.in'),
 ('University of Mumbai', 'Mumbai University', 'Mumbai', 'mu.ac.in'),
 ('University of Calcutta', 'Calcutta University', 'Kolkata', 'caluniv.ac.in'),
 ('University of Madras', 'Madras University', 'Chennai', 'unom.ac.in'),
 ('Anna University', 'Anna University', 'Chennai', 'annauniv.edu'),
 ('Aligarh Muslim University', 'AMU', 'Aligarh', 'amu.ac.in'),
 ('Jamia Millia Islamia', 'JMI', 'New Delhi', 'jmi.ac.in'),
 ('Panjab University', 'PU', 'Chandigarh', 'puchd.ac.in'),
 ('Osmania University', 'OU', 'Hyderabad', 'osmania.ac.in'),
 ('Savitribai Phule Pune University', 'SPPU', 'Pune', 'unipune.ac.in'),
 ('University of Rajasthan', 'UOR', 'Jaipur', 'uniraj.ac.in'),
 ('Gujarat University', 'GU', 'Ahmedabad', 'gujaratuniversity.ac.in'),
 ('Andhra University', 'AU', 'Visakhapatnam', 'andhrauniversity.edu.in'),
 ('Bangalore University', 'BU', 'Bengaluru', 'bangaloreuniversity.ac.in'),
 ('University of Kerala', 'Kerala University', 'Thiruvananthapuram', 'keralauniversity.ac.in'),
 ('Cochin University of Science and Technology', 'CUSAT', 'Kochi', 'cusat.ac.in'),
 ('University of Mysore', 'UoM', 'Mysuru', 'uni-mysore.ac.in'),
 ('Visvesvaraya Technological University', 'VTU', 'Belagavi', 'vtu.ac.in'),
 ('Jawaharlal Nehru Technological University Hyderabad', 'JNTUH', 'Hyderabad', 'jntuh.ac.in'),
 ('Jawaharlal Nehru Technological University Kakinada', 'JNTUK', 'Kakinada', 'jntuk.edu.in'),
 ('Maulana Abul Kalam Azad University of Technology', 'MAKAUT', 'Kolkata', 'makautwb.ac.in'),
 ('West Bengal University of Technology', 'WBUT', 'Kolkata', 'wbut.ac.in'),
 ('Guru Gobind Singh Indraprastha University', 'IPU', 'New Delhi', 'ipu.ac.in'),
 ('Ambedkar University Delhi', 'AUD', 'New Delhi', 'aud.ac.in'),
 ('Indira Gandhi National Open University', 'IGNOU', 'New Delhi', 'ignou.ac.in'),
 ('Tata Institute of Social Sciences', 'TISS', 'Mumbai', 'tiss.edu'),
 ('Tata Institute of Fundamental Research', 'TIFR', 'Mumbai', 'tifr.res.in')
ON CONFLICT (domain) DO NOTHING;

-- Engineering / private / other well-known
INSERT INTO public.colleges (name, short_name, city, domain) VALUES
 ('BITS Pilani', 'BITS Pilani', 'Pilani', 'bits-pilani.ac.in'),
 ('BITS Goa', 'BITS Goa', 'Goa', 'goa.bits-pilani.ac.in'),
 ('BITS Hyderabad', 'BITS Hyderabad', 'Hyderabad', 'hyderabad.bits-pilani.ac.in'),
 ('Birla Institute of Technology Mesra', 'BIT Mesra', 'Ranchi', 'bitmesra.ac.in'),
 ('Vellore Institute of Technology', 'VIT', 'Vellore', 'vit.ac.in'),
 ('VIT Chennai', 'VIT Chennai', 'Chennai', 'vitchennai.ac.in'),
 ('VIT Bhopal', 'VIT Bhopal', 'Bhopal', 'vitbhopal.ac.in'),
 ('VIT AP', 'VIT AP', 'Amaravati', 'vitap.ac.in'),
 ('SRM Institute of Science and Technology', 'SRM', 'Chennai', 'srmist.edu.in'),
 ('Manipal Academy of Higher Education', 'Manipal', 'Manipal', 'manipal.edu'),
 ('Amrita Vishwa Vidyapeetham', 'Amrita', 'Coimbatore', 'amrita.edu'),
 ('Thapar Institute of Engineering and Technology', 'Thapar', 'Patiala', 'thapar.edu'),
 ('PES University', 'PES', 'Bengaluru', 'pes.edu'),
 ('RV College of Engineering', 'RVCE', 'Bengaluru', 'rvce.edu.in'),
 ('BMS College of Engineering', 'BMSCE', 'Bengaluru', 'bmsce.ac.in'),
 ('College of Engineering Pune', 'COEP', 'Pune', 'coep.org.in'),
 ('Veermata Jijabai Technological Institute', 'VJTI', 'Mumbai', 'vjti.ac.in'),
 ('College of Engineering Guindy', 'CEG', 'Chennai', 'annauniv.edu'),
 ('PSG College of Technology', 'PSG Tech', 'Coimbatore', 'psgtech.ac.in'),
 ('National Institute of Technology Kurukshetra Alumni', 'NITKKR', 'Kurukshetra', 'nitkkr.ac.in'),
 ('Indian Institute of Management Ahmedabad', 'IIM Ahmedabad', 'Ahmedabad', 'iima.ac.in'),
 ('Indian Institute of Management Bangalore', 'IIM Bangalore', 'Bengaluru', 'iimb.ac.in'),
 ('Indian Institute of Management Calcutta', 'IIM Calcutta', 'Kolkata', 'iimcal.ac.in'),
 ('Indian Institute of Management Lucknow', 'IIM Lucknow', 'Lucknow', 'iiml.ac.in'),
 ('Indian Institute of Management Indore', 'IIM Indore', 'Indore', 'iimidr.ac.in'),
 ('Indian Institute of Management Kozhikode', 'IIM Kozhikode', 'Kozhikode', 'iimk.ac.in'),
 ('XLRI Jamshedpur', 'XLRI', 'Jamshedpur', 'xlri.ac.in'),
 ('Faculty of Management Studies Delhi', 'FMS Delhi', 'New Delhi', 'fms.edu'),
 ('Netaji Subhas University of Technology', 'NSUT', 'New Delhi', 'nsut.ac.in'),
 ('Indraprastha Institute of Information Technology Delhi', 'IIITD', 'New Delhi', 'iiitd.ac.in'),
 ('Jamia Hamdard', 'Jamia Hamdard', 'New Delhi', 'jamiahamdard.ac.in'),
 ('Symbiosis International University', 'SIU', 'Pune', 'siu.edu.in'),
 ('Christ University', 'Christ', 'Bengaluru', 'christuniversity.in'),
 ('Ashoka University', 'Ashoka', 'Sonipat', 'ashoka.edu.in'),
 ('Shiv Nadar University', 'SNU', 'Greater Noida', 'snu.edu.in'),
 ('Kalinga Institute of Industrial Technology', 'KIIT', 'Bhubaneswar', 'kiit.ac.in'),
 ('Siksha O Anusandhan', 'SOA', 'Bhubaneswar', 'soa.ac.in'),
 ('Lovely Professional University', 'LPU', 'Phagwara', 'lpu.co.in'),
 ('Chandigarh University', 'CU', 'Mohali', 'cuchd.in'),
 ('Amity University Noida', 'Amity', 'Noida', 'amity.edu'),
 ('Graphic Era University', 'GEU', 'Dehradun', 'geu.ac.in'),
 ('UPES Dehradun', 'UPES', 'Dehradun', 'ddn.upes.ac.in'),
 ('Nirma University', 'Nirma', 'Ahmedabad', 'nirmauni.ac.in'),
 ('DAIICT Gandhinagar', 'DAIICT', 'Gandhinagar', 'daiict.ac.in'),
 ('LNMIIT Jaipur', 'LNMIIT', 'Jaipur', 'lnmiit.ac.in'),
 ('IIITM Gwalior', 'IIITM', 'Gwalior', 'iiitm.ac.in'),
 ('Harcourt Butler Technical University', 'HBTU', 'Kanpur', 'hbtu.ac.in'),
 ('Jadavpur University', 'JU', 'Kolkata', 'jaduniv.edu.in'),
 ('Presidency University Kolkata', 'Presidency', 'Kolkata', 'presiuniv.ac.in'),
 ('St. Xavier''s College Kolkata', 'St Xaviers Kolkata', 'Kolkata', 'sxccal.edu'),
 ('Loyola College Chennai', 'Loyola', 'Chennai', 'loyolacollege.edu'),
 ('St. Stephen''s College Delhi', 'St Stephens', 'New Delhi', 'ststephens.edu'),
 ('Hindu College Delhi', 'Hindu College', 'New Delhi', 'hinducollege.ac.in'),
 ('Miranda House Delhi', 'Miranda House', 'New Delhi', 'mirandahouse.ac.in'),
 ('Lady Shri Ram College', 'LSR', 'New Delhi', 'lsr.edu.in'),
 ('Sri Venkateswara College Delhi', 'SVC', 'New Delhi', 'svc.ac.in'),
 ('Hansraj College Delhi', 'Hansraj', 'New Delhi', 'hansrajcollege.ac.in'),
 ('Ramjas College Delhi', 'Ramjas', 'New Delhi', 'ramjas.du.ac.in'),
 ('Kirori Mal College Delhi', 'KMC', 'New Delhi', 'kmcollege.ac.in'),
 ('Gargi College Delhi', 'Gargi', 'New Delhi', 'gargicollege.in'),
 ('Shaheed Sukhdev College of Business Studies', 'SSCBS', 'New Delhi', 'sscbsdu.ac.in'),
 ('All India Institute of Medical Sciences Delhi', 'AIIMS Delhi', 'New Delhi', 'aiims.edu'),
 ('Christian Medical College Vellore', 'CMC Vellore', 'Vellore', 'cmcvellore.ac.in'),
 ('Armed Forces Medical College', 'AFMC', 'Pune', 'afmc.nic.in'),
 ('JIPMER Puducherry', 'JIPMER', 'Puducherry', 'jipmer.edu.in'),
 ('King George''s Medical University', 'KGMU', 'Lucknow', 'kgmu.org'),
 ('Maulana Azad Medical College', 'MAMC', 'New Delhi', 'mamc.ac.in'),
 ('Lady Hardinge Medical College', 'LHMC', 'New Delhi', 'lhmc-hosp.gov.in'),
 ('Institute of Chemical Technology Mumbai', 'ICT Mumbai', 'Mumbai', 'ictmumbai.edu.in'),
 ('Institute of Technology Nirma University', 'ITNU', 'Ahmedabad', 'nirmauni.ac.in'),
 ('Sardar Vallabhbhai National Institute of Technology', 'SVNIT', 'Surat', 'svnit.ac.in'),
 ('Visvesvaraya National Institute of Technology', 'VNIT', 'Nagpur', 'vnit.ac.in'),
 ('Motilal Nehru National Institute of Technology', 'MNNIT', 'Prayagraj', 'mnnit.ac.in'),
 ('Malaviya National Institute of Technology', 'MNIT', 'Jaipur', 'mnit.ac.in')
ON CONFLICT (domain) DO NOTHING;

-- Resolve / auto-create college for any Indian academic email domain
CREATE OR REPLACE FUNCTION public.college_for_email(_email text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  d text := lower(split_part(_email, '@', 2));
  found uuid;
  pretty text;
BEGIN
  IF d IS NULL OR d = '' THEN
    RETURN NULL;
  END IF;

  -- Exact or parent-domain match (longest domain wins)
  SELECT c.id INTO found
  FROM public.colleges c
  WHERE d = c.domain OR d LIKE '%.' || c.domain
  ORDER BY length(c.domain) DESC
  LIMIT 1;

  IF found IS NOT NULL THEN
    RETURN found;
  END IF;

  -- Auto-accept official Indian academic TLDs
  IF d LIKE '%.ac.in'
     OR d LIKE '%.edu.in'
     OR d LIKE '%.res.in'
     OR d LIKE '%.ernet.in'
     OR d LIKE '%.nic.in'
  THEN
    pretty := initcap(replace(split_part(d, '.', 1), '-', ' '));

    INSERT INTO public.colleges (name, short_name, city, domain)
    VALUES (
      pretty || ' (auto)',
      upper(split_part(d, '.', 1)),
      NULL,
      d
    )
    ON CONFLICT (domain) DO UPDATE SET domain = EXCLUDED.domain
    RETURNING id INTO found;

    RETURN found;
  END IF;

  RETURN NULL;
END;
$$;

-- Client-callable helper used at signup to show college name
CREATE OR REPLACE FUNCTION public.lookup_college_for_email(_email text)
RETURNS TABLE (id uuid, name text, short_name text, domain text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  cid uuid;
BEGIN
  cid := public.college_for_email(_email);
  IF cid IS NULL THEN
    RETURN;
  END IF;
  RETURN QUERY
    SELECT c.id, c.name, c.short_name, c.domain
    FROM public.colleges c
    WHERE c.id = cid;
END;
$$;

GRANT EXECUTE ON FUNCTION public.college_for_email(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.lookup_college_for_email(text) TO anon, authenticated;

-- ===== 0003_private_universities =====
-- Major private / deemed universities in India
INSERT INTO public.colleges (name, short_name, city, domain) VALUES
 ('Amity University Noida', 'Amity Noida', 'Noida', 'amity.edu'),
 ('Lovely Professional University', 'LPU', 'Phagwara', 'lpu.co.in'),
 ('Lovely Professional University', 'LPU', 'Phagwara', 'lpu.in'),
 ('Chandigarh University', 'CU', 'Mohali', 'cuchd.in'),
 ('Sharda University', 'Sharda', 'Greater Noida', 'sharda.ac.in'),
 ('Galgotias University', 'Galgotias', 'Greater Noida', 'galgotiasuniversity.edu.in'),
 ('GLA University', 'GLA', 'Mathura', 'gla.ac.in'),
 ('Bennett University', 'Bennett', 'Greater Noida', 'bennett.edu.in'),
 ('Shiv Nadar University', 'SNU', 'Greater Noida', 'snu.edu.in'),
 ('Ashoka University', 'Ashoka', 'Sonipat', 'ashoka.edu.in'),
 ('O.P. Jindal Global University', 'JGU', 'Sonipat', 'jgu.edu.in'),
 ('UPES Dehradun', 'UPES', 'Dehradun', 'upes.ac.in'),
 ('Graphic Era University', 'GEU', 'Dehradun', 'geu.ac.in'),
 ('DIT University', 'DIT', 'Dehradun', 'dituniversity.edu.in'),
 ('Shoolini University', 'Shoolini', 'Solan', 'shooliniuniversity.com'),
 ('Chitkara University', 'Chitkara', 'Rajpura', 'chitkara.edu.in'),
 ('BML Munjal University', 'BMU', 'Gurugram', 'bmu.edu.in'),
 ('Manav Rachna University', 'MRU', 'Faridabad', 'mru.edu.in'),
 ('Parul University', 'Parul', 'Vadodara', 'paruluniversity.ac.in'),
 ('Nirma University', 'Nirma', 'Ahmedabad', 'nirmauni.ac.in'),
 ('Ahmedabad University', 'Ahmedabad Univ', 'Ahmedabad', 'ahduni.edu.in'),
 ('MIT World Peace University', 'MIT-WPU', 'Pune', 'mitwpu.edu.in'),
 ('FLAME University', 'FLAME', 'Pune', 'flame.edu.in'),
 ('NMIMS University', 'NMIMS', 'Mumbai', 'nmims.edu'),
 ('Christ University', 'Christ', 'Bengaluru', 'christuniversity.in'),
 ('Jain University', 'Jain', 'Bengaluru', 'jainuniversity.ac.in'),
 ('REVA University', 'REVA', 'Bengaluru', 'reva.edu.in'),
 ('Alliance University', 'Alliance', 'Bengaluru', 'alliance.edu.in'),
 ('Azim Premji University', 'APU', 'Bengaluru', 'azimpremjiuniversity.edu.in'),
 ('Manipal Academy of Higher Education', 'MAHE', 'Manipal', 'manipal.edu'),
 ('Amrita Vishwa Vidyapeetham', 'Amrita', 'Coimbatore', 'amrita.edu'),
 ('Vellore Institute of Technology', 'VIT', 'Vellore', 'vit.ac.in'),
 ('VIT Student', 'VIT', 'Vellore', 'vitstudent.ac.in'),
 ('SRM Institute of Science and Technology', 'SRMIST', 'Chennai', 'srmist.edu.in'),
 ('Sathyabama Institute', 'Sathyabama', 'Chennai', 'sathyabama.ac.in'),
 ('KL University', 'KL University', 'Vijayawada', 'kluniversity.in'),
 ('GITAM University', 'GITAM', 'Visakhapatnam', 'gitam.edu'),
 ('KIIT University', 'KIIT', 'Bhubaneswar', 'kiit.ac.in'),
 ('SOA University', 'SOA', 'Bhubaneswar', 'soa.ac.in'),
 ('XIM University', 'XIM', 'Bhubaneswar', 'xim.edu.in'),
 ('Krea University', 'Krea', 'Sri City', 'krea.edu.in'),
 ('Mahindra University', 'Mahindra Univ', 'Hyderabad', 'mahindrauniversity.edu.in'),
 ('Woxsen University', 'Woxsen', 'Hyderabad', 'woxsen.edu.in'),
 ('Jaypee Institute of Information Technology', 'JIIT', 'Noida', 'jiit.ac.in'),
 ('Jaypee University of Information Technology', 'JUIT', 'Solan', 'juit.ac.in'),
 ('Integral University', 'Integral', 'Lucknow', 'iul.ac.in'),
 ('Teerthanker Mahaveer University', 'TMU', 'Moradabad', 'tmu.ac.in'),
 ('Sikkim Manipal University', 'SMU', 'Gangtok', 'smu.edu.in'),
 ('Assam Down Town University', 'AdtU', 'Guwahati', 'adtu.in'),
 ('Kaziranga University', 'KU Assam', 'Jorhat', 'kzu.ac.in'),
 ('Adamas University', 'Adamas', 'Kolkata', 'adamasuniversity.ac.in'),
 ('Brainware University', 'Brainware', 'Kolkata', 'brainwareuniversity.ac.in'),
 ('JECRC University', 'JECRC', 'Jaipur', 'jecrcu.edu.in'),
 ('Manipal University Jaipur', 'MUJ', 'Jaipur', 'jaipur.manipal.edu'),
 ('Poornima University', 'Poornima', 'Jaipur', 'poornima.edu.in'),
 ('NIIT University', 'NIIT University', 'Neemrana', 'niituniversity.in'),
 ('GD Goenka University', 'GD Goenka', 'Gurugram', 'gdgoenka.ac.in'),
 ('K.R. Mangalam University', 'KRMU', 'Gurugram', 'krmangalam.edu.in'),
 ('The NorthCap University', 'NCU', 'Gurugram', 'ncuindia.edu'),
 ('Apeejay Stya University', 'Apeejay Stya', 'Gurugram', 'asu.apeejay.edu'),
 ('Thapar Institute of Engineering and Technology', 'Thapar', 'Patiala', 'thapar.edu'),
 ('BITS Pilani', 'BITS Pilani', 'Pilani', 'bits-pilani.ac.in'),
 ('Symbiosis International University', 'SIU', 'Pune', 'siu.edu.in'),
 ('PES University', 'PES', 'Bengaluru', 'pes.edu'),
 ('Dayananda Sagar University', 'DSU', 'Bengaluru', 'dsu.edu.in'),
 ('CMR University', 'CMR', 'Bengaluru', 'cmr.edu.in'),
 ('Presidency University Bangalore', 'Presidency BLR', 'Bengaluru', 'presidencyuniversity.in'),
 ('Hindustan Institute of Technology and Science', 'HITS', 'Chennai', 'hindustanuniv.ac.in'),
 ('Karunya Institute of Technology', 'Karunya', 'Coimbatore', 'karunya.edu'),
 ('Kalasalingam Academy', 'KARE', 'Krishnankoil', 'klu.ac.in'),
 ('SRM University AP', 'SRM AP', 'Amaravati', 'srmap.edu.in'),
 ('VIT AP University', 'VIT AP', 'Amaravati', 'vitap.ac.in'),
 ('VIT Bhopal', 'VIT Bhopal', 'Bhopal', 'vitbhopal.ac.in'),
 ('Centurion University', 'CUTM', 'Paralakhemundi', 'cutm.ac.in'),
 ('Birla Global University', 'BGU', 'Bhubaneswar', 'bgu.ac.in'),
 ('Arka Jain University', 'Arka Jain', 'Jamshedpur', 'arkajainuniversity.ac.in'),
 ('Jagran Lakecity University', 'JLU', 'Bhopal', 'jlu.edu.in'),
 ('LNCT University', 'LNCTU', 'Bhopal', 'lnctu.ac.in'),
 ('MATS University', 'MATS', 'Raipur', 'matsuniversity.ac.in'),
 ('Kalinga University', 'Kalinga Raipur', 'Raipur', 'kalingauniversity.ac.in'),
 ('ICFAI Foundation for Higher Education', 'IFHE', 'Hyderabad', 'ifheindia.org'),
 ('Anurag University', 'Anurag', 'Hyderabad', 'anurag.edu.in'),
 ('Malla Reddy University', 'MRU Hyd', 'Hyderabad', 'mallareddyuniversity.ac.in'),
 ('Noida International University', 'NIU', 'Greater Noida', 'niu.edu.in'),
 ('Invertis University', 'Invertis', 'Bareilly', 'invertisuniversity.ac.in'),
 ('Babu Banarasi Das University', 'BBDU', 'Lucknow', 'bbdu.ac.in'),
 ('Shobhit University', 'Shobhit', 'Meerut', 'shobhituniversity.ac.in'),
 ('Rama University', 'Rama', 'Kanpur', 'ramauniversity.ac.in'),
 ('IFTM University', 'IFTM', 'Moradabad', 'iftmuniversity.ac.in'),
 ('Uttaranchal University', 'UU', 'Dehradun', 'uttaranchaluniversity.ac.in'),
 ('Graphic Era Hill University', 'GEHU', 'Dehradun', 'gehu.ac.in'),
 ('Swami Rama Himalayan University', 'SRHU', 'Dehradun', 'srhu.edu.in'),
 ('Rayat Bahra University', 'Rayat Bahra', 'Mohali', 'rayatbahrauniversity.edu.in'),
 ('CT University', 'CTU', 'Ludhiana', 'ctuniversity.in'),
 ('Desh Bhagat University', 'DBU', 'Mandi Gobindgarh', 'deshbhagatuniversity.in'),
 ('RIMT University', 'RIMT', 'Mandi Gobindgarh', 'rimt.ac.in'),
 ('Ganpat University', 'Ganpat', 'Mehsana', 'ganpatuniversity.ac.in'),
 ('Charusat University', 'CHARUSAT', 'Changa', 'charusat.ac.in'),
 ('Marwadi University', 'Marwadi', 'Rajkot', 'marwadieducation.edu.in'),
 ('RK University', 'RKU', 'Rajkot', 'rku.ac.in'),
 ('Indus University', 'Indus', 'Ahmedabad', 'indusuni.ac.in'),
 ('Pandit Deendayal Energy University', 'PDEU', 'Gandhinagar', 'pdpu.ac.in'),
 ('Somaiya Vidyavihar University', 'Somaiya', 'Mumbai', 'somaiya.edu'),
 ('Dr. D.Y. Patil Vidyapeeth', 'DPU', 'Pune', 'dpu.edu.in'),
 ('Ajeenkya DY Patil University', 'ADYPU', 'Pune', 'adypu.edu.in'),
 ('Vishwakarma University', 'VU Pune', 'Pune', 'vupune.ac.in'),
 ('Sandip University', 'Sandip', 'Nashik', 'sandipuniversity.edu.in'),
 ('Bharati Vidyapeeth', 'BVDU', 'Pune', 'bharatividyapeeth.edu'),
 ('Yenepoya University', 'Yenepoya', 'Mangaluru', 'yenepoya.edu.in'),
 ('Nitte University', 'Nitte', 'Mangaluru', 'nitte.edu.in'),
 ('KLE Technological University', 'KLE Tech', 'Hubballi', 'kletech.ac.in'),
 ('JSS Academy of Higher Education', 'JSS AHER', 'Mysuru', 'jssuni.edu.in'),
 ('Srinivas University', 'Srinivas', 'Mangaluru', 'srinivasuniversity.edu.in'),
 ('Saveetha Institute', 'SIMATS', 'Chennai', 'saveetha.com'),
 ('Vel Tech University', 'Vel Tech', 'Chennai', 'veltech.edu.in'),
 ('Dr. M.G.R. Educational and Research Institute', 'Dr MGR', 'Chennai', 'drmgrdu.ac.in'),
 ('Bharath Institute of Higher Education', 'BIHER', 'Chennai', 'bharathuniv.ac.in'),
 ('Sri Ramachandra Institute', 'SRIHER', 'Chennai', 'sriramachandra.edu.in'),
 ('Vignan University', 'VFSTR', 'Guntur', 'vignan.ac.in'),
 ('ICFAI University Dehradun', 'ICFAI DDN', 'Dehradun', 'iudehradun.edu.in'),
 ('ICFAI University Jaipur', 'ICFAI Jaipur', 'Jaipur', 'iujaipur.edu.in'),
 ('ICFAI University Jharkhand', 'ICFAI JKD', 'Ranchi', 'iujharkhand.edu.in'),
 ('ICFAI University Tripura', 'ICFAI Tripura', 'Agartala', 'iutripura.edu.in'),
 ('ICFAI University Sikkim', 'ICFAI Sikkim', 'Gangtok', 'iusikkim.edu.in'),
 ('Assam Don Bosco University', 'ADBU', 'Guwahati', 'dbuniversity.ac.in'),
 ('University of Science and Technology Meghalaya', 'USTM', 'Ri-Bhoi', 'ustm.ac.in'),
 ('Martin Luther Christian University', 'MLCU', 'Shillong', 'mlcuniv.in'),
 ('JIS University', 'JIS', 'Kolkata', 'jisuniversity.ac.in'),
 ('Techno India University', 'TIU', 'Kolkata', 'technoindiauniversity.ac.in'),
 ('St. Xavier''s University Kolkata', 'SXUK', 'Kolkata', 'sxuk.edu.in'),
 ('Medi-Caps University', 'Medi-Caps', 'Indore', 'medicaps.ac.in'),
 ('SAGE University', 'SAGE', 'Indore', 'sageuniversity.in'),
 ('Oriental University', 'Oriental', 'Indore', 'orientaluniversity.in'),
 ('RKDF University', 'RKDF', 'Bhopal', 'rkdf.ac.in'),
 ('Rabindranath Tagore University', 'RNTU', 'Bhopal', 'rntu.ac.in'),
 ('ITM University Gwalior', 'ITM Gwalior', 'Gwalior', 'itmuniversity.ac.in'),
 ('Amity University Gwalior', 'Amity Gwalior', 'Gwalior', 'gwa.amity.edu'),
 ('Amity University Mumbai', 'Amity Mumbai', 'Mumbai', 'mum.amity.edu'),
 ('Amity University Jaipur', 'Amity Jaipur', 'Jaipur', 'jpr.amity.edu'),
 ('Amity University Haryana', 'Amity Haryana', 'Gurugram', 'ggn.amity.edu'),
 ('Amity University Kolkata', 'Amity Kolkata', 'Kolkata', 'kol.amity.edu'),
 ('Amity University Ranchi', 'Amity Ranchi', 'Ranchi', 'rnc.amity.edu'),
 ('Amity University Raipur', 'Amity Raipur', 'Raipur', 'rpr.amity.edu'),
 ('Amity University Lucknow', 'Amity Lucknow', 'Lucknow', 'lko.amity.edu')
ON CONFLICT (domain) DO NOTHING;

-- ===== 0004_anonymous_chat =====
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

-- ===== 0005_college_directory_completion =====
-- Add every remaining built-in directory domain so lookup always resolves to a real UUID.
INSERT INTO public.colleges (name, short_name, city, domain) VALUES
 ('AIIMS', 'AIIMS', NULL, 'aiims.ac.in'),
 ('Amity University', 'Amity', NULL, 'student.amity.edu'),
 ('Chandigarh University', 'CU', NULL, 'university.cuchd.in'),
 ('O.P. Jindal University Raigarh', 'OPJU', NULL, 'opju.ac.in'),
 ('UPES Dehradun', 'UPES', NULL, 'stu.upes.ac.in'),
 ('Dev Sanskriti Vishwavidyalaya', 'DSVV', NULL, 'dsvv.ac.in'),
 ('Quantum University', 'Quantum', NULL, 'quantumuniversity.edu.in'),
 ('IMS Unison University', 'IMS Unison', NULL, 'iuu.ac'),
 ('Chitkara University Himachal', 'Chitkara HP', NULL, 'chitkarauniversity.edu.in'),
 ('DAV University', 'DAV University', NULL, 'davuniversity.org'),
 ('Sushant University', 'Sushant', NULL, 'sushantuniversity.edu.in'),
 ('Ansal University', 'Ansal', NULL, 'ansaluniversity.edu.in'),
 ('Manav Rachna International Institute', 'MRIIRS', NULL, 'mrei.ac.in'),
 ('Lingaya''s Vidyapeeth', 'Lingaya', NULL, 'lingayasvidyapeeth.edu.in'),
 ('Starex University', 'Starex', NULL, 'starexuniversity.com'),
 ('World University of Design', 'WUD', NULL, 'wud.ac.in'),
 ('IILM University', 'IILM', NULL, 'iilm.edu'),
 ('Jaipur National University', 'JNU Jaipur', NULL, 'jnujaipur.ac.in'),
 ('JK Lakshmipat University', 'JKLU', NULL, 'jklu.edu.in'),
 ('IIS University Jaipur', 'IISU', NULL, 'iisuniv.ac.in'),
 ('NIMS University', 'NIMS', NULL, 'nimsuniversity.org'),
 ('Suresh Gyan Vihar University', 'SGVU', NULL, 'gyanvihar.org'),
 ('Maharishi Arvind University', 'MAU', NULL, 'maujpr.ac.in'),
 ('Vivekananda Global University', 'VGU', NULL, 'vgu.ac.in'),
 ('Mody University', 'Mody', NULL, 'modyuniversity.ac.in'),
 ('Bhagwant University', 'Bhagwant', NULL, 'bhagwantuniversity.ac.in'),
 ('Sunrise University', 'Sunrise', NULL, 'sunriseuniversity.in'),
 ('Pacific University Udaipur', 'Pacific', NULL, 'pacific-university.ac.in'),
 ('Sangam University', 'Sangam', NULL, 'sangamuniversity.ac.in'),
 ('MEWAR University', 'Mewar', NULL, 'mewaruniversity.org'),
 ('Sir Padampat Singhania University', 'SPSU', NULL, 'spsu.ac.in'),
 ('GSFC University', 'GSFCU', NULL, 'gsfcuniversity.ac.in'),
 ('Karnavati University', 'Karnavati', NULL, 'karnavatiuniversity.edu.in'),
 ('Uka Tarsadia University', 'UTU', NULL, 'utu.ac.in'),
 ('Atmiya University', 'Atmiya', NULL, 'atmiyauni.ac.in'),
 ('ITM Vocational University', 'ITM VU', NULL, 'itm.ac.in'),
 ('Silver Oak University', 'Silver Oak', NULL, 'silveroakuni.ac.in'),
 ('TeamLease Skills University', 'TLSU', NULL, 'teamleaseuniversity.ac.in'),
 ('MIT ADT University', 'MIT ADT', NULL, 'mituniversity.edu.in'),
 ('Symbiosis Skills University', 'SSU', NULL, 'ssu.edu.in'),
 ('D.Y. Patil University Navi Mumbai', 'DYPU', NULL, 'dypatil.edu'),
 ('MIT Art Design Technology University', 'MIT ADT', NULL, 'mituniversity.ac.in'),
 ('Spicer Adventist University', 'Spicer', NULL, 'spiceradventistuniversity.ac.in'),
 ('Azim Premji University', 'APU', NULL, 'apu.edu.in'),
 ('MS Ramaiah University', 'MSRIT Univ', NULL, 'msruas.ac.in'),
 ('Garden City University', 'GCU', NULL, 'gardencity.university'),
 ('Kristu Jayanti', 'Kristu Jayanti', NULL, 'kristujayanti.edu.in'),
 ('St Joseph''s University Bangalore', 'SJU', NULL, 'sju.edu.in'),
 ('KLE Academy of Higher Education', 'KAHER', NULL, 'kledeemeduniversity.edu.in'),
 ('Sri Siddhartha Academy of Higher Education', 'SSAHE', NULL, 'sahe.in'),
 ('Adichunchanagiri University', 'ACU', NULL, 'acu.edu.in'),
 ('CMR University', 'CMRU', NULL, 'cmr.ac.in'),
 ('Rai Technology University', 'RTU', NULL, 'raitechuniversity.in'),
 ('S-VYASA University', 'S-VYASA', NULL, 'svyasa.edu.in'),
 ('Manipal University', 'Manipal', NULL, 'learner.manipal.edu'),
 ('SRM University Delhi-NCR Sonepat', 'SRM Sonepat', NULL, 'srmuniversity.ac.in'),
 ('B.S. Abdur Rahman Crescent Institute', 'Crescent', NULL, 'crescent.education'),
 ('St. Peter''s Institute of Higher Education', 'SPIHER', NULL, 'stpetersuniversity.org'),
 ('Periyar Maniammai Institute', 'PMIST', NULL, 'pmu.edu'),
 ('Noorul Islam Centre for Higher Education', 'NICHE', NULL, 'niuniv.com'),
 ('Avinashilingam Institute', 'Avinashilingam', NULL, 'avinuty.ac.in'),
 ('Meenakshi Academy of Higher Education', 'MAHER', NULL, 'maher.ac.in'),
 ('Chettinad Academy of Research and Education', 'CARE', NULL, 'chettinadhealthcity.com'),
 ('Vinayaka Mission''s Research Foundation', 'VMRF', NULL, 'vinayakamission.com'),
 ('PRIST University', 'PRIST', NULL, 'prist.ac.in'),
 ('GITAM University', 'GITAM', NULL, 'gitam.in'),
 ('Sreenidhi University', 'Sreenidhi', NULL, 'sreenidhiuniversity.edu.in'),
 ('SR University', 'SRU', NULL, 'sru.edu.in'),
 ('Aditya University', 'Aditya', NULL, 'adityauniversity.in'),
 ('Sri Sri University', 'SSU Odisha', NULL, 'srisriuniversity.edu.in'),
 ('ASBM University', 'ASBM', NULL, 'asbm.ac.in'),
 ('C.V. Raman Global University', 'CVRGU', NULL, 'cgu-odisha.ac.in'),
 ('Usha Martin University', 'UMU', NULL, 'ushamartinuniversity.com'),
 ('Sai Nath University', 'Sai Nath', NULL, 'sainathuniversity.com'),
 ('YBN University', 'YBN', NULL, 'ybnu.ac.in'),
 ('Capital University Jharkhand', 'Capital Univ', NULL, 'capitaluniversity.ac.in'),
 ('AKS University', 'AKS', NULL, 'aksuniversity.ac.in'),
 ('Dr. C.V. Raman University', 'CVRU', NULL, 'cvru.ac.in'),
 ('ISBM University', 'ISBM', NULL, 'isbmuniversity.edu.in'),
 ('AAFT University', 'AAFT', NULL, 'aaft.edu.in'),
 ('ICFAI University Raipur', 'ICFAI CG', NULL, 'iuraipur.edu.in'),
 ('Seacom Skills University', 'Seacom', NULL, 'seacomskillsuniversity.org'),
 ('Mangalayatan University', 'Mangalayatan', NULL, 'mangalayatan.in'),
 ('IIMT University', 'IIMT', NULL, 'iimtindia.net'),
 ('Monad University', 'Monad', NULL, 'monad.edu.in'),
 ('Maharishi University of Information Technology', 'MUIT', NULL, 'muit.in'),
 ('Era University', 'Era', NULL, 'erauniversity.in'),
 ('Bareilly International University', 'BIU', NULL, 'biu.edu.in'),
 ('G.L. Bajaj Institute', 'GL Bajaj', NULL, 'glbitm.org'),
 ('Sharda University', 'Sharda', NULL, 'shardau.ac.in'),
 ('Jaypee University Anoopshahr', 'JU Anoopshahr', NULL, 'jaypeeu.ac.in'),
 ('Shiv Nadar University Chennai', 'SNU Chennai', NULL, 'snuchennai.edu.in'),
 ('ICFAI University Himachal', 'ICFAI HP', NULL, 'iuhimachal.edu.in'),
 ('Bahra University', 'Bahra', NULL, 'bahrauniversity.edu.in'),
 ('APG Shimla University', 'APG Shimla', NULL, 'agu.edu.in'),
 ('Abhilashi University', 'Abhilashi', NULL, 'abhilashiuniversity.ac.in'),
 ('Arni University', 'Arni', NULL, 'arniuniversity.edu.in'),
 ('Eternal University', 'Eternal', NULL, 'eternaluniversity.edu.in'),
 ('Indus International University', 'IIU HP', NULL, 'iiuedu.in'),
 ('Maharaja Agrasen University', 'MAU HP', NULL, 'mau.ac.in'),
 ('Manav Bharti University', 'MBU', NULL, 'manavbhartiuniversity.edu.in'),
 ('SRM University Sikkim', 'SRM Sikkim', NULL, 'srmus.ac.in'),
 ('Royal Global University', 'RGU', NULL, 'rgu.ac'),
 ('The Assam Royal Global University', 'RGU Assam', NULL, 'rguassam.ac.in'),
 ('CMJ University', 'CMJ', NULL, 'cmjuniversity.edu.in'),
 ('William Carey University', 'WCU', NULL, 'wcu.edu.in'),
 ('ICFAI University Meghalaya', 'ICFAI Meghalaya', NULL, 'iumeghalaya.edu.in'),
 ('ICFAI University Mizoram', 'ICFAI Mizoram', NULL, 'iumizoram.edu.in'),
 ('ICFAI University Nagaland', 'ICFAI Nagaland', NULL, 'iunagaland.edu.in'),
 ('St. Joseph University Nagaland', 'SJU Nagaland', NULL, 'stjosephuniv.edu.in'),
 ('The Global Open University Nagaland', 'TGOU', NULL, 'nagaland.net.in'),
 ('Arunachal University of Studies', 'AUS', NULL, 'arunachaluniversity.ac.in'),
 ('Himalayan University', 'HU AP', NULL, 'himalayanuniversity.com'),
 ('Apex Professional University', 'APU AP', NULL, 'apexuniversity.co.in'),
 ('ICFAI University Arunachal', 'ICFAI AP', NULL, 'iuarunachal.edu.in'),
 ('Sangai International University', 'SIU Manipur', NULL, 'sangaiinternationaluniversity.com'),
 ('Manipur International University', 'MIU', NULL, 'miu.edu.in'),
 ('Asian International University', 'AIU Manipur', NULL, 'aiu.edu.in')
ON CONFLICT (domain) DO NOTHING;

-- ===== 0006_allowlisted_colleges =====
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
    cardinality(ARRAY(SELECT unnest(p.interests) INTERSECT SELECT unnest(me.i)))::int,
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
