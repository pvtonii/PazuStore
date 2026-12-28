-- Tela Taxes: taxa e frete que a plataforma desconta da venda, e as milhas rodadas pela loja.
-- Só ADICIONA. Pode rodar de novo sem estragar nada.
alter table public.listagem add column if not exists taxa numeric;
alter table public.listagem add column if not exists frete numeric;

create table if not exists public.milhas (
  id         text primary key,
  data       text not null,
  motivo     text not null default '',
  milhas     numeric not null check (milhas > 0),
  created_at timestamptz not null default now()
);
alter table public.milhas enable row level security;
revoke all on public.milhas from anon, authenticated;
grant select, insert, update, delete on public.milhas to authenticated;
drop policy if exists "members only" on public.milhas;
create policy "members only" on public.milhas for all to authenticated
  using (exists (select 1 from public.members m where m.auth_id = (select auth.uid())))
  with check (exists (select 1 from public.members m where m.auth_id = (select auth.uid())));

notify pgrst, 'reload schema';
