-- Login: só as contas listadas em public.members leem ou alteram os dados.
-- Este arquivo só ADICIONA o acesso com login. Quem fecha o acesso antigo é auth-close.sql.
-- As contas são criadas à mão em Supabase → Authentication → Users (cadastro público desligado).
-- Para ligar uma conta (nunca commitar e-mail real):
--   insert into public.members (auth_id, app_user)
--   select id, 'pv' from auth.users where email = '...';
-- Para tirar o acesso de alguém: apagar a linha dela em members. Vale na hora.

create table if not exists public.members (
  auth_id   uuid primary key references auth.users(id) on delete cascade,
  app_user  text not null unique check (app_user in ('pv', 'gigi'))
);
alter table public.members enable row level security;
revoke all on public.members from anon, authenticated;
grant select on public.members to authenticated;
drop policy if exists "own membership" on public.members;
create policy "own membership" on public.members for select to authenticated
  using (auth_id = (select auth.uid()));

do $rules$
declare
  t text;
  is_member constant text := 'exists (select 1 from public.members m where m.auth_id = (select auth.uid()))';
begin
  foreach t in array array['inventario','listagem','gastos','insumos','lotes','config'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
    execute format('drop policy if exists "members only" on public.%I', t);
    execute format('create policy "members only" on public.%I for all to authenticated using (%s) with check (%s)',
                   t, is_member, is_member);
  end loop;
end $rules$;
