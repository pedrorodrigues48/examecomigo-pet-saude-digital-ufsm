-- ExameComigo - FASE 3, passo 4: fim do app 2.0.0 e do ID antigo de 6 dígitos
--
-- O app 2.1.0 lê os exames só pela conta do paciente (meus_exames_pendentes). O caminho do app
-- 2.0.0 (ler pelo código, sem login) e o ID antigo não têm mais uso. O que muda:
--   1) somem public.exames_do_paciente(codigo), public.liberar_laudo(codigo, exame_id) e
--      medcloud.religar_paciente_legado(id_antigo, codigo). Saber o código deixa de bastar para
--      ler exames: é preciso entrar na conta;
--   2) o limite de 30 dias vale também para exame de código sem conta.
--
-- Pré-requisito: fase3_3_ajustes_de_seguranca.sql aplicado.
-- Rodar no SQL Editor do Supabase. Tudo numa transação. Pode rodar mais de uma vez.
-- Para desfazer: supabase/fase3_4_desfazer.sql

begin;

do $$
begin
  if to_regprocedure('medcloud.conta_apagada()') is null then
    raise exception 'Aplique antes supabase/fase3_3_ajustes_de_seguranca.sql.';
  end if;
end
$$;

drop function if exists public.exames_do_paciente(text);
drop function if exists public.liberar_laudo(text, text);
drop function if exists medcloud.religar_paciente_legado(text, text);

update medcloud.config set valor = true where chave = 'limite_30_dias_sem_conta';

commit;

-- Conferência depois de aplicar:
--   select to_regprocedure('public.exames_do_paciente(text)');  -- null
--   select valor from medcloud.config where chave = 'limite_30_dias_sem_conta';  -- true
