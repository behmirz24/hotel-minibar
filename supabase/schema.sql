-- Hotel Mahallati minibar: shared stock with role-based access.
-- Roles: admin (Behnam, full), staff (Sepideh, withdrawals), viewer (Hossein, read-only).

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text unique not null,
  display_name text not null,
  role text not null check (role in ('admin','staff','viewer'))
);

create table if not exists public.items (
  id bigint generated always as identity primary key,
  name text unique not null,
  unit text not null default 'عدد',
  low_threshold int not null default 5,
  quantity int not null default 0,
  archived boolean not null default false
);

create table if not exists public.movements (
  id bigint generated always as identity primary key,
  item_id bigint not null references public.items(id),
  kind text not null check (kind in ('take','in','return','adjust')),
  qty int not null,
  room text,
  person text not null,
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;
alter table public.items enable row level security;
alter table public.movements enable row level security;

create or replace function public.my_role() returns text
language sql stable security definer set search_path = public as $$
  select role from public.profiles where id = auth.uid()
$$;

drop policy if exists "read profiles" on public.profiles;
create policy "read profiles" on public.profiles for select to authenticated using (true);

drop policy if exists "read items" on public.items;
create policy "read items" on public.items for select to authenticated using (true);

drop policy if exists "read movements" on public.movements;
create policy "read movements" on public.movements for select to authenticated using (true);

-- No direct writes from the app. All changes go through the RPCs below,
-- which check the caller's role. Viewers therefore cannot change anything.

create or replace function public.record_take(p_room text, p_lines jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_role text := public.my_role();
  v_name text;
  line jsonb;
begin
  if v_role not in ('admin','staff') then
    raise exception 'not allowed';
  end if;
  select display_name into v_name from public.profiles where id = auth.uid();
  for line in select * from jsonb_array_elements(p_lines) loop
    update public.items set quantity = quantity - (line->>'qty')::int
      where id = (line->>'item_id')::bigint;
    insert into public.movements(item_id, kind, qty, room, person)
      values ((line->>'item_id')::bigint, 'take', (line->>'qty')::int, p_room, v_name);
  end loop;
end $$;

create or replace function public.record_stock(p_item_id bigint, p_kind text, p_qty int)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_role text := public.my_role();
  v_name text;
begin
  if v_role <> 'admin' then
    raise exception 'not allowed';
  end if;
  select display_name into v_name from public.profiles where id = auth.uid();
  if p_kind = 'in' then
    update public.items set quantity = quantity + p_qty where id = p_item_id;
  elsif p_kind = 'adjust' then
    update public.items set quantity = p_qty where id = p_item_id;
  else
    raise exception 'bad kind';
  end if;
  insert into public.movements(item_id, kind, qty, person)
    values (p_item_id, p_kind, p_qty, v_name);
end $$;

insert into public.items(name, unit, low_threshold) values
  ('منتوس کندی','عدد',5),('وی‌نات','قوطی',5),('آبجو','قوطی',5),
  ('کیکس مکس','قوطی',5),('ام‌اندام','عدد',5),('اسنیکرز','عدد',5),
  ('هوبی','عدد',5),('ویفر ساندو','عدد',5),('پسته مزمز','بسته',5),
  ('بادام مزمز','بسته',5),('اوریو','بسته',5),('پاستیل ب‌ب‌تو','بسته',5),
  ('آب','بطری',10)
on conflict (name) do nothing;
