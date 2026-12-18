-- Fase 3.4: fim do app 2.0.0 e do ID antigo.
select teste.igual(to_regprocedure('public.exames_do_paciente(text)') is null, true, 'sem leitura pelo código');
select teste.igual(to_regprocedure('public.liberar_laudo(text, text)') is null, true, 'sem liberar_laudo');
select teste.igual(to_regprocedure('medcloud.religar_paciente_legado(text, text)') is null, true, 'sem religar ID antigo');
select teste.igual((select valor from medcloud.config where chave = 'limite_30_dias_sem_conta'), true,
                   'limite de 30 dias também sem conta');

-- Exame de código sem conta com 31 dias sai na limpeza.
begin;
select teste.entrar('authenticated', '00000000-0000-0000-0000-00000000000a', '{"papel":"laboratorio"}');
insert into public.exames (paciente_id, categoria) values ('HHHHHHHHHHHHHHHHHHHHHHHHHHHH', 'Lab');
commit;
update public.exames set created_at = now() - interval '31 days'
 where paciente_hash = medcloud.hash_codigo('HHHHHHHHHHHHHHHHHHHHHHHHHHHH');
select public.limpar_expirados();
select teste.igual((select count(*) from public.exames where paciente_hash = medcloud.hash_codigo('HHHHHHHHHHHHHHHHHHHHHHHHHHHH')),
                   0::bigint, 'exame de código sem conta com 31 dias sai');
