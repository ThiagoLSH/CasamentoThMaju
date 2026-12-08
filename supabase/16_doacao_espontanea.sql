-- =====================================================================================
-- 16 — DOAÇÃO ESPONTÂNEA (QR Code Pix único)
-- =====================================================================================
-- O convidado avisa "fiz a doação" informando só o nome. Vira um aviso pendente em
-- gift_claims (gift_id 0 = doação espontânea) para os noivos conferirem e confirmarem.
-- Idempotente. Rode depois do 08_presentes.sql.
-- =====================================================================================
create or replace function public.claim_donation(p_slug text, p_name text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_couple uuid;
begin
  select id into v_couple from public.couples where slug = lower(trim(coalesce(p_slug, '')));
  if v_couple is null then
    return jsonb_build_object('ok', false, 'error', 'casal_nao_encontrado');
  end if;

  -- no máximo 40 avisos pendentes (evita enxurrada)
  if (select count(*) from public.gift_claims
       where couple_id = v_couple and gift_id = 0 and status = 'pendente') >= 40 then
    return jsonb_build_object('ok', true);
  end if;

  insert into public.gift_claims (couple_id, gift_id, gift_title, guest_name)
  values (v_couple, 0, 'Doação espontânea', left(trim(coalesce(p_name, '')), 80));

  return jsonb_build_object('ok', true);
end;
$$;
grant execute on function public.claim_donation(text, text) to anon, authenticated;
notify pgrst, 'reload schema';
