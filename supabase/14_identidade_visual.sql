-- =====================================================================================
-- 14 — IDENTIDADE VISUAL DO CASAL: LOGO + CORES PRÓPRIAS
-- =====================================================================================
-- settings.theme:     {"primary":"#rrggbb","accent":"#rrggbb","background":"#rrggbb"}  (vazio = cores padrão)
-- settings.logo_data: logo do casal (PNG em data URL, já reduzida pelo navegador)
-- signup_couple passa a gravar as duas coisas a partir da anamnese.
-- Rode depois do 12_cadastro_bencao_cerimonia.sql. Idempotente.
-- =====================================================================================

alter table public.settings add column if not exists theme jsonb not null default '{}'::jsonb;
alter table public.settings add column if not exists logo_data text not null default '';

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
  v_ans     jsonb := case when jsonb_typeof(p_answers) = 'object' then p_answers else '{}'::jsonb end;
  v_display text;
  v_id      uuid;
  v_date    text := '';
  v_bless   text := '';
  v_kind    text := '';
  v_theme   jsonb := '{}'::jsonb;
  v_logo    text := '';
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
  if (select count(*) from public.couples where created_at > now() - interval '1 hour') >= 30 then
    return jsonb_build_object('ok', false, 'error', 'muitos_cadastros');
  end if;

  if coalesce(p_wedding_date, '') ~ '^\d{4}-\d{2}-\d{2}$' then
    v_date := p_wedding_date || 'T16:00:00';
  end if;
  -- bênção só existe se o casal respondeu "Sim" e informou a data
  if v_ans->>'bencao' = 'Sim' and coalesce(v_ans->>'bencao_data', '') ~ '^\d{4}-\d{2}-\d{2}$' then
    v_bless := (v_ans->>'bencao_data') || 'T19:00:00';
  end if;
  v_kind := case v_ans->>'cerimonia_tipo'
    when 'Religioso com efeito civil' then 'religioso_civil'
    when 'Religioso (o civil é em outro momento)' then 'religioso'
    when 'Só civil' then 'civil'
    when 'Cerimônia simbólica' then 'simbolico'
    else '' end;

  -- identidade visual: só aceita cores em hexadecimal e logo PNG pequena
  if coalesce(v_ans->'tema'->>'primary', '') ~ '^#[0-9a-fA-F]{6}$'
     and coalesce(v_ans->'tema'->>'accent', '') ~ '^#[0-9a-fA-F]{6}$'
     and coalesce(v_ans->'tema'->>'background', '') ~ '^#[0-9a-fA-F]{6}$' then
    v_theme := jsonb_build_object('primary', v_ans->'tema'->>'primary', 'accent', v_ans->'tema'->>'accent', 'background', v_ans->'tema'->>'background');
  end if;
  if left(coalesce(v_ans->>'logo', ''), 22) = 'data:image/png;base64,' and length(v_ans->>'logo') < 400000 then
    v_logo := v_ans->>'logo';
  end if;

  v_display := v_groom || ' & ' || v_bride;

  insert into public.couples (slug, display_name) values (v_slug, v_display) returning id into v_id;

  insert into public.settings (couple_id, groom_name, bride_name, couple_display, couple_initials,
                               wedding_date, blessing_date, ceremony_kind, city, budget_ceiling, theme, logo_data)
  values (
    v_id, v_groom, v_bride, v_display,
    upper(left(v_groom, 1)) || ' & ' || upper(left(v_bride, 1)),
    v_date, v_bless, v_kind, left(trim(coalesce(p_city, '')), 80),
    case when coalesce(v_ans->>'orcamento', '') ~ '^\d+(\.\d+)?$' then (v_ans->>'orcamento')::numeric else 0 end,
    v_theme, v_logo
  );

  v_s1 := 'casal::' || encode(gen_random_bytes(8), 'hex');
  v_s2 := 'cerimonialista::' || encode(gen_random_bytes(8), 'hex');
  insert into public.admin_credentials (couple_id, profile, salt, password_hash, can_write) values
    (v_id, 'casal', v_s1, public.hash_password(p_password, v_s1), true),
    (v_id, 'cerimonialista', v_s2, public.hash_password(encode(gen_random_bytes(16), 'hex'), v_s2), false);

  -- a logo mora em settings; não duplica na anamnese
  insert into public.anamnese (couple_id, answers) values (v_id, v_ans - 'logo');
  insert into public.admin_sessions (couple_id, profile) values (v_id, 'casal') returning token into v_token;

  return jsonb_build_object('ok', true, 'token', v_token, 'slug', v_slug, 'can_write', true);
end;
$$;
grant execute on function public.signup_couple(text, text, text, text, text, text, jsonb) to anon, authenticated;
notify pgrst, 'reload schema';
