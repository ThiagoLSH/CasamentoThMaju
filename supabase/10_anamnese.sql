-- =====================================================================================
-- 10 — ANAMNESE DO CASAL (perguntas de planejamento)
-- =====================================================================================
-- Uma linha por casal, com as respostas em JSON. Fica FORA de "settings" de propósito:
-- settings é lida pelo site público dos convidados; a anamnese só pelos noivos logados.
-- =====================================================================================
create table if not exists public.anamnese (
  couple_id  uuid primary key default public.current_couple() references public.couples(id) on delete cascade,
  answers    jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
alter table public.anamnese enable row level security;

drop policy if exists read_anamnese  on public.anamnese;
drop policy if exists write_anamnese on public.anamnese;
create policy read_anamnese on public.anamnese for select to anon, authenticated
  using (couple_id = public.session_couple() and public.session_profile() = 'casal');
create policy write_anamnese on public.anamnese for all to anon, authenticated
  using (couple_id = public.session_couple() and public.session_profile() = 'casal' and public.is_admin_writer())
  with check (couple_id = public.session_couple() and public.session_profile() = 'casal' and public.is_admin_writer());

grant select, insert, update, delete on public.anamnese to anon, authenticated;
notify pgrst, 'reload schema';
