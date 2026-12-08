-- =====================================================================================
-- CASAMENTO THIAGO & MARIA JÚLIA — SCHEMA SUPABASE
-- =====================================================================================
-- Como rodar: Supabase Dashboard > SQL Editor > New query > cole tudo > Run.
-- Idempotente: pode rodar mais de uma vez sem quebrar.
--
-- Modelo de dados: uma tabela por coleção do app, mais uma tabela `settings`
-- de linha única (id = 1) para as configurações do evento.
--
-- Segurança em três camadas:
--   1. Leitura pública (anon) liberada — o site precisa mostrar os dados.
--   2. Escrita bloqueada para anon. Só passa quem estiver autenticado E com
--      papel 'casal'. O perfil cerimonialista é travado em leitura NO SERVIDOR.
--   3. A senha nunca é comparada no navegador: a função login_admin() faz a
--      verificação no banco, com hash + salt, e devolve um token de sessão.
-- =====================================================================================

-- Extensões necessárias
create extension if not exists "pgcrypto" with schema extensions;

-- =====================================================================================
-- 1. CONFIGURAÇÕES DO EVENTO (linha única)
-- =====================================================================================
create table if not exists public.settings (
  id                    integer primary key default 1 check (id = 1),
  bride_name            text not null default 'Maria Júlia',
  groom_name            text not null default 'Thiago',
  couple_display        text not null default 'Thiago & Maria Júlia',
  couple_initials       text not null default 'T & M',
  wedding_date          text not null default '2027-10-16T10:15:00',
  blessing_date         text not null default '2026-12-08T19:30:00',
  wedding_date_br       text not null default '16 de Outubro de 2027',
  wedding_date_short    text not null default '16.10.2027',
  wedding_date_slash    text not null default '16/10/2027',
  city                  text not null default 'Natal/RN',
  ceremony_church       text not null default 'Igreja de Nossa Senhora da Conceição',
  ceremony_neighborhood text not null default 'Nova Parnamirim — Natal/RN',
  ceremony_time         text not null default '10h15',
  ceremony_capacity     integer not null default 60,
  reception_venue       text not null default 'Kelly Brito Buffet',
  reception_neighborhood text not null default 'Nova Parnamirim / Natal',
  reception_time        text not null default '12h30',
  reception_capacity    integer not null default 50,
  dress_code            text not null default 'Passeio Completo / Esporte Fino Elegante',
  rsvp_deadline_br      text not null default '31 de Agosto de 2027',
  bible_verse           text not null default '"O amor tudo sofre, tudo crê, tudo espera, tudo suporta."',
  blessing_label        text not null default 'Bênção das Alianças',
  blessing_date_br      text not null default '08 de Dezembro de 2026',
  blessing_date_short   text not null default '08/12/2026',
  pix_key               text not null default 'casamentothiagomariajulia@gmail.com',
  pix_holder            text not null default 'Thiago e Maria Julia',
  pix_city              text not null default 'Natal',
  contact_help          text not null default 'Thiago',
  whatsapp_number       text not null default '',
  budget_ceiling        numeric(12,2) not null default 25000,
  updated_at            timestamptz not null default now()
);

-- =====================================================================================
-- 2. COLEÇÕES
-- =====================================================================================

create table if not exists public.guests (
  id              bigint primary key,
  name            text not null,
  phone           text default '',
  role            text default 'Amigos',
  ceremony        boolean not null default true,
  lunch           boolean not null default false,
  companions      integer not null default 0,
  companion_names jsonb not null default '[]'::jsonb,
  status          text not null default 'pendente',
  diet            text default 'Nenhuma',
  created_at      date default current_date,
  updated_at      timestamptz not null default now()
);

create table if not exists public.seating (
  table_id   bigint primary key,
  name       text not null,
  capacity   integer not null default 8,
  guest_ids  jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now()
);

create table if not exists public.tasks (
  id         bigint primary key,
  fase       text not null,
  tarefa     text not null,
  prazo      date,
  resp       text default 'Casal',
  prio       text default 'media',
  status     text not null default 'pendente',
  updated_at timestamptz not null default now()
);

create table if not exists public.vendors (
  id            bigint primary key,
  nome          text not null,
  categoria     text default '',
  contato       text default '',
  valor_cotado  numeric(12,2) not null default 0,
  valor_fechado numeric(12,2) not null default 0,
  status        text not null default 'Cotando',
  contrato      boolean not null default false,
  obs           text default '',
  updated_at    timestamptz not null default now()
);

create table if not exists public.budget_items (
  id         bigint primary key,
  categoria  text not null,
  fornecedor text default '',
  previsto   numeric(12,2) not null default 0,
  realizado  numeric(12,2) not null default 0,
  sinal_pago numeric(12,2) not null default 0,
  status     text not null default 'Cotando',
  updated_at timestamptz not null default now()
);

create table if not exists public.godparents (
  id             bigint primary key,
  noivo          text default '',
  noiva          text default '',
  status         text not null default 'Pendente',
  convite_enviado boolean not null default false,
  presente_status text default 'Pendente',
  presente_obs   text default '',
  telefone       text default '',
  obs            text default '',
  updated_at     timestamptz not null default now()
);

create table if not exists public.gifts (
  id          bigint primary key,
  category    text not null default 'casa',
  title       text not null,
  description text default '',
  price       numeric(12,2) not null default 0,
  image       text default '',
  given_count integer not null default 0,
  updated_at  timestamptz not null default now()
);

create table if not exists public.messages (
  id         bigint primary key,
  author     text not null,
  relation   text default '',
  content    text not null,
  date       text default '',
  approved   boolean not null default true,
  created_at timestamptz not null default now()
);

-- RSVPs: escrita pública (o convidado confirma), leitura só para os noivos.
create table if not exists public.rsvps (
  id              bigint generated by default as identity primary key,
  name            text not null,
  phone           text default '',
  attending       boolean not null default false,
  ceremony        boolean not null default false,
  lunch           boolean not null default false,
  companions_count integer not null default 0,
  companion_names jsonb not null default '[]'::jsonb,
  diet            text default '',
  notes           text default '',
  submitted_at    timestamptz not null default now(),
  processed       boolean not null default false
);

create table if not exists public.audit_log (
  id          bigint generated by default as identity primary key,
  ts          timestamptz not null default now(),
  action      text not null,
  module      text default '',
  description text default '',
  author      text default ''
);

-- =====================================================================================
-- 3. AUTENTICAÇÃO POR SENHA (verificada no servidor)
-- =====================================================================================
-- Os noivos continuam digitando a MESMA senha de antes. A diferença é que a
-- comparação acontece aqui, no banco, e não no JavaScript do navegador.
--
-- `password_hash` guarda o digest SHA-256 com salt e 12.000 iterações, no mesmo
-- formato que o app já usa. Nenhuma senha em texto puro é armazenada.
-- =====================================================================================

create table if not exists public.admin_credentials (
  profile       text primary key check (profile in ('casal', 'cerimonialista')),
  salt          text not null,
  password_hash text not null,
  can_write     boolean not null default false,
  updated_at    timestamptz not null default now()
);

-- Sessões emitidas pelo login. O token é aleatório e expira.
create table if not exists public.admin_sessions (
  token      uuid primary key default gen_random_uuid(),
  profile    text not null references public.admin_credentials(profile) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '12 hours'),
  revoked    boolean not null default false
);

-- -------------------------------------------------------------------------------------
-- Função interna: SHA-256 iterado, espelhando exatamente o algoritmo do app.
-- -------------------------------------------------------------------------------------
create or replace function public.hash_password(p_pass text, p_salt text)
returns text
language plpgsql
immutable
as $$
declare
  v_hex text;
  i     integer;
begin
  v_hex := encode(digest(p_salt || '|' || p_pass, 'sha256'), 'hex');
  for i in 1..11999 loop
    v_hex := encode(digest(v_hex || p_salt, 'sha256'), 'hex');
  end loop;
  return v_hex;
end;
$$;

-- -------------------------------------------------------------------------------------
-- Função pública: login. Recebe perfil + senha, devolve token ou erro.
-- security definer para poder ler admin_credentials sem expor a tabela.
-- -------------------------------------------------------------------------------------
create or replace function public.login_admin(p_profile text, p_password text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_cred  public.admin_credentials%rowtype;
  v_token uuid;
begin
  select * into v_cred from public.admin_credentials where profile = p_profile;

  if not found then
    return jsonb_build_object('ok', false, 'error', 'perfil_invalido');
  end if;

  if public.hash_password(p_password, v_cred.salt) <> v_cred.password_hash then
    return jsonb_build_object('ok', false, 'error', 'senha_incorreta');
  end if;

  insert into public.admin_sessions (profile) values (p_profile)
  returning token into v_token;

  return jsonb_build_object(
    'ok', true,
    'token', v_token,
    'profile', p_profile,
    'can_write', v_cred.can_write
  );
end;
$$;

-- -------------------------------------------------------------------------------------
-- Função pública: valida um token de sessão.
-- -------------------------------------------------------------------------------------
create or replace function public.check_admin_session(p_token uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_row record;
begin
  select s.profile, s.expires_at, s.revoked, c.can_write
    into v_row
    from public.admin_sessions s
    join public.admin_credentials c on c.profile = s.profile
   where s.token = p_token;

  if not found then
    return jsonb_build_object('ok', false, 'error', 'sessao_invalida');
  end if;
  if v_row.revoked or v_row.expires_at < now() then
    return jsonb_build_object('ok', false, 'error', 'sessao_expirada');
  end if;

  return jsonb_build_object(
    'ok', true,
    'profile', v_row.profile,
    'can_write', v_row.can_write
  );
end;
$$;

-- -------------------------------------------------------------------------------------
-- Função pública: logout.
-- -------------------------------------------------------------------------------------
create or replace function public.logout_admin(p_token uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  update public.admin_sessions set revoked = true where token = p_token;
  return jsonb_build_object('ok', true);
end;
$$;

-- -------------------------------------------------------------------------------------
-- Função pública: troca de senha (exige token válido do perfil 'casal').
-- Assim os noivos podem trocar a senha sem editar SQL.
-- -------------------------------------------------------------------------------------
create or replace function public.change_admin_password(
  p_token uuid,
  p_profile text,
  p_new_password text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_check jsonb;
  v_salt  text;
begin
  v_check := public.check_admin_session(p_token);

  if (v_check->>'ok')::boolean is not true then
    return jsonb_build_object('ok', false, 'error', 'nao_autorizado');
  end if;
  if (v_check->>'profile') <> 'casal' then
    return jsonb_build_object('ok', false, 'error', 'somente_noivos');
  end if;
  if length(coalesce(p_new_password, '')) < 6 then
    return jsonb_build_object('ok', false, 'error', 'senha_curta');
  end if;

  -- Salt novo a cada troca
  v_salt := p_profile || '::' || encode(gen_random_bytes(8), 'hex');

  update public.admin_credentials
     set salt = v_salt,
         password_hash = public.hash_password(p_new_password, v_salt),
         updated_at = now()
   where profile = p_profile;

  -- Derruba as outras sessões do perfil alterado
  update public.admin_sessions
     set revoked = true
   where profile = p_profile and token <> p_token;

  return jsonb_build_object('ok', true);
end;
$$;

-- =====================================================================================
-- 4. AUTORIZAÇÃO DE ESCRITA
-- =====================================================================================
-- A escrita exige um token válido com can_write = true, enviado no header
-- `x-admin-token`. Sem isso, o banco recusa — mesmo que alguém chame a API
-- direto com a chave pública.
-- =====================================================================================

create or replace function public.is_admin_writer()
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_token uuid;
  v_ok    boolean := false;
begin
  begin
    v_token := nullif(current_setting('request.headers', true)::json->>'x-admin-token', '')::uuid;
  exception when others then
    return false;
  end;

  if v_token is null then
    return false;
  end if;

  select (c.can_write and not s.revoked and s.expires_at > now())
    into v_ok
    from public.admin_sessions s
    join public.admin_credentials c on c.profile = s.profile
   where s.token = v_token;

  return coalesce(v_ok, false);
end;
$$;

-- =====================================================================================
-- 5. ROW LEVEL SECURITY
-- =====================================================================================

alter table public.settings          enable row level security;
alter table public.guests            enable row level security;
alter table public.seating           enable row level security;
alter table public.tasks             enable row level security;
alter table public.vendors           enable row level security;
alter table public.budget_items      enable row level security;
alter table public.godparents        enable row level security;
alter table public.gifts             enable row level security;
alter table public.messages          enable row level security;
alter table public.rsvps             enable row level security;
alter table public.audit_log         enable row level security;
alter table public.admin_credentials enable row level security;
alter table public.admin_sessions    enable row level security;

-- admin_credentials e admin_sessions: ninguém acessa direto. Só via funções.
revoke all on public.admin_credentials from anon, authenticated;
revoke all on public.admin_sessions    from anon, authenticated;

-- ---- LEITURA PÚBLICA (o site precisa renderizar) ----
do $$
declare
  t text;
begin
  foreach t in array array['settings','guests','seating','tasks','vendors',
                           'budget_items','godparents','gifts','messages']
  loop
    execute format('drop policy if exists %I on public.%I', 'public_read_' || t, t);
    execute format(
      'create policy %I on public.%I for select to anon, authenticated using (true)',
      'public_read_' || t, t
    );
  end loop;
end $$;

-- ---- ESCRITA: só admin com can_write ----
do $$
declare
  t text;
begin
  foreach t in array array['settings','guests','seating','tasks','vendors',
                           'budget_items','godparents','gifts','messages','audit_log']
  loop
    execute format('drop policy if exists %I on public.%I', 'admin_write_' || t, t);
    execute format(
      'create policy %I on public.%I for all to anon, authenticated using (public.is_admin_writer()) with check (public.is_admin_writer())',
      'admin_write_' || t, t
    );
  end loop;
end $$;

-- ---- RSVP: convidado escreve, só admin lê ----
drop policy if exists rsvp_public_insert on public.rsvps;
create policy rsvp_public_insert on public.rsvps
  for insert to anon, authenticated
  with check (true);

drop policy if exists rsvp_admin_read on public.rsvps;
create policy rsvp_admin_read on public.rsvps
  for select to anon, authenticated
  using (public.is_admin_writer());

drop policy if exists rsvp_admin_update on public.rsvps;
create policy rsvp_admin_update on public.rsvps
  for update to anon, authenticated
  using (public.is_admin_writer())
  with check (public.is_admin_writer());

-- ---- AUDITORIA: leitura só admin ----
drop policy if exists audit_admin_read on public.audit_log;
create policy audit_admin_read on public.audit_log
  for select to anon, authenticated
  using (public.is_admin_writer());

-- ---- MENSAGENS: visitante publica, admin modera ----
-- O visitante pode INSERIR, mas não pode editar nem apagar mensagens alheias.
drop policy if exists messages_public_insert on public.messages;
create policy messages_public_insert on public.messages
  for insert to anon, authenticated
  with check (true);

-- Sem UPDATE/DELETE para visitante: só o admin (policy admin_write_messages acima)
-- cobre o caso. Como a policy de admin é FOR ALL, ela já permite update/delete.
-- Aqui garantimos que o insert público não abre update público:
revoke update, delete on public.messages from anon;

-- =====================================================================================
-- 8. RSVP — gravação pública e atômica
-- =====================================================================================
-- O convidado não tem token de admin, mas confirmar presença precisa:
--   1. registrar o RSVP,
--   2. atualizar (ou criar) o convidado correspondente no painel,
--   3. gravar o recado no mural, se houver,
--   4. registrar no histórico.
-- Fazer isso do navegador exigiria permissão de escrita em guests, o que abriria
-- o painel inteiro. Então fica numa função security definer com escopo estreito:
-- ela só toca o convidado cujo nome bate, e nada mais.
-- =====================================================================================
create or replace function public.submit_rsvp(
  p_name            text,
  p_phone           text,
  p_attending       boolean,
  p_ceremony        boolean,
  p_lunch           boolean,
  p_companions      integer,
  p_companion_names jsonb,
  p_diet            text,
  p_notes           text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_guest   public.guests%rowtype;
  v_new_id  bigint;
  v_status  text;
  v_lunch   boolean;
begin
  if coalesce(trim(p_name), '') = '' then
    return jsonb_build_object('ok', false, 'error', 'nome_obrigatorio');
  end if;

  v_status := case when p_attending then 'confirmado' else 'recusado' end;
  v_lunch  := case when p_attending then coalesce(p_lunch, false) else false end;

  -- 1) Registra o RSVP
  insert into public.rsvps (
    name, phone, attending, ceremony, lunch,
    companions_count, companion_names, diet, notes
  ) values (
    trim(p_name), coalesce(p_phone, ''), coalesce(p_attending, false),
    case when p_attending then coalesce(p_ceremony, false) else false end,
    v_lunch,
    case when p_attending then coalesce(p_companions, 0) else 0 end,
    coalesce(p_companion_names, '[]'::jsonb),
    coalesce(p_diet, ''), coalesce(p_notes, '')
  );

  -- 2) Atualiza o convidado existente (match por nome, sem diferenciar caixa)
  select * into v_guest
    from public.guests
   where lower(trim(name)) = lower(trim(p_name))
   limit 1;

  if found then
    update public.guests
       set status = v_status,
           ceremony = case when p_attending then coalesce(p_ceremony, false) else false end,
           lunch = v_lunch,
           companions = case when p_attending then coalesce(p_companions, 0) else 0 end,
           companion_names = case when p_attending then coalesce(p_companion_names, '[]'::jsonb) else '[]'::jsonb end,
           diet = coalesce(p_diet, diet)
     where id = v_guest.id;
  else
    -- Cria um convidado novo. id = timestamp em ms, igual ao app usa.
    v_new_id := (extract(epoch from clock_timestamp()) * 1000)::bigint;
    insert into public.guests (
      id, name, phone, role, ceremony, lunch, companions,
      companion_names, status, diet, created_at
    ) values (
      v_new_id, trim(p_name), coalesce(p_phone, ''), 'Amigos',
      case when p_attending then coalesce(p_ceremony, false) else false end,
      v_lunch,
      case when p_attending then coalesce(p_companions, 0) else 0 end,
      case when p_attending then coalesce(p_companion_names, '[]'::jsonb) else '[]'::jsonb end,
      v_status, coalesce(p_diet, ''), current_date
    );
  end if;

  -- 3) Recado vira mensagem no mural
  if coalesce(trim(p_notes), '') <> '' then
    insert into public.messages (id, author, relation, content, date)
    values (
      (extract(epoch from clock_timestamp()) * 1000)::bigint + 2,
      trim(p_name), 'Convidado Confirmado', trim(p_notes),
      to_char(current_date, 'DD/MM/YYYY')
    )
    on conflict (id) do nothing;
  end if;

  -- 4) Histórico
  insert into public.audit_log (action, module, description, author)
  values (
    'CRIADO', 'RSVP',
    'Resposta de ' || trim(p_name) || ': ' ||
      case when p_attending then 'presença confirmada' else 'não comparecerá' end ||
      case when v_lunch then ' (almoço)' else '' end,
    'Convidado (' || trim(p_name) || ')'
  );

  return jsonb_build_object('ok', true);
end;
$$;

grant execute on function public.submit_rsvp(text, text, boolean, boolean, boolean, integer, jsonb, text, text)
  to anon, authenticated;

-- =====================================================================================
-- 9. PERMISSÕES DE EXECUÇÃO
-- =====================================================================================
grant execute on function public.login_admin(text, text)          to anon, authenticated;
grant execute on function public.check_admin_session(uuid)        to anon, authenticated;
grant execute on function public.logout_admin(uuid)               to anon, authenticated;
grant execute on function public.change_admin_password(uuid, text, text) to anon, authenticated;
grant execute on function public.is_admin_writer()                to anon, authenticated;
grant execute on function public.hash_password(text, text)        to anon, authenticated;

-- =====================================================================================
-- 7. TRIGGER: updated_at automático
-- =====================================================================================
create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

do $$
declare
  t text;
begin
  foreach t in array array['settings','guests','seating','tasks','vendors',
                           'budget_items','godparents','gifts']
  loop
    execute format('drop trigger if exists trg_touch_%s on public.%I', t, t);
    execute format(
      'create trigger trg_touch_%s before update on public.%I for each row execute function public.touch_updated_at()',
      t, t
    );
  end loop;
end $$;
