# Segurança do banco (Supabase)

Como os dados ficam protegidos hoje e o que ainda falta. Os dados são de saúde (LGPD, dado sensível).

## Como funciona

- **Projeto** `wkmbkipygdjinlezlftt`, plano grátis, região us-east-1 (EUA). O workflow
  `manter-supabase-ativo.yml` evita que o projeto pause por falta de uso.
- **Laboratório.** Só conta marcada como laboratório (`app_metadata.papel = 'laboratorio'`) envia exame e
  PDF. O portal recusa entrar com outra conta. Conta nova do laboratório: convidar em
  **Authentication > Users > Invite** e rodar `fase3_1_papel_laboratorio.sql` com o e-mail dela.
- **Paciente.** Entra no app com e-mail e senha. A conta fica ligada a um código secreto de 28
  caracteres (140 bits), que o laboratório usa para enviar exames. O banco guarda o SHA-256 do código
  em `exames`; o código em texto fica só em `contas_paciente`, que só o dono lê.
- **O servidor não guarda exames, só os segura em trânsito.** O app baixa o exame, salva no celular e
  confirma; aí a linha e o PDF são apagados. O que ninguém confirmar some em 30 dias (cron diário).
- **PDFs.** Bucket `laudos` privado, nomes aleatórios (UUID). O app pede à API um link de 5 minutos;
  quem confere o dono é o banco.
- **Tabela `exames`.** Visitante não tem acesso nenhum; conta logada só insere (o RLS deixa só o
  laboratório). O paciente lê pelas funções `meus_exames_pendentes` e `confirmar_recebimento`.
- **PACS.** Usuário e senha nunca são gravados; só o endereço do visualizador (https).
- **Chave secreta** (`sb_secret_...`) só nas variáveis da Vercel. O app e o portal usam a chave
  publicável, que é pública de propósito.
- **Apagar a conta** apaga tudo do paciente no servidor e o login.

## Arquivos SQL

Aplicados em produção, nesta ordem. Cada um tem um `_desfazer`; os que reabririam o banco se recusam a
rodar quando já há uma fase posterior. Testes: `bash supabase/testes/rodar.sh` (também no CI).

| Arquivo | O que faz |
| --- | --- |
| `fase1_so_laboratorio_envia.sql` | Só conta logada envia exame e PDF |
| `fase2_1_preparar.sql` / `fase2_2_fechar.sql` | Código secreto do paciente, bucket privado, fim da leitura pública |
| `fase3_1_papel_laboratorio.sql` | Só conta de laboratório envia |
| `fase3_2_contas_e_compartilhamento.sql` | Conta do paciente, caixa de exames, compartilhamento com o médico |
| `fase3_3_ajustes_de_seguranca.sql` | Ajustes da revisão de 17/12/2026 e bucket `backups` |
| `fase3_4_fim_do_app_antigo.sql` | Tira a leitura pelo código sem login (app 2.0.0) e o ID antigo de 6 dígitos. **Ainda não aplicado** |

Rodar no SQL Editor do Supabase. Cada arquivo roda numa transação e pode rodar mais de uma vez.

## API (Vercel)

Rotas em `portal-laboratorio/api/_conta.py`. O paciente manda o próprio login (JWT); a API o repassa
ao banco com a chave publicável, e **o banco** confere o dono. A chave secreta só assina links,
apaga arquivos, apaga o login e chama as funções reservadas.

| Rota | Quem | O que faz |
| --- | --- | --- |
| `POST /api/caixa/laudo-link` | paciente logado | link de 5 min do PDF de um exame pendente |
| `POST /api/caixa/confirmar` | paciente logado | apaga as linhas e os PDFs dos exames já salvos no celular |
| `POST /api/compartilhamento` | paciente logado | cria o compartilhamento e devolve o link de envio do arquivo cifrado |
| `POST /api/compartilhamento/encerrar` | paciente logado | encerra antes da hora e apaga o arquivo |
| `POST /api/compartilhamento/abrir` | médico, sem login | link de 60 s do arquivo cifrado (limite por origem) |
| `POST /api/conta/apagar` | paciente logado | apaga tudo no servidor e o login |
| `GET /api/limpeza` | Vercel Cron (`CRON_SECRET`) | diária: vencidos, 30 dias, fila de arquivos e sobras com mais de 3 h no bucket `compartilhamentos` |

Variáveis na Vercel: `SUPABASE_SECRET_KEY` (já existe), `CRON_SECRET` (32+ caracteres
aleatórios; a Vercel manda no cabeçalho do cron) e `ORIGEM_SECRET` (32+ caracteres aleatórios, só
para o HMAC do IP; sem ela, a página do médico responde 503). Opcional: `SUPABASE_PUBLISHABLE_KEY`.

A leitura do PDF (`POST /api/process-pdf` e `/api/parse-pdf`) também exige login: qualquer conta
logada (laboratório ou paciente), conferida no Supabase Auth. Visitante e conta anônima recebem 401.

## Compartilhamento com o médico: formato e ameaças

**Formato** (o app e a página do médico seguem exatamente isto):

- Código curto: 16 caracteres base32 Crockford (80 bits, aleatórios no celular), mostrado como
  `XXXX-XXXX-XXXX-XXXX`. O QR é `https://<portal>/medico.html#<código>`: o que vem depois do `#` não é
  enviado ao servidor por nenhum navegador.
- HKDF-SHA256 com o código normalizado (maiúsculas, sem hífen) como segredo e sal
  `medcloud-compartilhamento-v1`: `info = "chave"` dá os 32 bytes da chave AES-256-GCM;
  `info = "busca"` dá 32 bytes que, em hex, são o identificador de busca enviado à API (o banco
  guarda só o SHA-256 dele).
- Arquivo: `0x01` (versão) + IV de 12 bytes aleatórios + texto cifrado com a etiqueta GCM de 16
  bytes. O texto é o JSON dos exames escolhidos, com os PDFs em base64.

**Ameaças e o que segura:**

| Ameaça | Defesa |
| --- | --- |
| Quem lê o servidor (Vercel, Supabase, backup) lê os exames compartilhados | Só existe o arquivo cifrado; a chave sai do código, que nunca chega ao servidor (no QR, vai depois do `#`). |
| Adivinhar um código pela página do médico | 80 bits; 20 erros em 15 min bloqueiam a origem (HMAC do IP; IPv6 contado por /64); 30 min de validade. |
| Força bruta fora do ar com o banco e o arquivo vazados | 2^80 tentativas de HKDF/SHA-256 por código; inviável antes de o arquivo sumir. |
| Link copiado ou repassado | Vale 30 min, no máximo 50 aberturas; o paciente vê cada abertura e pode encerrar antes. |
| Médico guarda o que viu | Fora do alcance técnico: a página não salva nada e limpa a tela ao vencer, mas uma captura de tela sempre é possível. Fica no aviso de privacidade. |
| Paciente sem conta, conta de laboratório, login anônimo | O banco recusa (`exige_paciente_logado`). |

## Pendências

| O que | Quem |
| --- | --- |
| Aviso de privacidade (LGPD) no app e no portal: controlador, finalidade, onde os dados ficam, prazo, direitos e contato | Equipe |
| Banco nos EUA. Para dado sensível o ideal é São Paulo (`sa-east-1`); exige projeto novo. O momento mais barato é antes de ter dado real | Equipe |
| Apagar os exames e PDFs de teste antes de começar o uso real | Administrador |
| Painel do Supabase: senha mínima de 8 caracteres ou mais, login anônimo desligado, chaves antigas (JWT) desligadas quando nada mais as usar | Administrador |
| Verificação em 2 etapas nas contas do GitHub, Supabase, Vercel e Expo de quem administra | Cada pessoa |
| Ligar o backup semanal ([BACKUP-BANCO.md](BACKUP-BANCO.md)) quando o app entrar em uso | Administrador |
| O sinal `<`/`>` de um valor (ex.: "PCR < 0,5") se perde no banco | Código |
| O proxy `/supabase/*` na Vercel junta todos os usuários do portal num IP só (limite de login por IP) | Código |
