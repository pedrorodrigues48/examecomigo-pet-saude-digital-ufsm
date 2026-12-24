-- Testes do banco.sql, depois de marcar lab@teste.br com conta_laboratorio.sql.
\set lab '00000000-0000-0000-0000-00000000000a'
\set pac '00000000-0000-0000-0000-0000000000b1'

-- ===== Só conta marcada como laboratório envia exame e PDF =====

select teste.igual((select raw_app_meta_data ->> 'papel' from auth.users where email = 'lab@teste.br'),
                   'laboratorio', 'marca do laboratório');
select teste.igual((select raw_app_meta_data ->> 'papel' from auth.users where email = 'paciente1@teste.br'),
                   null::text, 'paciente sem marca');

-- Paciente logado: não insere exame nem PDF.
begin;
select teste.entrar('authenticated', :'pac');
select teste.espera_erro($$insert into public.exames (paciente_id, categoria) values ('0123456789ABCDEFGHJKMNPQRSTV', 'Lab')$$,
                         'row-level security');
select teste.espera_erro($$insert into storage.objects (bucket_id, name) values ('laudos', 'x.pdf')$$,
                         'row-level security');
-- Marca em user_metadata (o usuário consegue mudar) não vale.
select teste.entrar('authenticated', :'pac', '{}');
select set_config('request.jwt.claims', '{"role":"authenticated","sub":"00000000-0000-0000-0000-0000000000b1","user_metadata":{"papel":"laboratorio"}}', true);
select teste.espera_erro($$insert into public.exames (paciente_id) values ('0123456789ABCDEFGHJKMNPQRSTV')$$,
                         'row-level security');
rollback;

-- Laboratório: insere exame e PDF.
begin;
select teste.entrar('authenticated', :'lab', '{"papel":"laboratorio"}');
insert into public.exames (paciente_id, categoria, url_laudo)
values ('0123456789ABCDEFGHJKMNPQRSTV', 'Lab', '11111111-2222-3333-4444-555555555555.pdf');
insert into storage.objects (bucket_id, name) values ('laudos', '11111111-2222-3333-4444-555555555555.pdf');
rollback;

-- ===== Conta do paciente, caixa de exames, compartilhamento e limpeza =====
--
-- Códigos de teste (28 caracteres válidos): C1 = 28 'A', C2 = 28 'B', C3 = 28 'C'.
-- Usuários: lab ...0a (laboratório), paciente 1 ...b1, paciente 2 ...b2.

-- O laboratório envia: 2 exames para C1 (um com PDF), 1 para C2 (com PDF).
begin;
select teste.entrar('authenticated', '00000000-0000-0000-0000-00000000000a', '{"papel":"laboratorio"}');
insert into public.exames (paciente_id, categoria, nome_arquivo, url_laudo, dados_estruturados) values
  ('AAAA-AAAA-AAAA-AAAA-AAAA-AAAA-AAAA', 'Lab', 'hemograma.pdf', '11111111-1111-1111-1111-111111111111.pdf',
   '[{"tipo":"lab","nome":"Hemoglobina","valor":13,"uni":"g/dL","senha":"x"}]'),
  ('AAAAAAAAAAAAAAAAAAAAAAAAAAAA', 'Imagem', 'raio-x.pdf', null, null),
  ('BBBBBBBBBBBBBBBBBBBBBBBBBBBB', 'Lab', 'glicose.pdf', '22222222-2222-2222-2222-222222222222.pdf', null);
commit;

-- Visitante (chave publicável, sem login): não lê contas nem chama as funções novas.
begin;
select teste.entrar('anon');
select teste.espera_erro($$select * from public.contas_paciente$$, 'permission denied');
select teste.espera_erro($$select public.vincular_codigo('AAAAAAAAAAAAAAAAAAAAAAAAAAAA')$$, 'permission denied');
select teste.espera_erro($$select * from public.meus_exames_pendentes()$$, 'permission denied');
select teste.espera_erro($$select * from public.abrir_compartilhamento(repeat('a', 64), 'x')$$, 'permission denied');
rollback;

-- Ligar código à conta.
begin;
select teste.entrar('authenticated', '00000000-0000-0000-0000-0000000000b1');
select teste.igual(public.vincular_codigo('aaaa-aaaa-aaaa-aaaa-aaaa-aaaa-aaaa'), 'AAAAAAAAAAAAAAAAAAAAAAAAAAAA', 'vincula normalizando');
select teste.igual(public.vincular_codigo('CCCCCCCCCCCCCCCCCCCCCCCCCCCC'), 'AAAAAAAAAAAAAAAAAAAAAAAAAAAA', 'conta com código devolve o dela');
select teste.igual((select count(*) from public.contas_paciente), 1::bigint, 'paciente vê a própria conta');
select teste.espera_erro($$insert into public.contas_paciente (usuario_id, codigo) values ('00000000-0000-0000-0000-0000000000b1', 'CCCCCCCCCCCCCCCCCCCCCCCCCCCC')$$, 'permission denied');
select teste.espera_erro($$update public.contas_paciente set codigo = 'CCCCCCCCCCCCCCCCCCCCCCCCCCCC'$$, 'permission denied');
select teste.espera_erro($$delete from public.contas_paciente$$, 'permission denied');
commit;

begin;
select teste.entrar('authenticated', '00000000-0000-0000-0000-0000000000b2');
select teste.espera_erro($$select public.vincular_codigo('AAAAAAAAAAAAAAAAAAAAAAAAAAAA')$$, 'codigo_ja_vinculado');
select teste.espera_erro($$select public.vincular_codigo('123456')$$, 'codigo_invalido');
select teste.igual((select count(*) from public.contas_paciente), 0::bigint, 'não vê a conta dos outros');
select teste.igual(public.vincular_codigo('BBBBBBBBBBBBBBBBBBBBBBBBBBBB'), 'BBBBBBBBBBBBBBBBBBBBBBBBBBBB', 'paciente 2 vincula');
select teste.igual((select codigo from public.contas_paciente), 'BBBBBBBBBBBBBBBBBBBBBBBBBBBB', 'só a própria linha');
commit;

-- Conta do laboratório não vira paciente nem compartilha.
begin;
select teste.entrar('authenticated', '00000000-0000-0000-0000-00000000000a', '{"papel":"laboratorio"}');
select teste.espera_erro($$select public.vincular_codigo('CCCCCCCCCCCCCCCCCCCCCCCCCCCC')$$, 'conta_de_laboratorio');
select teste.espera_erro($$select * from public.criar_compartilhamento(repeat('a', 64))$$, 'conta_de_laboratorio');
select teste.igual((select count(*) from public.meus_exames_pendentes()), 0::bigint, 'laboratório não tem caixa');
rollback;

-- Ids dos exames, para os testes abaixo (o paciente não lê a tabela).
create temp table ids as
  select e.id::text as id, e.url_laudo from public.exames e;
grant select on ids to authenticated;

-- Caixa: cada um vê só o seu; PDF só do próprio exame; sem senha do PACS.
begin;
select teste.entrar('authenticated', '00000000-0000-0000-0000-0000000000b1');
select teste.igual((select count(*) from public.meus_exames_pendentes()), 2::bigint, 'paciente 1 tem 2 pendentes');
select teste.igual((select count(*) from public.meus_exames_pendentes() where dados_estruturados::text ~ 'senha'), 0::bigint, 'sem senha do PACS');
select teste.igual(public.liberar_meu_laudo((select id from ids where url_laudo like '2222%')),
                   null::text, 'não libera PDF de outro paciente');
select teste.igual(public.liberar_meu_laudo((select id from public.meus_exames_pendentes() where tem_laudo)),
                   '11111111-1111-1111-1111-111111111111.pdf', 'libera o próprio PDF');
select teste.espera_erro($$select public.limpar_expirados()$$, 'permission denied');
select teste.espera_erro($$select * from public.arquivos_para_apagar(10)$$, 'permission denied');
select teste.espera_erro($$select public.arquivos_apagados(array[1]::bigint[])$$, 'permission denied');
commit;

select teste.igual((select count(*) from medcloud.acessos_laudo where exame_id = (select id from ids where url_laudo like '1111%')),
                   1::bigint, 'acesso ao PDF registrado');

-- Confirmar recebimento: apaga só os próprios, devolve o PDF para a fila.
begin;
select teste.entrar('authenticated', '00000000-0000-0000-0000-0000000000b1');
create temp table fila on commit drop as
  select * from public.confirmar_recebimento(array(select id from ids));
select teste.igual((select count(*) from fila), 1::bigint, 'um PDF na fila');
select teste.igual((select caminho from fila), '11111111-1111-1111-1111-111111111111.pdf', 'caminho do PDF confirmado');
select teste.igual((select count(*) from public.meus_exames_pendentes()), 0::bigint, 'caixa vazia depois de confirmar');
commit;
select teste.igual((select count(*) from public.exames where url_laudo like '2222%'), 1::bigint, 'exame do paciente 2 ficou');

-- Compartilhamento com o médico.
begin;
select teste.entrar('authenticated', '00000000-0000-0000-0000-0000000000b1');
select teste.espera_erro($$select * from public.criar_compartilhamento('nao-hex')$$, 'busca_invalida');
select teste.igual((select count(*) from public.criar_compartilhamento(repeat('a', 64))
                     where caminho ~ '^[0-9a-f-]{36}\.bin$' and expira_em between now() + interval '29 minutes' and now() + interval '31 minutes'),
                   1::bigint, 'cria compartilhamento de 30 min');
select public.criar_compartilhamento(repeat('b', 64));
select public.criar_compartilhamento(repeat('c', 64));
select teste.espera_erro($$select * from public.criar_compartilhamento(repeat('d', 64))$$, 'limite_compartilhamentos');
commit;

-- Busca repetida não dá erro (um erro contaria que o código existe); o médico abre o mais antigo.
create temp table mais_antigo as
  select caminho from medcloud.compartilhamentos
   where usuario_id = '00000000-0000-0000-0000-0000000000b1' and busca_hash = medcloud.hash_codigo(repeat('a', 64));
grant select on mais_antigo to service_role;
begin;
select teste.entrar('authenticated', '00000000-0000-0000-0000-0000000000b2');
select public.criar_compartilhamento(repeat('a', 64));
select teste.entrar('service_role');
select teste.igual((select caminho from public.abrir_compartilhamento(repeat('a', 64), 'origem-teste-0')),
                   (select caminho from mais_antigo), 'abre o mais antigo');
rollback;

select teste.igual((select count(*) from medcloud.compartilhamentos where busca_hash = repeat('a', 64)), 0::bigint,
                   'banco guarda só o hash da busca');

begin;
select teste.entrar('service_role');
select teste.igual((select situacao from public.abrir_compartilhamento(repeat('a', 64), 'origem-teste-1')), 'ok', 'médico abre');
select teste.igual((select situacao from public.abrir_compartilhamento(repeat('e', 64), 'origem-teste-1')), 'nao_encontrado', 'busca errada');
select teste.igual((select situacao from public.abrir_compartilhamento('qualquer coisa', 'origem-teste-1')), 'nao_encontrado', 'busca inválida');
select public.abrir_compartilhamento(repeat('f', 64), 'origem-teste-2') from generate_series(1, 20);
select teste.igual((select situacao from public.abrir_compartilhamento(repeat('a', 64), 'origem-teste-2')), 'bloqueado', 'bloqueia depois de 20 erros');
select teste.igual((select situacao from public.abrir_compartilhamento(repeat('a', 64), 'origem-teste-3')), 'ok', 'outra origem continua');
commit;

begin;
select teste.entrar('authenticated', '00000000-0000-0000-0000-0000000000b1');
select teste.igual((select count(*) from public.meus_compartilhamentos() where evento = 'aberto'), 2::bigint, 'paciente vê as aberturas');
select teste.igual((select count(*) from public.meus_compartilhamentos() where evento = 'criado' and ativo), 3::bigint, 'três ativos');
rollback;

create temp table um_compartilhamento as
  select id from medcloud.compartilhamentos where busca_hash = medcloud.hash_codigo(repeat('c', 64));
grant select on um_compartilhamento to authenticated;

begin;
select teste.entrar('authenticated', '00000000-0000-0000-0000-0000000000b2');
select teste.igual((select count(*) from public.meus_compartilhamentos()), 0::bigint, 'não vê compartilhamento dos outros');
select teste.igual((select count(*) from public.encerrar_compartilhamento((select id from um_compartilhamento))),
                   0::bigint, 'não encerra compartilhamento dos outros');
rollback;

begin;
select teste.entrar('authenticated', '00000000-0000-0000-0000-0000000000b1');
select teste.igual((select count(*) from public.encerrar_compartilhamento((select id from um_compartilhamento))),
                   1::bigint, 'encerra o próprio e manda o arquivo para a fila');
commit;

-- Vencido: não abre mais e a limpeza apaga.
update medcloud.compartilhamentos set expira_em = now() - interval '1 second'
 where busca_hash = medcloud.hash_codigo(repeat('b', 64));
begin;
select teste.entrar('service_role');
select teste.igual((select situacao from public.abrir_compartilhamento(repeat('b', 64), 'origem-teste-4')), 'nao_encontrado', 'vencido não abre');
rollback;

-- Exame com mais de 30 dias: a limpeza apaga e põe o PDF na fila, com ou sem conta. ID antigo fica.
update public.exames set created_at = now() - interval '31 days' where url_laudo like '2222%';
begin;
select teste.entrar('authenticated', '00000000-0000-0000-0000-00000000000a', '{"papel":"laboratorio"}');
insert into public.exames (paciente_id, categoria) values ('EEEEEEEEEEEEEEEEEEEEEEEEEEEE', 'Lab');
commit;
update public.exames set created_at = now() - interval '31 days' where paciente_hash = medcloud.hash_codigo('EEEEEEEEEEEEEEEEEEEEEEEEEEEE');
alter table public.exames disable trigger exames_antes_de_gravar;  -- o banco já recusa ID antigo novo
insert into public.exames (paciente_id, categoria, created_at) values ('510004', 'Lab', now() - interval '400 days');
alter table public.exames enable trigger exames_antes_de_gravar;
insert into medcloud.tentativas_compartilhamento (origem, em) values ('origem-velha', now() - interval '2 days');

begin;
select teste.entrar('service_role');
create temp table limpeza on commit drop as select public.limpar_expirados() as r;
select teste.igual((select (r ->> 'exames')::int from limpeza), 2, 'apagou os exames de 31 dias');
select teste.igual((select (r ->> 'compartilhamentos')::int from limpeza), 1, 'apagou o compartilhamento vencido');
select teste.igual((select count(*) from public.arquivos_para_apagar(100)), 4::bigint, 'fila: 2 PDFs + 2 pacotes');
select teste.igual(public.arquivos_apagados(array(select fila_id from public.arquivos_para_apagar(100) where bucket = 'laudos')), 2,
                   'API avisa que apagou');
select teste.igual((select count(*) from public.arquivos_para_apagar(100)), 2::bigint, 'sobram os pacotes');
commit;
select teste.igual((select count(*) from public.exames where paciente_id = '510004'), 1::bigint, 'ID antigo fica');
select teste.igual((select count(*) from medcloud.tentativas_compartilhamento where origem = 'origem-velha'), 0::bigint, 'tentativas velhas somem');

-- Origem vazia não vale (juntaria todo mundo num balde só).
begin;
select teste.entrar('service_role');
select teste.espera_erro($$select * from public.abrir_compartilhamento(repeat('a', 64), '')$$, 'origem_invalida');
select teste.espera_erro($$select * from public.abrir_compartilhamento(repeat('a', 64), null)$$, 'origem_invalida');
rollback;

-- Trocar o código: os pendentes vão junto.
begin;
select teste.entrar('authenticated', '00000000-0000-0000-0000-00000000000a', '{"papel":"laboratorio"}');
insert into public.exames (paciente_id, categoria) values ('BBBBBBBBBBBBBBBBBBBBBBBBBBBB', 'Lab');
commit;
begin;
select teste.entrar('authenticated', '00000000-0000-0000-0000-0000000000b2');
select teste.espera_erro($$select public.trocar_meu_codigo('AAAAAAAAAAAAAAAAAAAAAAAAAAAA')$$, 'codigo_ja_vinculado');
select teste.igual(public.trocar_meu_codigo('cccc-cccc-cccc-cccc-cccc-cccc-cccc'), 'CCCCCCCCCCCCCCCCCCCCCCCCCCCC', 'troca o código');
select teste.igual((select count(*) from public.meus_exames_pendentes()), 1::bigint, 'pendente foi junto');
commit;


-- Apagar a conta (LGPD): some tudo do paciente no servidor.
begin;
select teste.entrar('authenticated', '00000000-0000-0000-0000-0000000000b2');
select teste.igual(public.apagar_minha_conta(), '00000000-0000-0000-0000-0000000000b2'::uuid, 'devolve o usuário para a API');
select teste.igual((select count(*) from public.contas_paciente), 0::bigint, 'conta desligada do código');
commit;
select teste.igual((select count(*) from public.exames where paciente_hash = medcloud.hash_codigo('CCCCCCCCCCCCCCCCCCCCCCCCCCCC')),
                   0::bigint, 'pendentes apagados');

-- Código trocado ou de conta apagada não volta a ser ligado (o laboratório ainda pode usá-lo).
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000b3', 'paciente3@teste.br');
begin;
select teste.entrar('authenticated', '00000000-0000-0000-0000-0000000000b3');
select teste.espera_erro($$select public.vincular_codigo('BBBBBBBBBBBBBBBBBBBBBBBBBBBB')$$, 'codigo_ja_vinculado');
select teste.espera_erro($$select public.vincular_codigo('CCCCCCCCCCCCCCCCCCCCCCCCCCCC')$$, 'codigo_ja_vinculado');
select public.vincular_codigo('DDDDDDDDDDDDDDDDDDDDDDDDDDDD');
select public.criar_compartilhamento(repeat('9', 64));
commit;

-- Visitante anônimo (se um dia ligarem o login anônimo) não é paciente.
begin;
select teste.entrar('authenticated', '00000000-0000-0000-0000-0000000000b3');
select set_config('request.jwt.claims', '{"role":"authenticated","sub":"00000000-0000-0000-0000-0000000000b3","is_anonymous":true}', true);
select teste.espera_erro($$select * from public.criar_compartilhamento(repeat('8', 64))$$, 'nao_logado');
rollback;

-- Apagar o login pelo painel leva a conta junto e manda o pacote cifrado para a fila.
delete from auth.users where id = '00000000-0000-0000-0000-0000000000b3';
select teste.igual((select count(*) from public.contas_paciente where codigo = 'DDDDDDDDDDDDDDDDDDDDDDDDDDDD'), 0::bigint,
                   'conta some com o login');
select teste.igual((select count(*) from medcloud.compartilhamentos where usuario_id = '00000000-0000-0000-0000-0000000000b3'), 0::bigint, 'compartilhamento some com o login');
select teste.igual((select count(*) from medcloud.arquivos_para_apagar where bucket = 'compartilhamentos'), 3::bigint,
                   'pacote do login apagado foi para a fila');

-- Nada novo em medcloud é alcançável de fora.
select teste.igual((select count(*) from information_schema.role_table_grants
                     where table_schema = 'medcloud' and grantee in ('anon', 'authenticated', 'PUBLIC')), 0::bigint,
                   'medcloud fechado');
select teste.igual((select public from storage.buckets where id = 'compartilhamentos'), false, 'bucket privado');

-- ===== Proteções da tabela exames, do código e dos buckets =====

-- Conta apagada por fora (painel, cascata de auth.users): o código é aposentado.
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

-- Sem a linha de configuração, o banco exige o código novo.
begin;
delete from medcloud.config where chave = 'exige_codigo_novo';
select teste.igual(medcloud.exige_codigo_novo(), true, 'sem configuração exige o código novo');
select teste.entrar('authenticated', :'lab', '{"papel":"laboratorio"}');
select teste.espera_erro($$insert into public.exames (paciente_id, categoria) values ('510004', 'Lab')$$,
                         'codigo_paciente_invalido');
rollback;

-- Usuário e senha do PACS saem em qualquer formato.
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

-- Tabela exames: nada direto para visitante; conta logada só insere (e o RLS deixa só o laboratório).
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


-- Bucket do backup: privado e sem regra para visitante ou conta logada.
select teste.igual((select public from storage.buckets where id = 'backups'), false, 'bucket backups privado');
begin;
select teste.entrar('authenticated', :'lab', '{"papel":"laboratorio"}');
select teste.espera_erro($$insert into storage.objects (bucket_id, name) values ('backups', 'x.sql.gz.age')$$,
                         'row-level security');
rollback;
