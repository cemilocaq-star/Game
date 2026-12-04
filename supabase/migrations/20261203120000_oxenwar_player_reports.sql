-- Player reports sent from a match (cheating, team killing, griefing, AFK, offensive name).
-- Written only by the game server through the oxenwar-server-sync Edge Function (service role).
-- RLS is on and there are no policies, so clients cannot read or write it; a human reviews it in the dashboard.
create table if not exists public.oxenwar_player_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_user_id uuid references auth.users(id) on delete set null,
  target_user_id uuid references auth.users(id) on delete set null,
  reporter_name text not null check (char_length(reporter_name) <= 24),
  target_name text not null check (char_length(target_name) <= 24),
  reason text not null check (reason in ('cheating', 'team_killing', 'griefing', 'afk', 'offensive_name')),
  room_code text not null check (room_code ~ '^[A-Z0-9]{4,12}$'),
  mode text not null check (mode ~ '^[a-z_]{2,24}$'),
  distinct_reporters integer not null default 1 check (distinct_reporters between 1 and 64),
  needs_review boolean not null default false,
  created_at timestamptz not null default now()
);

alter table public.oxenwar_player_reports enable row level security;

create index if not exists oxenwar_player_reports_target_idx
  on public.oxenwar_player_reports (target_user_id, created_at desc);
create index if not exists oxenwar_player_reports_review_idx
  on public.oxenwar_player_reports (created_at desc) where needs_review;
