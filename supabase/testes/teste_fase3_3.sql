-- Fase 3.3: ajustes da revisão de segurança.
\set lab '00000000-0000-0000-0000-00000000000a'
\set pac '00000000-0000-0000-0000-0000000000b1'

-- 1) Conta apagada por fora (painel, cascata de auth.users): o código é aposentado.
begin;
insert into auth.users (id, email, raw_app_meta_data)
values ('00000000-0000-0000-0000-0000000000b3', 'paciente3@teste.br', '{}');
insert into public.contas_paciente (usuario_id, codigo)
values ('00000000-0000-0000-0000-0000000000b3', 'GGGGGGGGGGGGGGGGGGGGGGGGGGGG');
delete from auth.users where id = '00000000-0000-0000-0000-0000000000b3';
select teste.igual((select count(*) from medcloud.codigos_aposentados
                     where paciente_hash = medcloud.hash_codigo('GGGGGGGGGGGGGGGGGGGGGGGGGGGG')),
                   1::bigint, 'conta apagada pelo painel aposenta o código');
select teste.igual(medcloud.codigo_aposentado('GGGGGGGGGGGGGGGGGGGGGGGGGGGG'), true, 'código não volta a ser ligado');
rollback;

-- 2) Sem a linha de configuração, o banco exige o código novo.
begin;
delete from medcloud.config where chave = 'exige_codigo_novo';
select teste.igual(medcloud.exige_codigo_novo(), true, 'sem configuração exige o código novo');
select teste.entrar('authenticated', :'lab', '{"papel":"laboratorio"}');
select teste.espera_erro($$insert into public.exames (paciente_id, categoria) values ('510004', 'Lab')$$,
                         'codigo_paciente_invalido');
rollback;

-- 3) Usuário e senha do PACS saem em qualquer formato.
select teste.igual(medcloud.sem_senha_pacs('{"nome":"PACS","senha":"x","url":"http://a"}'),
                   '{"nome":"PACS"}'::jsonb, 'objeto sem senha e sem url http');
select teste.igual(medcloud.sem_senha_pacs('[{"nome":"PACS","usuario":"u","url":"https://a"}]'),
                   '[{"nome":"PACS","url":"https://a"}]'::jsonb, 'lista continua igual');
select teste.igual(medcloud.sem_senha_pacs('"senha: 123"'), null::jsonb, 'texto solto vira nulo');
select teste.igual(medcloud.sem_senha_pacs(null), null::jsonb, 'nulo continua nulo');

begin;
insert into public.exames (paciente_id, categoria, dados_estruturados)
values ('HHHHHHHHHHHHHHHHHHHHHHHHHHHH', 'Imagem', '{"tipo":"pacs","nome":"PACS","login":"u","senha":"s"}');
select teste.igual((select dados_estruturados::jsonb from public.exames
                     where paciente_hash = medcloud.hash_codigo('HHHHHHHHHHHHHHHHHHHHHHHHHHHH')),
                   '{"tipo":"pacs","nome":"PACS"}'::jsonb, 'gatilho limpa objeto ao gravar');
rollback;

-- 4) Tabela exames: nada direto para visitante; conta logada só insere (e o RLS deixa só o laboratório).
begin;
select teste.entrar('anon');
select teste.espera_erro($$select count(*) from public.exames$$, 'permission denied');
select teste.espera_erro($$insert into public.exames (paciente_id) values ('0123456789ABCDEFGHJKMNPQRSTV')$$,
                         'permission denied');
select teste.espera_erro($$delete from public.exames$$, 'permission denied');
rollback;

begin;
select teste.entrar('authenticated', :'pac');
select teste.espera_erro($$select count(*) from public.exames$$, 'permission denied');
select teste.espera_erro($$update public.exames set categoria = 'x'$$, 'permission denied');
select teste.espera_erro($$delete from public.exames$$, 'permission denied');
select teste.espera_erro($$insert into public.exames (paciente_id) values ('0123456789ABCDEFGHJKMNPQRSTV')$$,
                         'row-level security');
rollback;

begin;
select teste.entrar('authenticated', :'lab', '{"papel":"laboratorio"}');
insert into public.exames (paciente_id, categoria, url_laudo)
values ('0123456789ABCDEFGHJKMNPQRSTV', 'Lab', '11111111-2222-3333-4444-555555555555.pdf');
rollback;

-- O app 2.0.0 continua lendo pelo código (função, não tabela).
begin;
select teste.entrar('anon');
select count(*) from public.exames_do_paciente('0123456789ABCDEFGHJKMNPQRSTV');
rollback;

-- 5) Bucket do backup: privado e sem regra para visitante ou conta logada.
select teste.igual((select public from storage.buckets where id = 'backups'), false, 'bucket backups privado');
begin;
select teste.entrar('authenticated', :'lab', '{"papel":"laboratorio"}');
select teste.espera_erro($$insert into storage.objects (bucket_id, name) values ('backups', 'x.sql.gz.age')$$,
                         'row-level security');
rollback;
