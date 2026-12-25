alter table public.items add column if not exists price int not null default 0;

create table if not exists public.consumptions (
  id bigint generated always as identity primary key,
  item_id bigint not null references public.items(id),
  qty int not null,
  person text not null,
  unit_price int not null default 0,
  recorded_by text not null,
  paid boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.consumptions enable row level security;
drop policy if exists "read consumptions" on public.consumptions;
create policy "read consumptions" on public.consumptions for select to authenticated using (true);
grant select on public.consumptions to authenticated;

create or replace function public.record_consumption(p_person text, p_lines jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare v_role text := public.my_role(); v_name text; line jsonb; v_price int;
begin
  if v_role not in ('admin','staff') then raise exception 'not allowed'; end if;
  select display_name into v_name from public.profiles where id = auth.uid();
  for line in select * from jsonb_array_elements(p_lines) loop
    select price into v_price from public.items where id = (line->>'item_id')::bigint;
    update public.items set quantity = quantity - (line->>'qty')::int where id = (line->>'item_id')::bigint;
    insert into public.consumptions(item_id, qty, person, unit_price, recorded_by)
      values ((line->>'item_id')::bigint, (line->>'qty')::int, p_person, coalesce(v_price,0), v_name);
    insert into public.movements(item_id, kind, qty, room, person)
      values ((line->>'item_id')::bigint, 'take', (line->>'qty')::int, 'مصرف ' || p_person, v_name);
  end loop;
end $$;
grant execute on function public.record_consumption(text, jsonb) to authenticated;

create or replace function public.set_price(p_item_id bigint, p_price int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if public.my_role() <> 'admin' then raise exception 'not allowed'; end if;
  update public.items set price = p_price where id = p_item_id;
end $$;
grant execute on function public.set_price(bigint, int) to authenticated;

create or replace function public.mark_paid(p_person text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if public.my_role() <> 'admin' then raise exception 'not allowed'; end if;
  update public.consumptions set paid = true where person = p_person and paid = false;
end $$;
grant execute on function public.mark_paid(text) to authenticated;
