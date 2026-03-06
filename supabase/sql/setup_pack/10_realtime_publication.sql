-- 10_realtime_publication.sql
-- Optional realtime publication setup and verification queries.

-- Minimum app tables:
-- alter publication supabase_realtime add table public.class_chat;
-- alter publication supabase_realtime add table public.cohort_attendance;
-- alter publication supabase_realtime add table public.cohort_classes;
-- alter publication supabase_realtime add table public.builder_progress;
-- alter publication supabase_realtime add table public.builder_certificates;

-- Optional forum/ketam tables:
-- alter publication supabase_realtime add table public.forum_rooms;
-- alter publication supabase_realtime add table public.forum_threads;
-- alter publication supabase_realtime add table public.forum_messages;
-- alter publication supabase_realtime add table public.forum_reactions;
-- alter publication supabase_realtime add table public.forum_thread_votes;
-- alter publication supabase_realtime add table public.ai_forum_runs;

-- ---- verification: schema existence ----
select table_name
from information_schema.tables
where table_schema = 'public'
  and table_name in (
    'profiles','cohort_classes','cohort_attendance','builder_progress','forum_posts','forum_replies',
    'class_chat','builder_game','resources','studio_likes','builder_certificates','showcase_likes',
    'showcase_comments','hall_of_fame_entries','forum_post_likes','forum_reply_likes','forum_rooms',
    'forum_threads','forum_messages','forum_reactions','forum_thread_votes','ai_forum_runs','ai_forum_agents',
    'assistant_memory_entries','assistant_memory_events','scrape_jobs','scrape_results','assistant_traces',
    'ideas','projects','vshub_apps','vshub_reviews','messages','ijam_research_events',
    'ijam_consciousness_snapshots','web_analytics_events'
  )
order by table_name;

-- ---- verification: basic CRUD smoke checks to run manually ----
-- 1) profile upsert includes showcase_image + website_url
-- 2) builder_progress insert includes project_name/submission_url/one_liner/status
-- 3) studio_likes insert/delete cycle
-- 4) showcase_likes + showcase_comments insert/select
-- 5) builder_certificates insert/select by builder_id/program_class_id
