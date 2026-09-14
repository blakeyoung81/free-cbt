-- Daily Insight usage counters. Keyed by a SHA-256 hash of the App Store original
-- transaction id, so no personal data or conversation content is stored.
create table if not exists public.insight_usage (
  subject text not null,
  day date not null default (timezone('utc', now()))::date,
  request_count integer not null default 0 check (request_count >= 0),
  updated_at timestamptz not null default now(),
  primary key (subject, day)
);

comment on table public.insight_usage is 'Per-subscriber daily Insight request counts (hashed subject, no content).';

-- RLS on with no policies: only the service role (edge function) can read or write.
alter table public.insight_usage enable row level security;
revoke all on table public.insight_usage from anon, authenticated;

create or replace function public.consume_insight_quota(p_subject text, p_daily_limit integer)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count integer;
begin
  insert into public.insight_usage as u (subject, day, request_count, updated_at)
  values (p_subject, (timezone('utc', now()))::date, 1, now())
  on conflict (subject, day)
  do update set request_count = u.request_count + 1, updated_at = now()
  returning u.request_count into v_count;

  return v_count <= p_daily_limit;
end;
$$;

revoke execute on function public.consume_insight_quota(text, integer) from public, anon, authenticated;
grant execute on function public.consume_insight_quota(text, integer) to service_role;

-- Housekeeping: counters older than 30 days are not needed.
create or replace function public.prune_insight_usage()
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.insight_usage where day < (timezone('utc', now()))::date - 30;
$$;

revoke execute on function public.prune_insight_usage() from public, anon, authenticated;
grant execute on function public.prune_insight_usage() to service_role;
