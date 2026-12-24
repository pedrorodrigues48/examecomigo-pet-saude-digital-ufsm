-- ExameComigo - marca contas como laboratório
--
-- Só conta com essa marca envia exame e PDF. Ela fica em auth.users.raw_app_meta_data, que vai
-- dentro do login (JWT) e que o usuário não consegue mudar.
--
-- Antes: crie a conta em Authentication > Users > Invite e troque o e-mail de exemplo abaixo.
-- Rode no SQL Editor do Supabase. Se algum e-mail não existir, nada é aplicado.
-- Depois: quem já estava logado no portal precisa sair e entrar de novo.
--
-- Para tirar alguém do laboratório: apague a conta em Authentication > Users. O login já emitido
-- vale até expirar (1 hora).

do $$
declare
  v_emails text[] := array['laboratorio@exemplo.com'];  -- TROCAR (pode ser mais de um)
  v_marcadas int;
begin
  v_emails := array(select distinct lower(trim(e)) from unnest(v_emails) as e where trim(e) <> '');
  if 'laboratorio@exemplo.com' = any (v_emails) then
    raise exception 'Troque o e-mail de exemplo pelo e-mail do laboratório antes de rodar.';
  end if;

  update auth.users
     set raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb) || '{"papel": "laboratorio"}'::jsonb
   where lower(email) = any (v_emails);
  get diagnostics v_marcadas = row_count;

  if v_marcadas <> cardinality(v_emails) then
    raise exception 'Achei % de % e-mails em auth.users. Confira a lista.', v_marcadas, cardinality(v_emails);
  end if;
end
$$;

-- Conferência:
--   select email, raw_app_meta_data ->> 'papel' as papel from auth.users order by email;
