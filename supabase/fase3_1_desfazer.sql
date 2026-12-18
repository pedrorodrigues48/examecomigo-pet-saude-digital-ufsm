-- MedCloud - desfaz supabase/fase3_1_papel_laboratorio.sql
-- Volta à regra da fase 1: qualquer pessoa logada envia exame e PDF.
-- ANTES DE RODAR: desligue *Allow new users to sign up* (Authentication > Providers > Email).
-- Com o cadastro de pacientes aberto, isso deixaria qualquer paciente enviar exame.
-- A marca "papel" nas contas fica (não atrapalha nada).

begin;

-- Trava: com a fase 3.2 aplicada o cadastro de pacientes está em uso. Voltar à regra da fase 1
-- deixaria qualquer paciente enviar exame para o código de outra pessoa.
do $$
begin
  if to_regclass('public.contas_paciente') is not null then
    raise exception 'A fase 3.2 já foi aplicada: desfazer a fase 3.1 agora deixaria qualquer paciente enviar exame. Nada foi alterado.';
  end if;
end
$$;

drop policy if exists "laboratorio insere exames" on public.exames;
create policy "laboratorio insere exames"
  on public.exames
  for insert
  to authenticated
  with check (true);

drop policy if exists "laboratorio envia laudos" on storage.objects;
create policy "laboratorio envia laudos"
  on storage.objects
  for insert
  to authenticated
  with check (bucket_id = 'laudos');

commit;
