-- Categorias de custos/fornecedores editáveis por casal.
alter table public.settings add column if not exists cost_categories jsonb;
