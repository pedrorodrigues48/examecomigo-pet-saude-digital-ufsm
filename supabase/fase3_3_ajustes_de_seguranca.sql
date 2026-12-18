-- ExameComigo - FASE 3, passo 3: ajustes da revisão de segurança de 18/12/2026
--
-- O que muda:
--   1) Conta apagada por fora (painel do Supabase, cascata de auth.users, falha da API entre apagar
--      a conta e apagar o login): o código vai para medcloud.codigos_aposentados. Antes ele ficava
--      livre para ser ligado de novo e os exames dele ficavam fora do limite de 30 dias;
--   2) Sem a linha 'exige_codigo_novo' em medcloud.config, o banco passa a exigir o código novo
--      (antes, faltando a linha, voltava a aceitar o ID antigo de 6 dígitos);
--   3) medcloud.sem_senha_pacs também limpa dados_estruturados que venham como objeto (antes só
--      limpava lista; um objeto com "senha" passava inteiro). Qualquer outro formato vira nulo;
--   4) public.exames: visitante (anon) e conta logada (authenticated) ficam sem nenhum acesso direto
--      à tabela, exceto INSERT para conta logada (a regra da fase 3.1 deixa só o laboratório).
--      Antes, só a leitura tinha sido tirada; o resto (update, delete, truncate) dependia só do RLS.
--   5) Bucket privado "backups" para o backup semanal cifrado (.github/workflows/backup-supabase.yml).
--      Sem regra de storage: só a chave secreta grava e lê. Antes o backup ficava como artifact do
--      GitHub, que num repositório público qualquer conta do GitHub baixa.
--
-- Não muda nada para o app nem para o portal.
-- Pré-requisito: fase3_2_contas_e_compartilhamento.sql aplicado.
-- Rodar no SQL Editor do Supabase. Tudo numa transação. Pode rodar mais de uma vez.
-- Atenção: rodar de novo fase2_1_preparar.sql desfaz os itens 2 e 3; rode este arquivo depois.
-- Para desfazer: supabase/fase3_3_desfazer.sql

begin;

do $$
begin
  if to_regclass('public.contas_paciente') is null or to_regclass('medcloud.codigos_aposentados') is null then
    raise exception 'Aplique antes supabase/fase3_2_contas_e_compartilhamento.sql.';
  end if;
end
$$;

-- 1) Conta apagada: aposenta o código ------------------------------------------------------------

-- SECURITY DEFINER: a cascata de auth.users roda como o papel do Auth, que não escreve em medcloud.
create or replace function medcloud.conta_apagada()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into medcloud.codigos_aposentados (paciente_hash) values (old.paciente_hash) on conflict do nothing;
  return old;
end
$$;

drop trigger if exists conta_apagada on public.contas_paciente;
create trigger conta_apagada
  before delete on public.contas_paciente
  for each row execute function medcloud.conta_apagada();

-- 2) Sem configuração, vale a regra mais segura ----------------------------------------------------

create or replace function medcloud.exige_codigo_novo()
returns boolean
language sql
stable
set search_path = ''
as $$
  select coalesce((select c.valor from medcloud.config c where c.chave = 'exige_codigo_novo'), true)
$$;

-- 3) Usuário e senha do PACS nunca ficam, qualquer que seja o formato ---------------------------

-- Um item: só os campos conhecidos; "url" só se for https://.
create or replace function medcloud.item_sem_senha(e jsonb)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select coalesce((select pg_catalog.jsonb_object_agg(k, v)
                     from pg_catalog.jsonb_each(e) as c(k, v)
                    where k in ('tipo', 'nome', 'valor', 'uni', 'ref')
                       or (k = 'url' and v #>> '{}' ~* '^https://')), '{}'::jsonb)
$$;

create or replace function medcloud.sem_senha_pacs(p jsonb)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select case pg_catalog.jsonb_typeof(p)
    when 'array' then coalesce(
      (select pg_catalog.jsonb_agg(
                case when pg_catalog.jsonb_typeof(e) = 'object' then medcloud.item_sem_senha(e) else e end
              order by ord)
         from pg_catalog.jsonb_array_elements(p) with ordinality as t(e, ord)),
      '[]'::jsonb)
    when 'object' then medcloud.item_sem_senha(p)
    else null  -- texto solto ou número: o portal nunca manda; não dá para saber o que tem dentro
  end
$$;

-- Limpa o que já estiver gravado fora do formato de lista (o portal sempre mandou lista).
do $$
declare
  v_tipo text;
begin
  select format_type(a.atttypid, a.atttypmod) into v_tipo
    from pg_attribute a
   where a.attrelid = 'public.exames'::regclass and a.attname = 'dados_estruturados' and not a.attisdropped;
  if v_tipo is not null then
    execute format(
      'update public.exames
          set dados_estruturados = medcloud.sem_senha_pacs(dados_estruturados::jsonb)::text::%s
        where dados_estruturados is not null
          and jsonb_typeof(dados_estruturados::jsonb) <> ''array''', v_tipo);
  end if;
end
$$;

revoke all on function medcloud.conta_apagada() from public, anon, authenticated;
revoke all on function medcloud.exige_codigo_novo() from public, anon, authenticated;
revoke all on function medcloud.item_sem_senha(jsonb) from public, anon, authenticated;
revoke all on function medcloud.sem_senha_pacs(jsonb) from public, anon, authenticated;

-- 4) Tabela exames: só INSERT para conta logada ------------------------------------------------

revoke all on public.exames from public, anon, authenticated;
grant insert on public.exames to authenticated;

-- 5) Bucket do backup ------------------------------------------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('backups', 'backups', false, 52428800, array['application/octet-stream'])
on conflict (id) do update
  set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

do $$
declare
  v_nomes text;
begin
  select string_agg(policyname, ', ') into v_nomes
    from pg_policies
   where schemaname = 'storage' and tablename = 'objects'
     and roles && array['anon', 'authenticated', 'public']::name[]
     and (coalesce(qual, '') || coalesce(with_check, '') ~ 'backups'
          or coalesce(qual, '') || coalesce(with_check, '') !~ 'bucket_id');
  if v_nomes is not null then
    raise exception 'Há regra de storage que alcança o bucket backups: %. Revise antes de aplicar.', v_nomes;
  end if;
end
$$;

commit;

-- Conferência depois de aplicar:
--   select grantee, privilege_type from information_schema.role_table_grants
--    where table_schema = 'public' and table_name = 'exames' and grantee in ('anon', 'authenticated');
--   -- só: authenticated | INSERT
--   select tgname from pg_trigger where tgrelid = 'public.contas_paciente'::regclass and not tgisinternal;
--   -- conta_apagada
--   select medcloud.sem_senha_pacs('{"nome":"x","senha":"y"}');  -- {"nome": "x"}
--   select id, public from storage.buckets where id = 'backups';  -- backups | false
