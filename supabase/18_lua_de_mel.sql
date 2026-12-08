-- =====================================================================================
-- 18 — OPERAÇÃO LUA DE MEL: link público com código PRÓPRIO (não é o código de acesso)
-- =====================================================================================
-- O link da página da festa usa um código aleatório (luademel_token), separado do código
-- do casal (slug), que é usado no login do painel. Idempotente. Rode depois do 16.
-- =====================================================================================
alter table public.couples add column if not exists luademel_token text;
update public.couples
   set luademel_token = substr(replace(gen_random_uuid()::text, '-', ''), 1, 10)
 where luademel_token is null;
alter table public.couples alter column luademel_token
  set default substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
create unique index if not exists couples_luademel_token_key on public.couples (luademel_token);

-- Dados públicos mínimos da página (nomes, cores, logo e chave Pix)
create or replace function public.luademel_public(p_token text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
declare
  v_couple uuid;
  v_row jsonb;
begin
  select id into v_couple from public.couples
   where luademel_token = lower(trim(coalesce(p_token, ''))) and coalesce(p_token, '') <> '';
  if v_couple is null then return null; end if;
  select to_jsonb(s) into v_row from public.settings s where s.couple_id = v_couple limit 1;
  if v_row is null then return null; end if;
  return jsonb_build_object(
    'couple_display', v_row->'couple_display',
    'city',           v_row->'city',
    'pix_key',        v_row->'pix_key',
    'pix_holder',     v_row->'pix_holder',
    'pix_city',       v_row->'pix_city',
    'theme',          v_row->'theme',
    'logo_data',      v_row->'logo_data'
  );
end;
$$;
grant execute on function public.luademel_public(text) to anon, authenticated;

-- Aviso "fiz o Pix" pela página da festa
create or replace function public.claim_donation_luademel(p_token text, p_name text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_couple uuid;
begin
  select id into v_couple from public.couples
   where luademel_token = lower(trim(coalesce(p_token, ''))) and coalesce(p_token, '') <> '';
  if v_couple is null then
    return jsonb_build_object('ok', false, 'error', 'casal_nao_encontrado');
  end if;
  if (select count(*) from public.gift_claims
       where couple_id = v_couple and gift_id = 0 and status = 'pendente') >= 40 then
    return jsonb_build_object('ok', true);
  end if;
  insert into public.gift_claims (couple_id, gift_id, gift_title, guest_name)
  values (v_couple, 0, 'Operação Lua de Mel', left(trim(coalesce(p_name, '')), 80));
  return jsonb_build_object('ok', true);
end;
$$;
grant execute on function public.claim_donation_luademel(text, text) to anon, authenticated;

-- Só os noivos (sessão logada no painel) leem o código do próprio casal
create or replace function public.my_luademel_token()
returns text
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
declare v text;
begin
  if public.session_profile() is distinct from 'casal' then return null; end if;
  select luademel_token into v from public.couples where id = public.session_couple();
  return v;
end;
$$;
grant execute on function public.my_luademel_token() to anon, authenticated;

notify pgrst, 'reload schema';
