# Multi-casal (leia primeiro)

A partir da migração `04_multicasal.sql`, **cada casal tem os próprios dados e o próprio login**.
Nada de casamento mora mais no `index.html`.

| | |
|---|---|
| Rodar uma vez | `04_multicasal.sql` (depois de 01, 02 e 03). O banco atual vira o casal `thiago-maju`; as senhas continuam as mesmas. |
| Criar casal novo | `05_novo_casal.sql` (nasce vazio; os noivos preenchem em Configurações) |
| Site público (convidados, sem login) | `index.html` (com 1 casal abre direto; com vários, `index.html?c=<codigo>`) |
| Painel (noivos e cerimonialista) | `painel.html` (arquivo separado, mesmo banco) |
| Login | código do casal + perfil (Noivos ou Cerimonialista) + senha |
| Cerimonialista | credencial **do mesmo casal**: vê só os **convidados confirmados** daquele casamento, em leitura (bloqueado no banco, não só na tela) |
| Visitante (sem login) | só lê configurações, presentes e mural do casal do link. Convidados, mesas, tarefas, fornecedores, padrinhos e orçamento exigem login dos noivos |
| Atualização automática | o painel confere o servidor a cada 30 s (o Realtime não enxerga a sessão do painel, então foi trocado por isso) |

Os passos 1 a 3 abaixo descrevem a instalação original; o Passo 3 (Realtime) deixou de ser necessário.

---

# Migração para o Supabase — passo a passo

O app já está pronto para rodar na nuvem. Falta criar o projeto no Supabase e
colar duas linhas de configuração. Depois disso, tudo que os noivos editarem no
painel aparece no site, em qualquer dispositivo.

---

## Antes de começar: o que muda

| | Antes | Depois |
|---|---|---|
| Onde os dados vivem | localStorage do navegador | Tabelas no Supabase |
| Quem vê o quê | cada dispositivo via a sua cópia | todos veem o mesmo dado |
| Edição dos noivos | só no próprio aparelho | de qualquer lugar, reflete no site |
| Senha | verificada no navegador | verificada no banco |
| Cerimonialista | travado em leitura na tela | travado em leitura **no servidor** |

As senhas continuam exatamente as mesmas. Ninguém precisa reaprender nada.

---

## Passo 1 — Criar o projeto no Supabase

1. Acesse https://supabase.com e crie uma conta (o plano gratuito basta).
2. **New project**. Escolha:
   - Nome: `casamento-thiago-maju`
   - Senha do banco: gere uma forte e **guarde** (não é a senha do painel).
   - Região: `South America (São Paulo)` — mais rápido para os convidados.
3. Espere o provisionamento (leva ~2 minutos).

## Passo 2 — Rodar os três SQLs

No painel do Supabase, abra **SQL Editor > New query** e rode **nesta ordem**,
um de cada vez (cole o arquivo inteiro e clique em **Run**):

1. `supabase/01_schema.sql` — cria tabelas, funções e as regras de acesso
2. `supabase/02_seed.sql` — carrega os dados atuais (17 convidados, 42 tarefas, etc.)
3. `supabase/03_credenciais.sql` — cria os dois logins

O terceiro deve devolver uma tabela com 2 linhas:

```
profile         | can_write | digest_len
casal           | true      | 64
cerimonialista  | false     | 64
```

Se aparecer isso, o banco está pronto.

## Passo 3 — Ligar o Realtime (para atualização automática)

Opcional, mas é o que faz a tela dos noivos atualizar sozinha quando o outro
edita. Em **Database > Replication**, ative a replicação para as tabelas:
`settings`, `guests`, `seating`, `tasks`, `vendors`, `budget_items`,
`godparents`, `gifts`, `messages`.

## Passo 4 — Pegar as credenciais

Em **Project Settings > API**, copie:

- **Project URL** — algo como `https://abcdefgh.supabase.co`
- **anon public key** — a chave longa que começa com `eyJ...`

> Use a chave **anon**, nunca a `service_role`. A anon é pública por design; a
> proteção real está nas políticas RLS que o passo 2 criou.

## Passo 5 — Colar no index.html

Abra `index.html` e procure por `SUPABASE_CONFIG` (perto da linha 2660):

```js
const SUPABASE_CONFIG = {
  url: "",       // <- cole o Project URL aqui
  anonKey: ""    // <- cole a anon key aqui
};
```

Fica assim:

```js
const SUPABASE_CONFIG = {
  url: "https://abcdefgh.supabase.co",
  anonKey: "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9..."
};
```

Salve. Pronto — o app passa a ler e gravar no Supabase automaticamente.

## Passo 6 — Testar

1. Abra o `index.html` no navegador.
2. Faça login com a senha dos noivos.
3. Edite algo (ex.: o nome da igreja em Configurações) e salve.
4. Volte ao **SQL Editor** e rode:
   ```sql
   select ceremony_church from public.settings where id = 1;
   ```
   O valor novo deve estar lá.
5. Abra o site em outro navegador ou no celular: a alteração aparece.

---

## O que os noivos podem editar

Tudo no painel, e tudo reflete no site:

- **Configurações** — nomes, data do casamento e da bênção (nas 4 formatações),
  cidade, igreja/bairro/horário/capacidade, buffet/bairro/horário/capacidade,
  traje, prazo de RSVP, versículo, Pix, contato de ajuda, WhatsApp e **teto do
  orçamento**
- **Convidados** — nome, telefone, grupo, cerimônia, almoço, acompanhantes,
  status, restrição alimentar
- **Mesas** — nome, capacidade, quem senta onde
- **Cronograma** — as 42 tarefas, com prazo, responsável, prioridade e status
- **Custos** — categoria, fornecedor, previsto, realizado, sinal, status
- **Fornecedores** — nome, categoria, contato, valores, contrato, observações
- **Padrinhos** — nomes, status do convite, presente
- **Presentes** — título, descrição, preço, quantidade dada
- **Mural** — mensagens dos convidados
- **Histórico** — auditoria de tudo que foi alterado

O perfil **cerimonialista** vê tudo mas não altera nada — e agora isso é
garantido pelo banco, não só pela tela.

---

## Trocar uma senha depois

Pelo próprio painel: **Configurações** (a ser adicionado), ou direto no SQL:

```sql
update public.admin_credentials
   set salt = 'casal::' || encode(gen_random_bytes(8), 'hex')
 where profile = 'casal';

update public.admin_credentials
   set password_hash = public.hash_password('NOVA_SENHA', salt)
 where profile = 'casal';
```

Ou use a função pronta, que exige estar logado como casal:

```sql
select public.change_admin_password('<seu-token>', 'casal', 'NOVA_SENHA');
```

---

## Segurança — o que está protegido e o que não está

**Protegido:**

- Senhas nunca ficam em texto puro (nem no arquivo, nem no banco).
- A verificação da senha acontece no banco, não no navegador.
- Toda escrita exige token de sessão válido com permissão de escrita.
- O cerimonialista não consegue gravar, mesmo chamando a API direto.
- A chave pública (anon) sozinha não escreve nada.
- Sessões expiram em 12 horas e podem ser revogadas no logout.

**Não protegido (limites honestos):**

- **Leitura é pública.** O site precisa mostrar convidados, orçamento e
  fornecedores para renderizar. Quem abrir o inspetor do navegador vê esses
  dados. Se a lista de convidados for sensível, dá para restringir a leitura de
  `guests` e `budget_items` ao admin — mas aí o site público perde o RSVP
  inteligente e os KPIs. É uma troca, não um bug.
- **Não há limite de tentativas no servidor.** O bloqueio de 5 tentativas é no
  navegador. Para blindar de verdade, ative rate limiting no Supabase
  (Auth > Rate Limits) ou na borda.
- **A auditoria é gravada pelo cliente.** Um admin mal-intencionado poderia
  omitir o próprio registro. Para auditoria à prova de fraude, mova o
  `logAudit` para um trigger no banco.

---

## Se algo der errado

**O site abre em branco ou sem dados**
Abra o console (F12). Se aparecer "Supabase não configurado", as duas linhas do
passo 5 não foram preenchidas. Se aparecer erro de RLS, os SQLs do passo 2 não
rodaram por completo.

**Login diz "Não foi possível falar com o servidor"**
A URL ou a anon key estão erradas, ou o projeto está pausado (o plano gratuito
pausa após 7 dias sem uso — basta reativar no painel).

**Edito e não salva**
Faça login de novo. O token expira em 12 horas. Se persistir, confira se a
função `is_admin_writer` existe:
```sql
select public.is_admin_writer();
```

**Quero voltar ao modo local**
Apague as duas linhas do `SUPABASE_CONFIG`. O app volta a usar localStorage
automaticamente, com os mesmos dados.

---

## Arquivos

```
supabase/
  01_schema.sql       tabelas, funções, RLS
  02_seed.sql         dados atuais
  03_credenciais.sql  os dois logins
  README.md           este guia
index.html.bak-*      backup antes da migração
```
