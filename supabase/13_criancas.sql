-- =====================================================================================
-- 13 — CRIANÇAS E ISENTOS (até 5 anos) NA LISTA DE CONVIDADOS
-- =====================================================================================
-- age_group:        'adulto' | 'crianca' | 'ate5'  (o próprio convidado)
-- companions_kids:  quantos dos acompanhantes são crianças (a partir de 6 anos)
-- companions_free:  quantos dos acompanhantes têm até 5 anos (não pagam em muitos buffets)
-- Os acompanhantes restantes (companions - kids - free) são adultos. Idempotente.
-- =====================================================================================
alter table public.guests add column if not exists age_group text not null default 'adulto';
alter table public.guests add column if not exists companions_kids integer not null default 0;
alter table public.guests add column if not exists companions_free integer not null default 0;
notify pgrst, 'reload schema';
