-- Segunda metade de auth.sql: remove o acesso antigo, aberto. Rodar só depois que as contas
-- estiverem em public.members. Daqui em diante a key pública, sem login, não lê nem grava nada.

-- As regras antigas valiam para "public" (todo mundo, inclusive qualquer conta logada),
-- então sai tudo que não for das regras novas, e não só o que cita anon.
do $close$
declare p record;
begin
  for p in select tablename, policyname from pg_policies
           where schemaname = 'public' and policyname not in ('members only', 'own membership') loop
    execute format('drop policy %I on public.%I', p.policyname, p.tablename);
  end loop;
end $close$;

revoke all on all tables    in schema public from anon;
revoke all on all sequences in schema public from anon;
revoke truncate, references, trigger on all tables in schema public from authenticated;

-- Tabela criada depois já nasce fechada: dar grant e policy de propósito.
alter default privileges in schema public revoke all on tables    from anon, authenticated;
alter default privileges in schema public revoke all on sequences from anon, authenticated;
