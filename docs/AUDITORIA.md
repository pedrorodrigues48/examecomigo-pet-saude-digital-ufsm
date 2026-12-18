# Auditoria do ExameComigo (16/11/2026)

Revisão de todo o código do repositório (portal do laboratório + API de leitura de PDF).
Na época, o app do paciente (React Native) ainda não estava no repositório. Ele entrou depois (D1) e foi revisado na passada de dezembro, mais abaixo.

Ferramentas usadas: leitura manual, `ruff` (lint + regras de segurança), `bandit`, `pip-audit`
(nenhuma vulnerabilidade conhecida nas dependências) e busca de segredos no histórico
(nenhuma chave secreta encontrada; só a chave pública do Supabase).

Prioridade: **P0** = corrigir antes de qualquer coisa, **P1** = logo depois, **P2** = quando der.

## Situação (atualizado em 01/12/2026, fase 2)

| Situação | Itens |
| --- | --- |
| Resolvido | V1 a V11, S12 (APK no repositório do projeto), S6 (tamanho e tipo; falta limite de requisições), S7, S8, S9, S11, D2, D3, D6, D7 |
| Resolvido em parte | S3 (login real com Supabase Auth pronto; falta convidar os usuários), S10 (a API valida; falta o bucket) |
| Pronto para aplicar | S2, S10 e o fim de alterar/apagar PDF por qualquer pessoa (ver [SEGURANCA-BANCO.md](SEGURANCA-BANCO.md), fase 1) |
| Pronto para aplicar (fase 2) | S1, S4, S5 (ver [SEGURANCA-BANCO.md](SEGURANCA-BANCO.md), fase 2; exige o app 2.0.0) |
| Resolvido (app no repositório) | D1 |
| Aberto | S13, D4, D5, D8, D9 |

## Segurança

| ID | Prioridade | Problema | Onde |
| --- | --- | --- | --- |
| S1 | P0 | **Qualquer pessoa pode ler os exames de qualquer paciente.** O app lê a tabela `exames` com a chave pública filtrando só pelo ID do paciente, que tem 6 dígitos (dá para testar todos). Pelo relatório, o RLS libera `SELECT` para a chave pública. | Supabase (RLS) + app |
| S2 | P0 | **Qualquer pessoa pode enviar exames falsos.** O `INSERT` e o upload usam a chave pública, que está no `app.js`. O login não protege nada. | `app.js`, Supabase |
| S3 | P0 | **Login falso.** Usuário/senha `admin`/`1234` no `app.js` (em base64), e a mensagem de erro mostra a senha: "Dica: admin / 1234". | `app.js` `fazerLogin` |
| S4 | P0 | **Laudos com link público.** `getPublicUrl` no bucket `laudos`: quem tiver o link abre o PDF, para sempre. | `app.js` |
| S5 | P0 | **Senha do PACS em texto puro** no banco e enviada ao app. | `api/index.py`, `app.js` |
| S6 | P1 | API de leitura sem autenticação, sem limite de tamanho do PDF e sem limite de requisições (dá para derrubar). | `api/index.py` |
| S7 | P1 | CORS liberado para qualquer site (`*`) junto com `allow_credentials`. | `api/index.py` |
| S8 | P1 | Scripts de CDN sem versão fixa e sem verificação (`@phosphor-icons/web` sem versão, `supabase-js@2`). Se o CDN for comprometido, roda código no portal. | `index.html` |
| S9 | P1 | Sem cabeçalhos de segurança (CSP, X-Frame-Options etc.) na Vercel. | `vercel.json` |
| S10 | P1 | Arquivo enviado não é validado no servidor (só `accept=".pdf"` no navegador). | `app.js`, Supabase Storage |
| S11 | P2 | Erros internos devolvidos ao usuário (`{"error": str(e)}`) e status 200 em caso de erro. | `api/index.py` |
| S12 | P2 | APK baixado do repositório de outra pessoa (`tiaginhoeumesmo-oss`). Se mudar, os usuários baixam outra coisa. | `index.html` |
| S13 | P2 | LGPD: dados de saúde sem termo de consentimento, sem registro de quem acessou e sem prazo de guarda. | Projeto todo |

## Valores errados no exame ("inventa número")

| ID | Prioridade | Problema | Exemplo |
| --- | --- | --- | --- |
| V1 | P0 | Pega o número do valor de referência | `Glicose: 70 a 99` vira 70 |
| V2 | P0 | Pega a data | `Glicose 15/11/2026 92` vira 15 |
| V3 | P0 | Pega número que faz parte do nome | `Vitamina D 25-OH 32,1` vira 25 |
| V4 | P0 | Ponto de milhar lido como decimal | `Leucócitos 4.500` vira 4,5 |
| V5 | P0 | Linfócitos/monócitos/eosinófilos/basófilos pegam o maior número da linha (a referência) | `30 % 1350 /mm³ 900 a 2900` vira 2900 |
| V6 | P1 | Pontilhado vira valor e quebra (`NaN`) | `Fosfatase .... 80` vira `...` |
| V7 | P1 | Siglas curtas sem limite de palavra (FA, AST, ALT, LH, TAP, PCR) | `RT-PCR 2` vira Proteína C Reativa 2 |
| V8 | P1 | Valores digitados à mão são descartados sem aviso quando o ID do paciente fica vazio e a leitura automática acha algo | `app.js` `sendFile` |
| V9 | P1 | Nenhuma tela de conferência: o que foi lido vai direto para o paciente | `app.js` |
| V10 | P2 | Ferro Sérico nunca é lido (falta `\s*` no regex) | `Ferro Sérico 80` |
| V11 | P2 | ID do paciente pode pegar outro número após "Registro" ou "Paciente" | `api/index.py` |

## Desenvolvimento

| ID | Prioridade | Problema | Onde |
| --- | --- | --- | --- |
| D1 | P0 | App do paciente fora do repositório (só um `.rar` de 1,87 GB no Drive) | Drive |
| D2 | P0 | Nenhum teste automático, nem laudos de exemplo | repo |
| D3 | P1 | Código duplicado/morto: `medcloud-python-backend/` e `portal-laboratorio/backend/` são versões antigas da API | repo |
| D4 | P1 | Esquema do banco (tabelas, RLS, buckets) não está versionado; ninguém sabe como recriar | Supabase |
| D5 | P1 | Endereço e chave do Supabase fixos no código, sem separar desenvolvimento e produção | `app.js` |
| D6 | P1 | Leitura automática não funciona local (o portal chama `/api/...` no mesmo endereço) | `app.js`, README |
| D7 | P2 | Dependências Python sem versão fixa (`fastapi`, `PyMuPDF`) | `requirements.txt` |
| D8 | P2 | Muito estilo inline no HTML e funções globais em `window` | `index.html`, `app.js` |
| D9 | P2 | Relatório cita "IA na nuvem" e correção pelo nome do arquivo, mas o código só tem regex. Documentação desatualizada. | README, relatório |

## Ordem sugerida

1. **D1, D2**: trazer o app do paciente pro repo e criar laudos de teste.
2. **S1 a S5**: segurança dos dados (login real com Supabase Auth, RLS por usuário, links assinados com validade curta, tirar senha do PACS).
3. **V1 a V9**: leitura correta + tela de conferência.
4. **D3 a D6**: limpeza e ambiente local.
5. Funcionalidades novas (QR code do site, QR code do médico).

## Revisão de 02/12/2026

Nova passada no portal, na API, no app do paciente e no banco: segurança, acessibilidade (WCAG 2.2 AA),
LGPD e segurança do paciente, e a leitura dos laudos. Os itens corrigidos estão em PRs separados; o
resto depende de decisão da equipe ou de alguém com acesso ao painel do Supabase/Vercel.

### Corrigido (PR aberto)

| ID | Problema | PR |
| --- | --- | --- |
| R1 | Leitura do PDF grava a unidade do catálogo mesmo quando o laudo usa outra (`88 umol/L` vira `88 mg/dL`) | #26 |
| R2 | Dois valores diferentes do mesmo exame no laudo: o primeiro vence sem aviso; sinal negativo e número quebrado viram valor | #26 |
| R3 | Limite de 10 MB na API, mas a Vercel corta em 4,5 MB; leitura do PDF trava o servidor; falso "Acesso PACS" | #27 |
| R4 | Clique duplo envia o mesmo laudo duas vezes; sem internet, botões falham em silêncio | #28 |
| R5 | Nome original do PDF (com nome ou CPF do paciente) gravado no banco e mostrado no app | #28 |
| R6 | Acessibilidade do portal: foco quase invisível, erros sem anúncio, campos da conferência sem nome | #29 |
| R7 | App mostra o valor sem a referência do laudo e sem dizer se está fora da faixa; gráfico lê "5,2" como 5 | #30 |
| R8 | Campos manuais do portal gravam referência genérica ("12 - 17") como se fosse do laudo | #30 |
| R9 | Notificação na tela bloqueada revela o tipo de exame ("Anatomopatológicos") | #31 |
| R10 | Android copia exames e PDFs para o backup do Google sem o paciente escolher | #31 |
| R11 | Restauração do backup pode deixar código e lista desencontrados; backup do Drive acumula cópias do código | #31 |
| R12 | Sem backup do banco | #32 (precisa dos segredos) |
| R13 | CI sem checagem de tipos do app e sem permissões mínimas | #33 |
| R21 | Backup do Google Drive no app (frágil, quebra quando a chave de assinatura muda). Troca de celular agora é digitando o código do aparelho antigo | #52 |
| R24 | `app/index.tsx` grande demais: lógica de sincronização foi para `hooks/useExames.ts`, e filtros e histórico para arquivos próprios | #52 |

### Precisa de decisão ou de acesso ao painel

| ID | Prioridade | O que fazer | Quem |
| --- | --- | --- | --- |
| R15 | P0 | Cadastro aberto no Supabase (**Allow new users to sign up** ligado): qualquer pessoa cria conta e envia exame. Decisão de 08/12/2026: o cadastro fica aberto, para pacientes. Só conta marcada como laboratório envia exame (`supabase/fase3_1_papel_laboratorio.sql`, ver `docs/SEGURANCA-BANCO.md`, fase 3). Enquanto esse SQL não rodar, qualquer conta logada envia exame: o cadastro fica desligado até lá | Equipe |
| R16 | P1 | Aviso de privacidade (LGPD) no app e no portal: quem é o controlador, finalidade, onde os dados ficam (EUA), por quanto tempo, direitos do titular e contato | Equipe + orientação |
| R17 | P1 | Banco em `us-east-1` (EUA). Para dado sensível, o ideal é `sa-east-1` (São Paulo); exige projeto novo e migração | Equipe |
| R19 | P1 | O sinal `<`/`>` (ex.: "PCR < 0,5") se perde: o banco descarta o campo `operador`. Exige mudar `medcloud.sem_senha_pacs` | Supabase |
| R20 | P2 | Botão "Ler valores do PDF" no app grava valores sem conferência do laboratório. Remover, ou marcar "não conferido" | Equipe |
| R22 | P2 | Proxy `/supabase/*` na Vercel junta todos os usuários num IP só (limite de login por IP vira um só). Desde 18/12 o proxy só repassa login, tabela e envio de laudo (R31); o IP único continua | Equipe |
| R23 | P2 | Bordas dos campos com contraste abaixo de 3:1 (`--borda-campo`); corrigir escurece um pouco o visual | Equipe |

### Resolvido depois

| ID | O que foi feito | Quando |
| --- | --- | --- |
| R14 | `supabase/fase2_2_fechar.sql` rodado em produção: a tabela `exames` e o bucket `laudos` fecharam para visitantes (conferido) | 17/12/2026 |
| R18 | A leitura do PDF (`/api/process-pdf` e `/api/parse-pdf`) exige login (laboratório ou paciente). O app manda o login; sem conta, o botão "Ler valores do PDF" pede para entrar (R26) | 18/12/2026 |

## Revisão de segurança de 18/12/2026

Depois de fechar o banco (R14), nova passada de segurança no repositório inteiro: regras do banco,
API, portal, app e workflows. Nada crítico no estado em produção. O que foi corrigido:

| ID | Gravidade | Problema | Correção |
| --- | --- | --- | --- |
| R25 | Alta | `fase1_desfazer.sql`, `fase2_desfazer.sql` e `fase3_1_desfazer.sql` reabriam o banco (envio de exame por qualquer conta, bucket público) se rodados por engano com pacientes cadastrados | Cada um recusa rodar quando o banco já está numa fase posterior, sem mudar nada |
| R26 | Média | Leitura do PDF aberta para qualquer pessoa, sem limite: gasta CPU da Vercel | Exige login (ver R18). O portal e o app mandam o login |
| R27 | Média | Backup semanal guardado como *artifact* de um repositório público (cifrado, mas qualquer conta do GitHub baixava) | Vai para o bucket privado `backups` do Supabase; ficam as 5 últimas semanas. Conexão com `sslmode=require` |
| R28 | Média | Login apagado pelo painel do Supabase (fora do "apagar minha conta") deixava o código livre para ser ligado de novo e os exames sem prazo | `fase3_3`: gatilho aposenta o código quando a conta some |
| R29 | Baixa | Faltando a linha `exige_codigo_novo` em `medcloud.config`, o banco voltava a aceitar o ID antigo | `fase3_3`: sem configuração, exige o código novo |
| R30 | Baixa | `sem_senha_pacs` só limpava lista; um objeto com senha do PACS passava | `fase3_3`: limpa objeto também; outro formato vira nulo |
| R31 | Baixa | Proxy `/supabase/*` repassava o projeto Supabase inteiro pela origem do portal | Só `auth/v1`, `rest/v1` e envio para `storage/v1/object/laudos` |
| R32 | Baixa | `public.exames`: visitante e conta logada mantinham `update`, `delete` e `truncate` (só o RLS barrava) | `fase3_3`: só `insert` para conta logada (o RLS deixa só o laboratório) |
| R33 | Baixa | Na API, chamada ao Supabase sem login usava a chave secreta por omissão | O login virou parâmetro obrigatório: `jwt=` do paciente ou `jwt=COMO_SERVIDOR`, explícito |
| R34 | Baixa | `ORIGEM_SECRET` caía na chave secreta quando faltava; fora da Vercel, o IP vinha de cabeçalho que o cliente escreve | `ORIGEM_SECRET` obrigatório (32+ caracteres, senão 503). Cabeçalhos de IP só valem na Vercel |
| R35 | Baixa | App aceitava `EXPO_PUBLIC_API_URL` com `http://` (o login iria sem criptografia) | Só `https://` (ou `localhost` em desenvolvimento) |

Ficou de fora, de propósito:

| ID | O que | Por quê |
| --- | --- | --- |
| R36 | Quem souber o código de um paciente **sem conta** (app 2.0.0) pode ligá-lo à própria conta e confirmar (apagar) os exames pendentes antes do dono | Risco aceito até o app 2.0.0 sair de uso: o código tem 140 bits e já dá leitura sozinho. Ver [SEGURANCA-BANCO.md](SEGURANCA-BANCO.md) |
| R37 | MFA na conta do laboratório, `style-src 'unsafe-inline'` na CSP, lock com hash das dependências Python | Trabalho maior que o ganho agora |
| R38 | Política de senha do Supabase Auth (mínimo 10, proteção contra senha vazada) e conferir "Allow anonymous sign-ins" desligado | Só pelo painel do Supabase |
