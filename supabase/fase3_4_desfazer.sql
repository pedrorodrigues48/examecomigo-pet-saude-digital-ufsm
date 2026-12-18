-- ExameComigo - desfaz supabase/fase3_4_fim_do_app_antigo.sql
--
-- Volta a ler exames pelo código sem login (app 2.0.0) e desliga o limite de 30 dias para código
-- sem conta. Use só se algo parar de funcionar depois da fase 3.4.

begin;

create or replace function public.exames_do_paciente(p_codigo text)
returns table (
  id text,
  categoria text,
  nome_arquivo text,
  dados_estruturados jsonb,
  created_at timestamptz,
  tem_laudo boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  select e.id::text,
         e.categoria::text,
         e.nome_arquivo::text,
         medcloud.sem_senha_pacs(e.dados_estruturados::jsonb),
         e.created_at::timestamptz,
         coalesce(e.url_laudo::text, '') <> ''
    from public.exames e
   where e.paciente_hash = medcloud.hash_codigo(medcloud.normalizar_codigo(p_codigo))
   order by e.created_at desc
   limit 500
$$;

-- Só a API do portal chama (chave secreta, que fica no servidor da Vercel). Ela assina o
-- caminho devolvido com validade curta. O storage não tem regra de leitura para anon.
create or replace function public.liberar_laudo(p_codigo text, p_exame_id text)
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_hash text;
  v_caminho text;
begin
  v_hash := medcloud.hash_codigo(medcloud.normalizar_codigo(p_codigo));
  if v_hash is null or p_exame_id is null then
    return null;
  end if;

  select medcloud.caminho_laudo(e.url_laudo::text)
    into v_caminho
    from public.exames e
   where e.paciente_hash = v_hash and e.id::text = p_exame_id
   limit 1;

  if v_caminho is null then
    return null;
  end if;

  insert into medcloud.acessos_laudo (exame_id, paciente_hash) values (p_exame_id, v_hash);
  delete from medcloud.acessos_laudo where aberto_em < now() - interval '180 days';

  return v_caminho;
end
$$;

-- 7) Religar exames de um ID antigo (6 dígitos) a um código novo. Só o administrador roda,
--    no SQL Editor, quando o paciente pedir (o app mostra os dois). Sem acesso pela API.
create or replace function medcloud.religar_paciente_legado(p_id_antigo text, p_codigo text)
returns integer
language plpgsql
set search_path = ''
as $$
declare
  v_hash text;
  v_total integer;
begin
  v_hash := medcloud.hash_codigo(medcloud.normalizar_codigo(p_codigo));
  if v_hash is null then
    raise exception 'Código novo inválido.';
  end if;
  if p_id_antigo is null or p_id_antigo !~ '^\d{5,10}$' then
    raise exception 'ID antigo inválido.';
  end if;
  update public.exames
     set paciente_hash = v_hash, paciente_id = null
   where paciente_id = p_id_antigo and paciente_hash is null;
  get diagnostics v_total = row_count;
  return v_total;
end
$$;

revoke all on function public.exames_do_paciente(text) from public, anon, authenticated;
revoke all on function public.liberar_laudo(text, text) from public, anon, authenticated;
revoke all on function medcloud.religar_paciente_legado(text, text) from public, anon, authenticated;
grant execute on function public.exames_do_paciente(text) to anon, authenticated;
grant execute on function public.liberar_laudo(text, text) to service_role;

update medcloud.config set valor = false where chave = 'limite_30_dias_sem_conta';

commit;
