-- Categorias de presentes editáveis pelos noivos (lista por casal).
alter table public.settings add column if not exists gift_categories jsonb;
