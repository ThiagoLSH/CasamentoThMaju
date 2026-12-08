-- =====================================================================================
-- 11 — CADASTRO AUTOMÁTICO DO CASAL (primeiro acesso pela anamnese.html)
-- =====================================================================================
-- 1) Neutraliza os valores padrão de "settings": até aqui um casal novo herdava os dados
--    do primeiro casal (igreja, buffet, chave Pix...). Agora nasce em branco.
-- 2) signup_couple: cria casal + configurações + senha dos noivos + anamnese e já devolve
--    a sessão. Só cria — nunca lê nem altera dados de outro casal.
-- 3) slug_disponivel: para o casal escolher o código antes de enviar.
-- Rode depois do 10_anamnese.sql. Idempotente.
-- =====================================================================================

alter table public.settings
  alter column bride_name set default '',
  alter column groom_name set default '',
  alter column couple_display set default '',
  alter column couple_initials set default '',
  alter column wedding_date set default '',
  alter column blessing_date set default '',
  alter column wedding_date_br set default '',
  alter column wedding_date_short set default '',
  alter column wedding_date_slash set default '',
  alter column city set default '',
  alter column ceremony_church set default '',
  alter column ceremony_neighborhood set default '',
  alter column ceremony_time set default '',
  alter column ceremony_capacity set default 0,
  alter column reception_venue set default '',
  alter column reception_neighborhood set default '',
  alter column reception_time set default '',
  alter column reception_capacity set default 0,
  alter column dress_code set default '',
  alter column rsvp_deadline_br set default '',
  alter column bible_verse set default '',
  alter column blessing_date_br set default '',
  alter column blessing_date_short set default '',
  alter column pix_key set default '',
  alter column pix_holder set default '',
  alter column pix_city set default '',
  alter column contact_help set default '',
  alter column budget_ceiling set default 0;

create or replace function public.slug_disponivel(p_slug text)
returns boolean
language sql
stable
security definer
set search_path = public, extensions
as $$
  select lower(trim(coalesce(p_slug, ''))) ~ '^[a-z0-9][a-z0-9-]{2,39}$'
     and lower(trim(p_slug)) not in ('admin','painel','api','www','app','login','anamnese','padrinhos','teste')
     and not exists (select 1 from public.couples where slug = lower(trim(p_slug)));
$$;

create or replace function public.signup_couple(
  p_slug text, p_groom text, p_bride text, p_wedding_date text,
  p_city text, p_password text, p_answers jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_slug    text := lower(trim(coalesce(p_slug, '')));
  v_groom   text := left(trim(coalesce(p_groom, '')), 60);
  v_bride   text := left(trim(coalesce(p_bride, '')), 60);
  v_display text;
  v_id      uuid;
  v_date    text := '';
  v_s1      text;
  v_s2      text;
  v_token   uuid;
begin
  if not public.slug_disponivel(v_slug) then
    return jsonb_build_object('ok', false, 'error', 'codigo_indisponivel');
  end if;
  if v_groom = '' or v_bride = '' then
    return jsonb_build_object('ok', false, 'error', 'nomes_obrigatorios');
  end if;
  if length(coalesce(p_password, '')) < 8 then
    return jsonb_build_object('ok', false, 'error', 'senha_curta');
  end if;
  -- freio simples contra cadastro em massa
  if (select count(*) from public.couples where created_at > now() - interval '1 hour') >= 30 then
    return jsonb_build_object('ok', false, 'error', 'muitos_cadastros');
  end if;
  if coalesce(p_wedding_date, '') ~ '^\d{4}-\d{2}-\d{2}$' then
    v_date := p_wedding_date || 'T16:00:00';
  end if;

  v_display := v_groom || ' & ' || v_bride;

  insert into public.couples (slug, display_name) values (v_slug, v_display) returning id into v_id;

  insert into public.settings (couple_id, groom_name, bride_name, couple_display, couple_initials, wedding_date, city, budget_ceiling)
  values (
    v_id, v_groom, v_bride, v_display,
    upper(left(v_groom, 1)) || ' & ' || upper(left(v_bride, 1)),
    v_date, left(trim(coalesce(p_city, '')), 80),
    case when coalesce(p_answers->>'orcamento', '') ~ '^\d+(\.\d+)?$' then (p_answers->>'orcamento')::numeric else 0 end
  );

  v_s1 := 'casal::' || encode(gen_random_bytes(8), 'hex');
  v_s2 := 'cerimonialista::' || encode(gen_random_bytes(8), 'hex');
  -- a senha da cerimonialista nasce aleatória e desconhecida; os noivos definem a deles no painel
  insert into public.admin_credentials (couple_id, profile, salt, password_hash, can_write) values
    (v_id, 'casal', v_s1, public.hash_password(p_password, v_s1), true),
    (v_id, 'cerimonialista', v_s2, public.hash_password(encode(gen_random_bytes(16), 'hex'), v_s2), false);

  insert into public.anamnese (couple_id, answers)
  values (v_id, case when jsonb_typeof(p_answers) = 'object' then p_answers else '{}'::jsonb end);

  insert into public.admin_sessions (couple_id, profile) values (v_id, 'casal') returning token into v_token;

  return jsonb_build_object('ok', true, 'token', v_token, 'slug', v_slug, 'can_write', true);
end;
$$;

grant execute on function public.slug_disponivel(text) to anon, authenticated;
grant execute on function public.signup_couple(text, text, text, text, text, text, jsonb) to anon, authenticated;
notify pgrst, 'reload schema';
