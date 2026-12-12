-- EventHub schema for Supabase. Run in the Supabase SQL editor.
create extension if not exists pgcrypto;

create type public.app_role as enum ('participant', 'organizer', 'admin');
create type public.event_status as enum ('draft', 'published', 'cancelled');
create type public.registration_status as enum ('confirmed', 'cancelled', 'rejected');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  role public.app_role not null default 'participant',
  interests text[] not null default '{}',
  created_at timestamptz not null default now()
);

create table public.events (
  id uuid primary key default gen_random_uuid(),
  organizer_id uuid not null references public.profiles(id) on delete restrict,
  title text not null check (char_length(title) between 3 and 140),
  category text not null,
  description text not null,
  banner_url text,
  starts_at timestamptz not null,
  registration_deadline timestamptz not null,
  venue text not null,
  city text not null,
  capacity integer not null check (capacity > 0),
  status public.event_status not null default 'draft',
  created_at timestamptz not null default now(),
  check (registration_deadline <= starts_at)
);

create table public.registrations (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  participant_id uuid not null references public.profiles(id) on delete cascade,
  pass_code text not null unique default ('EH-' || upper(encode(gen_random_bytes(5), 'hex'))),
  status public.registration_status not null default 'confirmed',
  created_at timestamptz not null default now(),
  unique (event_id, participant_id)
);

create table public.announcements (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  organizer_id uuid not null references public.profiles(id) on delete cascade,
  message text not null check (char_length(message) between 1 and 2000),
  created_at timestamptz not null default now()
);

create table public.attendance (
  registration_id uuid primary key references public.registrations(id) on delete cascade,
  checked_in_by uuid not null references public.profiles(id) on delete restrict,
  checked_in_at timestamptz not null default now()
);

create index events_discovery_idx on public.events(status, starts_at, category);
create index registrations_event_idx on public.registrations(event_id, created_at desc);
create index announcements_event_idx on public.announcements(event_id, created_at desc);

create or replace function public.is_event_organizer(target_event uuid)
returns boolean language sql stable security definer set search_path = public
as $$ select exists(select 1 from public.events where id = target_event and organizer_id = auth.uid()) $$;

-- Atomically enforce the capacity limit and avoid duplicate signups.
create or replace function public.register_for_event(target_event uuid)
returns public.registrations language plpgsql security definer set search_path = public
as $$
declare result public.registrations;
begin
  if auth.uid() is null then raise exception 'Sign in to register'; end if;
  perform 1 from public.events where id = target_event and status = 'published' and registration_deadline >= now() for update;
  if not found then raise exception 'Event is not open for registration'; end if;
  if (select count(*) from public.registrations where event_id = target_event and status = 'confirmed') >=
     (select capacity from public.events where id = target_event) then raise exception 'Event is full'; end if;
  insert into public.registrations(event_id, participant_id) values (target_event, auth.uid()) returning * into result;
  return result;
end $$;
grant execute on function public.register_for_event(uuid) to authenticated;

-- A QR pass can be checked in once. The update is atomic, so concurrent scans cannot double check-in.
create or replace function public.verify_event_pass(pass text)
returns public.attendance language plpgsql security definer set search_path = public
as $$
declare registration public.registrations; result public.attendance;
begin
  select r.* into registration from public.registrations r
    join public.events e on e.id = r.event_id
    where r.pass_code = pass and r.status = 'confirmed' and e.organizer_id = auth.uid() for update of r;
  if not found then raise exception 'Pass not found or not authorized'; end if;
  insert into public.attendance(registration_id, checked_in_by)
    values (registration.id, auth.uid()) returning * into result;
  return result;
exception when unique_violation then raise exception 'Pass has already been checked in';
end $$;
grant execute on function public.verify_event_pass(text) to authenticated;

-- Clients cannot grant themselves an organizer role through profile updates.
create or replace function public.protect_profile_role()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  if new.role is distinct from old.role and not exists (
    select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin'
  ) then raise exception 'Only an admin can change account roles'; end if;
  return new;
end $$;
create trigger protect_profile_role before update on public.profiles
for each row execute function public.protect_profile_role();

alter table public.profiles enable row level security;
alter table public.events enable row level security;
alter table public.registrations enable row level security;
alter table public.announcements enable row level security;
alter table public.attendance enable row level security;

create policy "Profiles are visible to self" on public.profiles for select using (id = auth.uid());
create policy "Users update own profile" on public.profiles for update using (id = auth.uid()) with check (id = auth.uid());
create policy "New users create participant profile" on public.profiles for insert with check (id = auth.uid() and role = 'participant');
create policy "Published events are discoverable" on public.events for select using (status = 'published' or organizer_id = auth.uid());
create policy "Organizers create events" on public.events for insert with check (organizer_id = auth.uid() and exists(select 1 from public.profiles p where p.id = auth.uid() and p.role in ('organizer','admin')));
create policy "Organizers update own events" on public.events for update using (organizer_id = auth.uid()) with check (organizer_id = auth.uid());
create policy "Organizers delete own events" on public.events for delete using (organizer_id = auth.uid());
create policy "Participants see own registrations; organizers see event registrations" on public.registrations for select using (participant_id = auth.uid() or public.is_event_organizer(event_id));
create policy "Participants cancel own registrations" on public.registrations for update using (participant_id = auth.uid()) with check (participant_id = auth.uid() and status = 'cancelled');
create policy "Organizers publish announcements" on public.announcements for insert with check (organizer_id = auth.uid() and public.is_event_organizer(event_id));
create policy "Event attendees and organizers read announcements" on public.announcements for select using (public.is_event_organizer(event_id) or exists(select 1 from public.registrations r where r.event_id = announcements.event_id and r.participant_id = auth.uid() and r.status = 'confirmed'));
create policy "Organizers read event attendance" on public.attendance for select using (exists(select 1 from public.registrations r where r.id = registration_id and public.is_event_organizer(r.event_id)));
create policy "Organizers check in event passes" on public.attendance for insert with check (checked_in_by = auth.uid() and exists(select 1 from public.registrations r where r.id = registration_id and public.is_event_organizer(r.event_id)));
