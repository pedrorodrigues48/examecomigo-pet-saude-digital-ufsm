-- Desfaz a FASE 1, recriando regras equivalentes às de 01/12/2026.
-- As definições exatas originais ficam salvas no PR que aplicar a fase 1.
-- Use só se algo parar de funcionar depois de aplicar fase1_so_laboratorio_envia.sql.
-- Atenção: isso reabre o banco para qualquer pessoa enviar, alterar e apagar.

begin;

-- Trava: este arquivo só vale logo depois da fase 1. Com a fase 2 aplicada, ele abriria o banco
-- (envio, troca e remoção de laudos por qualquer pessoa) por cima das regras novas.
do $$
begin
  if to_regnamespace('medcloud') is not null then
    raise exception 'A fase 2 já foi aplicada: desfazer a fase 1 agora abriria o banco para qualquer pessoa. Nada foi alterado.';
  end if;
end
$$;

drop policy if exists "laboratorio insere exames" on public.exames;
drop policy if exists "laboratorio envia laudos" on storage.objects;

create policy "Permitir inserção pública do portal" on public.exames
  for insert to anon with check (true);

create policy "PermitirUploadPublico" on storage.objects
  for insert to public with check (bucket_id = 'laudos');
create policy "Liberar Geral 1goc2i0_2" on storage.objects
  for update to public using (bucket_id = 'laudos');
create policy "Liberar Geral 1goc2i0_3" on storage.objects
  for delete to public using (bucket_id = 'laudos');

update storage.buckets
   set file_size_limit = null,
       allowed_mime_types = null
 where id = 'laudos';

commit;
