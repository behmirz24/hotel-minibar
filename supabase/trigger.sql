create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare u text := split_part(new.email, '@', 1);
begin
  insert into public.profiles(id, username, display_name, role) values (
    new.id, u,
    case u when 'behnam' then 'بهنام' when 'sepideh' then 'سپیده' when 'hossein' then 'آقا حسین' else u end,
    case u when 'behnam' then 'admin' when 'sepideh' then 'staff' else 'viewer' end
  ) on conflict (id) do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();
grant select on public.profiles, public.items, public.movements to authenticated;
grant execute on function public.record_take(text, jsonb) to authenticated;
grant execute on function public.record_stock(bigint, text, int) to authenticated;
