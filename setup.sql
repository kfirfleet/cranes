-- יומן מנופים: הגדרת מסד הנתונים. בטוח להריץ שוב, לא מוחק נתונים.
create table if not exists public.crane_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null check (role in ('manager','office')),
  email text not null
);
create table if not exists public.crane_days (
  id text primary key,
  date date not null,
  price numeric not null check (price >= 0),
  company text not null,
  structures text[] not null default '{}',
  surveyor text not null default '',
  driver text not null default '',
  client text not null default '',
  project text not null default '',
  notes text not null default '',
  created_at timestamptz not null default now()
);
create table if not exists public.crane_invoices (
  id text primary key,
  company text not null,
  number text not null,
  date date not null,
  net numeric not null check (net >= 0),
  vat numeric not null default 18,
  paid boolean not null default false,
  paid_on date,
  notes text not null default '',
  day_ids text[] not null default '{}',
  file_path text,
  created_at timestamptz not null default now(),
  unique (company, number)
);

create or replace function public.crane_role() returns text
language sql stable security definer set search_path = '' as
$$ select role from public.crane_users where user_id = auth.uid() $$;

-- המנהל מוסיף או מסיר אדם מהמשרד לפי המייל שלו
create or replace function public.crane_add_office(p_email text) returns text
language plpgsql security definer set search_path = '' as $$
declare u record;
begin
  if public.crane_role() is distinct from 'manager' then raise exception 'forbidden'; end if;
  select id, email into u from auth.users where lower(email) = lower(trim(p_email));
  if u.id is null then return 'not_found'; end if;
  insert into public.crane_users values (u.id, 'office', u.email) on conflict do nothing;
  return 'ok';
end $$;

revoke all on function public.crane_role(), public.crane_add_office(text) from public, anon;
grant execute on function public.crane_role() to anon, authenticated;
grant execute on function public.crane_add_office(text) to authenticated;

alter table public.crane_users enable row level security;
alter table public.crane_days enable row level security;
alter table public.crane_invoices enable row level security;
revoke all on public.crane_users, public.crane_days, public.crane_invoices from anon;
grant select, delete on public.crane_users to authenticated;
grant select, insert, update, delete on public.crane_days, public.crane_invoices to authenticated;

drop policy if exists crane_users_read on public.crane_users;
create policy crane_users_read on public.crane_users for select to authenticated
  using (user_id = (select auth.uid()) or (select public.crane_role()) = 'manager');
drop policy if exists crane_users_remove on public.crane_users;
create policy crane_users_remove on public.crane_users for delete to authenticated
  using ((select public.crane_role()) = 'manager' and role = 'office');

drop policy if exists crane_days_read on public.crane_days;
create policy crane_days_read on public.crane_days for select to authenticated
  using ((select public.crane_role()) is not null);
drop policy if exists crane_days_manage on public.crane_days;
create policy crane_days_manage on public.crane_days for all to authenticated
  using ((select public.crane_role()) = 'manager') with check ((select public.crane_role()) = 'manager');

drop policy if exists crane_inv_read on public.crane_invoices;
create policy crane_inv_read on public.crane_invoices for select to authenticated
  using ((select public.crane_role()) is not null);
drop policy if exists crane_inv_add on public.crane_invoices;
create policy crane_inv_add on public.crane_invoices for insert to authenticated
  with check ((select public.crane_role()) is not null);
drop policy if exists crane_inv_edit on public.crane_invoices;
create policy crane_inv_edit on public.crane_invoices for update to authenticated
  using ((select public.crane_role()) is not null) with check ((select public.crane_role()) is not null);
drop policy if exists crane_inv_delete on public.crane_invoices;
create policy crane_inv_delete on public.crane_invoices for delete to authenticated
  using ((select public.crane_role()) = 'manager');

-- קבצי החשבוניות, פרטיים
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('crane-invoices', 'crane-invoices', false, 15728640, array['image/*','application/pdf'])
on conflict (id) do nothing;
drop policy if exists crane_files_read on storage.objects;
create policy crane_files_read on storage.objects for select to authenticated
  using (bucket_id = 'crane-invoices' and (select public.crane_role()) is not null);
drop policy if exists crane_files_add on storage.objects;
create policy crane_files_add on storage.objects for insert to authenticated
  with check (bucket_id = 'crane-invoices' and (select public.crane_role()) is not null);

-- נעילה נוספת: גם אם קיימת בפרויקט הרשאת קבצים רחבה יותר, הקבצים האלה פתוחים רק למי שאושר ביומן
drop policy if exists crane_files_lock on storage.objects;
create policy crane_files_lock on storage.objects as restrictive for all to public
  using (case when bucket_id = 'crane-invoices' then public.crane_role() is not null else true end)
  with check (case when bucket_id = 'crane-invoices' then public.crane_role() is not null else true end);

-- עדכון חי בין הטלפונים
do $$ declare t text; begin
  foreach t in array array['crane_days','crane_invoices'] loop
    if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename=t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- מנהל צי הרכב הוא גם מנהל היומן
insert into public.crane_users
select u.id, 'manager', u.email from public.profiles p join auth.users u on u.id = p.id
where p.role = 'manager' on conflict (user_id) do nothing;
select role, email from public.crane_users;
