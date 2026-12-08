-- =====================================================================================
-- 07 — MURAL COM APROVAÇÃO
-- =====================================================================================
-- Recados novos (inclusive os que vêm junto do RSVP) entram como NÃO aprovados e só
-- aparecem no site depois que os noivos aprovam no painel. Os recados que já existem
-- continuam aprovados. Idempotente.
-- =====================================================================================

alter table public.messages add column if not exists approved boolean not null default true;
alter table public.messages alter column approved set default false;

drop policy if exists insert_messages_public on public.messages;
create policy insert_messages_public on public.messages
  for insert to anon, authenticated
  with check (couple_id = public.public_couple() and approved = false);

notify pgrst, 'reload schema';
