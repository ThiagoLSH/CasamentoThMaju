-- =====================================================================================
-- 15 — IMAGEM DA PRÉVIA DO LINK (WhatsApp) POR CASAL
-- =====================================================================================
-- Uma imagem 1200x630 (JPEG em data URL) gerada pelo navegador com nomes, data, cores e
-- logo do casal. Fica numa tabela própria para não pesar o site dos convidados.
-- A função de borda do Netlify lê esta tabela (leitura pública do casal do link) e monta
-- a prévia. Só os noivos logados gravam. Idempotente.
-- =====================================================================================
create table if not exists public.og_cards (
  couple_id  uuid primary key default public.current_couple() references public.couples(id) on delete cascade,
  image      text not null default '',
  updated_at timestamptz not null default now()
);
alter table public.og_cards enable row level security;

drop policy if exists read_og_cards  on public.og_cards;
drop policy if exists write_og_cards on public.og_cards;
create policy read_og_cards on public.og_cards for select to anon, authenticated
  using (couple_id = public.public_couple() or couple_id = public.session_couple());
create policy write_og_cards on public.og_cards for all to anon, authenticated
  using (couple_id = public.session_couple() and public.session_profile() = 'casal' and public.is_admin_writer())
  with check (couple_id = public.session_couple() and public.session_profile() = 'casal' and public.is_admin_writer());

grant select, insert, update, delete on public.og_cards to anon, authenticated;
notify pgrst, 'reload schema';
