-- ExameComigo - desfaz supabase/fase3_3_ajustes_de_seguranca.sql
--
-- Volta exatamente ao estado da fase 3.2. Use só se algo parar de funcionar depois da fase 3.3.
-- Os códigos que já foram para medcloud.codigos_aposentados ficam lá (não podem voltar a ser ligados).
-- O bucket "backups" fica (com os backups dentro). Para tirar: esvazie e apague pelo painel.
-- Os grants de public.exames voltam ao padrão do Supabase (sem leitura para anon); quem barra o
-- resto é o RLS, como antes.

begin;

drop trigger if exists conta_apagada on public.contas_paciente;
drop function if exists medcloud.conta_apagada();

create or replace function medcloud.exige_codigo_novo()
returns boolean
language sql
stable
set search_path = ''
as $$
  select coalesce((select c.valor from medcloud.config c where c.chave = 'exige_codigo_novo'), false)
$$;

create or replace function medcloud.sem_senha_pacs(p jsonb)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select case
    when p is null or pg_catalog.jsonb_typeof(p) <> 'array' then p
    else coalesce(
      (select pg_catalog.jsonb_agg(
                case when pg_catalog.jsonb_typeof(e) = 'object' then
                  coalesce((select pg_catalog.jsonb_object_agg(k, v)
                              from pg_catalog.jsonb_each(e) as c(k, v)
                             where k in ('tipo', 'nome', 'valor', 'uni', 'ref')
                                or (k = 'url' and v #>> '{}' ~* '^https://')), '{}'::jsonb)
                else e end
              order by ord)
         from pg_catalog.jsonb_array_elements(p) with ordinality as t(e, ord)),
      '[]'::jsonb)
  end
$$;
drop function if exists medcloud.item_sem_senha(jsonb);

grant insert, update, delete, truncate, references, trigger on public.exames to anon;
grant all on public.exames to authenticated;

commit;
