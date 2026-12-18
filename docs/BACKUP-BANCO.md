# Backup semanal do banco

O plano grátis do Supabase não faz backup. O workflow
[`backup-supabase.yml`](../.github/workflows/backup-supabase.yml) faz uma cópia por semana, no domingo
de madrugada:

1. `pg_dump` dos schemas `public`, `auth` e `medcloud`;
2. comprime e **criptografa com [age](https://age-encryption.org)** antes de gravar qualquer arquivo;
3. guarda o arquivo criptografado no bucket **privado** `backups` do Supabase e apaga os antigos,
   ficando só as 5 últimas semanas.

Nunca vira *artifact* do GitHub: o repositório é público e qualquer conta do GitHub baixaria. A
conexão com o banco exige TLS (`sslmode=require`). Quem não tem a chave privada não abre o arquivo.

## Configurar (uma vez, uns 10 minutos)

### 1. Gerar o par de chaves

No seu computador, instale o age (`winget install FiloSottile.age`) e rode:

```
age-keygen -o medcloud-backup.key
```

O comando mostra a chave pública (`age1...`). O arquivo `medcloud-backup.key` é a **chave privada**:

- guarde num lugar seguro **fora do GitHub** (gerenciador de senhas ou pendrive guardado);
- sem ela, nenhum backup pode ser aberto. Se ela vazar, quem tiver o arquivo vê os dados.

### 2. Pegar o endereço do banco

No Supabase: **Connect** (topo da página) > **Session pooler**. Copie a URI (porta **5432**) e troque
`[YOUR-PASSWORD]` pela senha do banco. Use o *pooler*: a conexão direta é só IPv6 e o GitHub não alcança.

### 3. Cadastrar os segredos no GitHub

No repositório: **Settings > Secrets and variables > Actions > New repository secret**:

| Nome | Valor |
| --- | --- |
| `SUPABASE_DB_URL` | a URI do passo 2 |
| `AGE_PUBLIC_KEY` | a chave pública `age1...` do passo 1 |
| `SUPABASE_SECRET_KEY` | a chave secreta (`sb_secret_...`), a mesma da Vercel. Só grava no bucket |

O bucket `backups` é criado por `supabase/fase3_3_ajustes_de_seguranca.sql` (rode antes).

### 4. Testar

**Actions > Backup semanal do banco > Run workflow**. Deve terminar verde, e o arquivo aparece no
Supabase em **Storage > backups**.

## Restaurar

1. No Supabase, **Storage > backups**: baixe o arquivo da semana desejada.
2. Abra:
   ```
   age -d -i medcloud-backup.key medcloud-AAAA-MM-DD.sql.gz.age | gunzip > medcloud.sql
   ```
3. Restaure num projeto **novo** (nunca por cima do de produção sem antes conferir):
   ```
   psql "URI_DO_PROJETO_NOVO" -f medcloud.sql
   ```

Os **PDFs** (bucket `laudos`) não entram neste backup, só o banco. Para eles, veja a seção abaixo.

## Limites e decisões em aberto

- **Mesmo projeto**: o backup fica no próprio Supabase. Protege contra dado apagado ou estragado,
  mas não contra perder o projeto inteiro. Baixe uma cópia de vez em quando, ou leve para o Drive
  institucional da UFSM.
- **PDFs dos laudos**: não estão no backup. Dá para acrescentar uma cópia do bucket depois.
- **Região do banco**: o projeto está em `us-east-1` (EUA). Para a LGPD, o ideal é `sa-east-1`
  (São Paulo). Isso exige criar um projeto novo e migrar (ver [SEGURANCA-BANCO.md](SEGURANCA-BANCO.md)).
