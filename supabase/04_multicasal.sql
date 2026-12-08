-- =====================================================================================
-- 04 — MULTI-CASAL: cada casal tem os próprios dados, o próprio login e a própria
--      cerimonialista. Nada é compartilhado entre casais.
-- =====================================================================================
-- Rode DEPOIS de 01, 02 e 03 (o banco atual vira o primeiro casal: 'thiago-maju').
-- É idempotente: pode rodar mais de uma vez.
--
-- O que muda:
--   * Nova tabela `couples` (um registro por casamento, com um `slug` = código do casal).
--   * Toda tabela de dados ganha `couple_id`; as chaves primárias passam a ser
--     (couple_id, id), então dois casais podem ter "convidado 1" sem colidir.
--   * Login = código do casal + perfil + senha. A cerimonialista é uma credencial
--     DO MESMO casal: ela só enxerga os dados daquele casal.
--   * Leitura deixa de ser pública para dados privados. Visitantes só leem
--     configurações, lista de presentes e mural do casal cujo link abriram.
--     Convidados, mesas, tarefas, fornecedores, padrinhos, orçamento e histórico exigem
--     login dos NOIVOS. A cerimonialista lê apenas os convidados CONFIRMADOS do casal.
-- =====================================================================================

create extension if not exists "pgcrypto" with schema extensions;

-- -------------------------------------------------------------------------------------
-- 1. CASAIS
-- -------------------------------------------------------------------------------------
create table if not exists public.couples (
  id           uuid primary key default gen_random_uuid(),
  slug         text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{2,39}$'),
  display_name text not null default '',
  created_at   timestamptz not null default now()
);
alter table public.couples enable row level security;
revoke all on public.couples from anon, authenticated;

-- Casal que já existe no banco (dados do seed)
insert into public.couples (slug, display_name)
values ('thiago-maju', 'Thiago & Maria Júlia')
on conflict (slug) do nothing;

-- -------------------------------------------------------------------------------------
-- 2. couple_id EM TODAS AS TABELAS + NOVAS CHAVES PRIMÁRIAS
-- -------------------------------------------------------------------------------------
-- Antes de mexer nas chaves, solta a dependência das sessões.
alter table public.admin_sessions drop constraint if exists admin_sessions_profile_fkey;

do $$
declare
  v_first uuid;
  r       record;
  v_pk    text;
begin
  select id into v_first from public.couples where slug = 'thiago-maju';

  for r in
    select * from (values
      ('guests',            'id'),
      ('seating',           'table_id'),
      ('tasks',             'id'),
      ('vendors',           'id'),
      ('budget_items',      'id'),
      ('godparents',        'id'),
      ('gifts',             'id'),
      ('messages',          'id'),
      ('settings',          null),
      ('admin_credentials', 'profile'),
      ('rsvps',             null),
      ('audit_log',         null),
      ('admin_sessions',    null)
    ) v(tbl, pkcol)
  loop
    execute format('alter table public.%I add column if not exists couple_id uuid', r.tbl);
    execute format('update public.%I set couple_id = %L where couple_id is null', r.tbl, v_first);
    execute format('alter table public.%I alter column couple_id set not null', r.tbl);
    execute format(
      'alter table public.%I drop constraint if exists %I',
      r.tbl, r.tbl || '_couple_fk');
    execute format(
      'alter table public.%I add constraint %I foreign key (couple_id) references public.couples(id) on delete cascade',
      r.tbl, r.tbl || '_couple_fk');

    -- Troca a PK para (couple_id, <coluna>) quando ainda não inclui couple_id
    if r.pkcol is not null or r.tbl = 'settings' then
      select string_agg(a.attname, ',') into v_pk
        from pg_index i
        join pg_attribute a on a.attrelid = i.indrelid and a.attnum = any(i.indkey)
       where i.indrelid = format('public.%I', r.tbl)::regclass and i.indisprimary;

      if v_pk is null or position('couple_id' in v_pk) = 0 then
        execute format('alter table public.%I drop constraint if exists %I', r.tbl, r.tbl || '_pkey');
        if r.tbl = 'settings' then
          execute 'alter table public.settings drop constraint if exists settings_id_check';
          execute 'alter table public.settings add primary key (couple_id)';
        else
          execute format('alter table public.%I add primary key (couple_id, %I)', r.tbl, r.pkcol);
        end if;
      end if;
    end if;
  end loop;
end $$;

alter table public.settings drop column if exists id;

-- Alguns bancos criados antes não têm a coluna de moderação do mural
alter table public.messages add column if not exists approved boolean not null default true;

-- admin_sessions agora aponta para a credencial do MESMO casal
alter table public.admin_sessions drop constraint if exists admin_sessions_cred_fk;
alter table public.admin_sessions
  add constraint admin_sessions_cred_fk
  foreign key (couple_id, profile)
  references public.admin_credentials (couple_id, profile) on delete cascade;

-- Garante os defaults da sessão (alguns bancos antigos não têm)
alter table public.admin_sessions alter column token      set default gen_random_uuid();
alter table public.admin_sessions alter column created_at set default now();
alter table public.admin_sessions alter column expires_at set default (now() + interval '12 hours');
alter table public.admin_sessions alter column revoked    set default false;

create index if not exists idx_guests_couple   on public.guests(couple_id);
create index if not exists idx_rsvps_couple    on public.rsvps(couple_id);
create index if not exists idx_audit_couple_ts on public.audit_log(couple_id, ts desc);

-- Defaults neutros: nenhum casal novo nasce com dados de outro
alter table public.settings
  alter column bride_name              set default '',
  alter column groom_name              set default '',
  alter column couple_display          set default '',
  alter column couple_initials         set default '',
  alter column wedding_date            set default '',
  alter column blessing_date           set default '',
  alter column wedding_date_br         set default '',
  alter column wedding_date_short      set default '',
  alter column wedding_date_slash      set default '',
  alter column city                    set default '',
  alter column ceremony_church         set default '',
  alter column ceremony_neighborhood   set default '',
  alter column ceremony_time           set default '',
  alter column ceremony_capacity       set default 0,
  alter column reception_venue         set default '',
  alter column reception_neighborhood  set default '',
  alter column reception_time          set default '',
  alter column reception_capacity      set default 0,
  alter column dress_code              set default '',
  alter column rsvp_deadline_br        set default '',
  alter column bible_verse             set default '',
  alter column blessing_label          set default '',
  alter column blessing_date_br        set default '',
  alter column blessing_date_short     set default '',
  alter column pix_key                 set default '',
  alter column pix_holder              set default '',
  alter column pix_city                set default '',
  alter column contact_help            set default '',
  alter column budget_ceiling          set default 0;

-- -------------------------------------------------------------------------------------
-- 3. QUEM É QUEM NA REQUISIÇÃO
-- -------------------------------------------------------------------------------------
-- O navegador manda dois headers:
--   x-admin-token : token da sessão (depois do login)
--   x-couple-slug : código do casal cujo site público está sendo visto
-- -------------------------------------------------------------------------------------
create or replace function public._req_header(p_name text)
returns text
language plpgsql
stable
as $$
begin
  return nullif(current_setting('request.headers', true)::json->>p_name, '');
exception when others then
  return null;
end;
$$;

-- Casal dono da sessão (null se não houver sessão válida)
create or replace function public.session_couple()
returns uuid
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
declare
  v_token uuid;
  v_couple uuid;
begin
  begin
    v_token := public._req_header('x-admin-token')::uuid;
  exception when others then
    return null;
  end;
  if v_token is null then return null; end if;

  select s.couple_id into v_couple
    from public.admin_sessions s
   where s.token = v_token and not s.revoked and s.expires_at > now();
  return v_couple;
end;
$$;

-- Perfil da sessão ('casal' | 'cerimonialista' | null)
create or replace function public.session_profile()
returns text
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
declare
  v_token uuid;
  v_profile text;
begin
  begin
    v_token := public._req_header('x-admin-token')::uuid;
  exception when others then
    return null;
  end;
  if v_token is null then return null; end if;

  select s.profile into v_profile
    from public.admin_sessions s
   where s.token = v_token and not s.revoked and s.expires_at > now();
  return v_profile;
end;
$$;

-- Casal do site público aberto (pelo slug no header)
create or replace function public.public_couple()
returns uuid
language sql
stable
security definer
set search_path = public, extensions
as $$
  select id from public.couples where slug = public._req_header('x-couple-slug');
$$;

-- Sessão com permissão de escrita (noivos)
create or replace function public.is_admin_writer()
returns boolean
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
declare
  v_token uuid;
  v_ok    boolean := false;
begin
  begin
    v_token := public._req_header('x-admin-token')::uuid;
  exception when others then
    return false;
  end;
  if v_token is null then return false; end if;

  select (c.can_write and not s.revoked and s.expires_at > now())
    into v_ok
    from public.admin_sessions s
    join public.admin_credentials c
      on c.couple_id = s.couple_id and c.profile = s.profile
   where s.token = v_token;

  return coalesce(v_ok, false);
end;
$$;

-- Casal "atual" da requisição: o da sessão (painel) ou o do site público aberto.
create or replace function public.current_couple()
returns uuid
language sql
stable
security definer
set search_path = public, extensions
as $$
  select coalesce(public.session_couple(), public.public_couple());
$$;

-- O navegador NUNCA envia couple_id: o banco preenche pela sessão. Assim ninguém
-- consegue gravar (nem tentar gravar) no casal dos outros.
do $$
declare t text;
begin
  foreach t in array array['settings','guests','seating','tasks','vendors','budget_items',
                           'godparents','gifts','messages','audit_log','rsvps']
  loop
    execute format('alter table public.%I alter column couple_id set default public.current_couple()', t);
  end loop;
end $$;

-- -------------------------------------------------------------------------------------
-- 4. LOGIN / SESSÃO / SENHA (agora por casal)
-- -------------------------------------------------------------------------------------
-- Controle de tentativas no servidor: 8 erros em 15 min bloqueiam aquele casal+perfil.
create table if not exists public.login_failures (
  id      bigint generated by default as identity primary key,
  slug    text not null,
  profile text not null,
  ts      timestamptz not null default now()
);
alter table public.login_failures enable row level security;
revoke all on public.login_failures from anon, authenticated;

-- A assinatura antiga (sem slug) não pode continuar existindo
drop function if exists public.login_admin(text, text);
drop function if exists public.check_admin_session(uuid);
drop function if exists public.change_admin_password(uuid, text, text);

create or replace function public.login_admin(p_slug text, p_profile text, p_password text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_couple public.couples%rowtype;
  v_cred   public.admin_credentials%rowtype;
  v_token  uuid;
  v_slug   text := lower(trim(coalesce(p_slug, '')));
begin
  if (select count(*) from public.login_failures
       where slug = v_slug and profile = coalesce(p_profile, '')
         and ts > now() - interval '15 minutes') >= 8 then
    return jsonb_build_object('ok', false, 'error', 'bloqueado');
  end if;

  select * into v_couple from public.couples where slug = v_slug;
  if found then
    select * into v_cred from public.admin_credentials
     where couple_id = v_couple.id and profile = p_profile;
  end if;

  -- Mesma resposta para casal inexistente, perfil inexistente e senha errada
  if v_couple.id is null or v_cred.couple_id is null
     or public.hash_password(coalesce(p_password, ''), v_cred.salt) <> v_cred.password_hash then
    insert into public.login_failures (slug, profile) values (v_slug, coalesce(p_profile, ''));
    delete from public.login_failures where ts < now() - interval '1 day';
    return jsonb_build_object('ok', false, 'error', 'credenciais_invalidas');
  end if;

  delete from public.login_failures where slug = v_slug and profile = p_profile;

  insert into public.admin_sessions (couple_id, profile)
  values (v_couple.id, p_profile)
  returning token into v_token;

  return jsonb_build_object(
    'ok', true,
    'token', v_token,
    'profile', p_profile,
    'can_write', v_cred.can_write,
    'slug', v_couple.slug
  );
end;
$$;

create or replace function public.check_admin_session(p_token uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_row record;
begin
  select s.profile, s.expires_at, s.revoked, c.can_write, k.slug
    into v_row
    from public.admin_sessions s
    join public.admin_credentials c on c.couple_id = s.couple_id and c.profile = s.profile
    join public.couples k on k.id = s.couple_id
   where s.token = p_token;

  if not found then
    return jsonb_build_object('ok', false, 'error', 'sessao_invalida');
  end if;
  if v_row.revoked or v_row.expires_at < now() then
    return jsonb_build_object('ok', false, 'error', 'sessao_expirada');
  end if;

  return jsonb_build_object(
    'ok', true, 'profile', v_row.profile,
    'can_write', v_row.can_write, 'slug', v_row.slug
  );
end;
$$;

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

-- Os noivos trocam a senha dos DOIS perfis do próprio casal (inclusive a da
-- cerimonialista). Não alcança nenhum outro casal.
create or replace function public.change_admin_password(
  p_token uuid, p_profile text, p_new_password text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_sess  public.admin_sessions%rowtype;
  v_salt  text;
begin
  select * into v_sess from public.admin_sessions
   where token = p_token and not revoked and expires_at > now();
  if not found then
    return jsonb_build_object('ok', false, 'error', 'nao_autorizado');
  end if;
  if v_sess.profile <> 'casal' then
    return jsonb_build_object('ok', false, 'error', 'somente_noivos');
  end if;
  if p_profile not in ('casal', 'cerimonialista') then
    return jsonb_build_object('ok', false, 'error', 'perfil_invalido');
  end if;
  if length(coalesce(p_new_password, '')) < 6 then
    return jsonb_build_object('ok', false, 'error', 'senha_curta');
  end if;

  v_salt := p_profile || '::' || encode(gen_random_bytes(8), 'hex');

  update public.admin_credentials
     set salt = v_salt,
         password_hash = public.hash_password(p_new_password, v_salt),
         updated_at = now()
   where couple_id = v_sess.couple_id and profile = p_profile;

  update public.admin_sessions
     set revoked = true
   where couple_id = v_sess.couple_id and profile = p_profile and token <> p_token;

  return jsonb_build_object('ok', true);
end;
$$;

-- -------------------------------------------------------------------------------------
-- 5. CRIAR UM CASAL NOVO (só pelo SQL Editor — ninguém de fora chama isso)
-- -------------------------------------------------------------------------------------
create or replace function public.create_couple(
  p_slug text, p_display_name text, p_casal_password text, p_cerimonialista_password text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_id   uuid;
  v_slug text := lower(trim(p_slug));
  v_s1   text;
  v_s2   text;
begin
  if length(coalesce(p_casal_password, '')) < 6 or length(coalesce(p_cerimonialista_password, '')) < 6 then
    raise exception 'As senhas precisam ter pelo menos 6 caracteres';
  end if;

  insert into public.couples (slug, display_name) values (v_slug, p_display_name)
  returning id into v_id;

  insert into public.settings (couple_id, couple_display) values (v_id, p_display_name);

  v_s1 := 'casal::' || encode(gen_random_bytes(8), 'hex');
  v_s2 := 'cerimonialista::' || encode(gen_random_bytes(8), 'hex');

  insert into public.admin_credentials (couple_id, profile, salt, password_hash, can_write) values
    (v_id, 'casal',          v_s1, public.hash_password(p_casal_password, v_s1), true),
    (v_id, 'cerimonialista', v_s2, public.hash_password(p_cerimonialista_password, v_s2), false);

  return jsonb_build_object('ok', true, 'slug', v_slug, 'couple_id', v_id);
end;
$$;

-- -------------------------------------------------------------------------------------
-- 6. RSVP PÚBLICO (agora por casal) + CONSULTA DE CONVITE SEM VAZAR A LISTA
-- -------------------------------------------------------------------------------------
drop function if exists public.submit_rsvp(text, text, boolean, boolean, boolean, integer, jsonb, text, text);

create or replace function public.submit_rsvp(
  p_slug            text,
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
  v_couple  uuid;
  v_guest   public.guests%rowtype;
  v_new_id  bigint;
  v_status  text;
  v_lunch   boolean;
begin
  select id into v_couple from public.couples where slug = lower(trim(coalesce(p_slug, '')));
  if v_couple is null then
    return jsonb_build_object('ok', false, 'error', 'casal_nao_encontrado');
  end if;
  if coalesce(trim(p_name), '') = '' then
    return jsonb_build_object('ok', false, 'error', 'nome_obrigatorio');
  end if;

  v_status := case when p_attending then 'confirmado' else 'recusado' end;
  v_lunch  := case when p_attending then coalesce(p_lunch, false) else false end;

  insert into public.rsvps (
    couple_id, name, phone, attending, ceremony, lunch,
    companions_count, companion_names, diet, notes
  ) values (
    v_couple, trim(p_name), coalesce(p_phone, ''), coalesce(p_attending, false),
    case when p_attending then coalesce(p_ceremony, false) else false end,
    v_lunch,
    case when p_attending then coalesce(p_companions, 0) else 0 end,
    coalesce(p_companion_names, '[]'::jsonb),
    coalesce(p_diet, ''), coalesce(p_notes, '')
  );

  select * into v_guest
    from public.guests
   where couple_id = v_couple and lower(trim(name)) = lower(trim(p_name))
   limit 1;

  if found then
    update public.guests
       set status = v_status,
           ceremony = case when p_attending then coalesce(p_ceremony, false) else false end,
           lunch = v_lunch,
           companions = case when p_attending then coalesce(p_companions, 0) else 0 end,
           companion_names = case when p_attending then coalesce(p_companion_names, '[]'::jsonb) else '[]'::jsonb end,
           diet = coalesce(p_diet, diet)
     where couple_id = v_couple and id = v_guest.id;
  else
    v_new_id := (extract(epoch from clock_timestamp()) * 1000)::bigint;
    insert into public.guests (
      couple_id, id, name, phone, role, ceremony, lunch, companions,
      companion_names, status, diet, created_at
    ) values (
      v_couple, v_new_id, trim(p_name), coalesce(p_phone, ''), 'Amigos',
      case when p_attending then coalesce(p_ceremony, false) else false end,
      v_lunch,
      case when p_attending then coalesce(p_companions, 0) else 0 end,
      case when p_attending then coalesce(p_companion_names, '[]'::jsonb) else '[]'::jsonb end,
      v_status, coalesce(p_diet, ''), current_date
    );
  end if;

  if coalesce(trim(p_notes), '') <> '' then
    insert into public.messages (couple_id, id, author, relation, content, date)
    values (
      v_couple,
      (extract(epoch from clock_timestamp()) * 1000)::bigint + 2,
      trim(p_name), 'Convidado Confirmado', trim(p_notes),
      to_char(current_date, 'DD/MM/YYYY')
    )
    on conflict do nothing;
  end if;

  insert into public.audit_log (couple_id, action, module, description, author)
  values (
    v_couple, 'CRIADO', 'RSVP',
    'Resposta de ' || trim(p_name) || ': ' ||
      case when p_attending then 'presença confirmada' else 'não comparecerá' end ||
      case when v_lunch then ' (almoço)' else '' end,
    'Convidado (' || trim(p_name) || ')'
  );

  return jsonb_build_object('ok', true);
end;
$$;

-- Diz ao convidado se o nome dele está na lista e se o convite inclui almoço.
-- Devolve só isso: nunca telefone, restrição alimentar nem a lista inteira.
create or replace function public.rsvp_lookup(p_slug text, p_name text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
declare
  v_couple uuid;
  v_name   text := lower(trim(coalesce(p_name, '')));
  v_guest  record;
begin
  select id into v_couple from public.couples where slug = lower(trim(coalesce(p_slug, '')));
  if v_couple is null or length(v_name) < 3 then
    return jsonb_build_object('found', false);
  end if;

  select lunch into v_guest
    from public.guests
   where couple_id = v_couple
     and (lower(trim(name)) = v_name
          or lower(trim(name)) like v_name || '%'
          or position(lower(trim(name)) in v_name) > 0)
   order by (lower(trim(name)) = v_name) desc
   limit 1;

  if not found then
    return jsonb_build_object('found', false);
  end if;
  return jsonb_build_object('found', true, 'lunch', v_guest.lunch);
end;
$$;

-- -------------------------------------------------------------------------------------
-- 7. ROW LEVEL SECURITY POR CASAL
-- -------------------------------------------------------------------------------------
do $$
declare
  t text;
  p record;
begin
  -- Remove TODAS as policies antigas dessas tabelas
  for p in
    select policyname, tablename from pg_policies
     where schemaname = 'public'
       and tablename in ('settings','guests','seating','tasks','vendors','budget_items',
                         'godparents','gifts','messages','rsvps','audit_log')
  loop
    execute format('drop policy if exists %I on public.%I', p.policyname, p.tablename);
  end loop;

  -- LEITURA PÚBLICA (só do casal cujo link foi aberto): site público
  foreach t in array array['settings','gifts']
  loop
    execute format(
      'create policy %I on public.%I for select to anon, authenticated
         using (couple_id = public.public_couple() or couple_id = public.session_couple())',
      'read_public_' || t, t);
  end loop;

  -- Mural: visitante vê as aprovadas; a sessão do casal vê todas
  create policy read_messages on public.messages for select to anon, authenticated
    using ((couple_id = public.public_couple() and approved) or couple_id = public.session_couple());
  create policy insert_messages_public on public.messages for insert to anon, authenticated
    with check (couple_id = public.public_couple() and approved);

  -- LEITURA PRIVADA — noivos: tudo do próprio casal
  foreach t in array array['guests','seating','tasks','vendors','godparents']
  loop
    execute format(
      'create policy %I on public.%I for select to anon, authenticated
         using (couple_id = public.session_couple() and public.session_profile() = ''casal'')',
      'read_private_' || t, t);
  end loop;

  -- Cerimonialista: SÓ os convidados confirmados do próprio casal (nada de mesas,
  -- tarefas, fornecedores, padrinhos, orçamento ou histórico)
  create policy read_guests_cerimonialista on public.guests for select to anon, authenticated
    using (couple_id = public.session_couple()
           and public.session_profile() = 'cerimonialista'
           and status = 'confirmado');

  -- Orçamento: só os noivos (a cerimonialista não lê nem pela API)
  create policy read_budget on public.budget_items for select to anon, authenticated
    using (couple_id = public.session_couple() and public.session_profile() = 'casal');

  -- Histórico e RSVPs: só os noivos
  create policy read_audit on public.audit_log for select to anon, authenticated
    using (couple_id = public.session_couple() and public.session_profile() = 'casal');
  create policy read_rsvps on public.rsvps for select to anon, authenticated
    using (couple_id = public.session_couple() and public.session_profile() = 'casal');

  -- ESCRITA: só sessão com can_write, e só dentro do próprio casal
  foreach t in array array['settings','guests','seating','tasks','vendors','budget_items',
                           'godparents','gifts','messages','audit_log','rsvps']
  loop
    execute format(
      'create policy %I on public.%I for all to anon, authenticated
         using (couple_id = public.session_couple() and public.is_admin_writer())
         with check (couple_id = public.session_couple() and public.is_admin_writer())',
      'write_' || t, t);
  end loop;
end $$;

-- O 01 tinha revogado update/delete de anon em messages, o que também travava a
-- moderação feita pelos noivos (que usam a mesma role, identificados pelo token).
-- Quem pode o quê agora é decidido só pelas policies acima: visitante = só insert.
grant select, insert, update, delete on public.messages to anon, authenticated;

-- -------------------------------------------------------------------------------------
-- 8. PERMISSÕES DE EXECUÇÃO
-- -------------------------------------------------------------------------------------
revoke execute on function public.hash_password(text, text)   from anon, authenticated, public;
revoke execute on function public.create_couple(text, text, text, text) from anon, authenticated, public;

grant execute on function public.login_admin(text, text, text)           to anon, authenticated;
grant execute on function public.check_admin_session(uuid)               to anon, authenticated;
grant execute on function public.logout_admin(uuid)                      to anon, authenticated;
grant execute on function public.change_admin_password(uuid, text, text) to anon, authenticated;
grant execute on function public.is_admin_writer()                       to anon, authenticated;
grant execute on function public.session_couple()                        to anon, authenticated;
grant execute on function public.current_couple()                        to anon, authenticated;
grant execute on function public.session_profile()                       to anon, authenticated;
grant execute on function public.public_couple()                         to anon, authenticated;
grant execute on function public.rsvp_lookup(text, text)                 to anon, authenticated;
grant execute on function public.submit_rsvp(text, text, text, boolean, boolean, boolean, integer, jsonb, text, text)
  to anon, authenticated;

-- Enquanto existir UM único casal no banco, o site público abre ele sem precisar do
-- ?c= no link. Com 2 ou mais casais devolve null (cada um usa o próprio link).
create or replace function public.only_couple_slug()
returns text
language sql
stable
security definer
set search_path = public, extensions
as $$
  select case when (select count(*) from public.couples) = 1
              then (select slug from public.couples limit 1) end;
$$;
grant execute on function public.only_couple_slug() to anon, authenticated;

-- Conferência: deve listar 1 casal com 2 credenciais
select c.slug, count(k.*) as credenciais
  from public.couples c
  left join public.admin_credentials k on k.couple_id = c.id
 group by c.slug;
