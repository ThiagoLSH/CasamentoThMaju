-- =====================================================================================
-- NOVO CASAL — rode no SQL Editor do Supabase (só quem tem acesso ao projeto consegue)
-- =====================================================================================
-- Cria um casamento novo, VAZIO, com:
--   * código do casal (slug) — vira o link do site: index.html?c=<slug>
--   * senha dos noivos (acesso total)
--   * senha da cerimonialista (leitura, só deste casamento, sem orçamento)
--
-- Depois de rodar, os noivos entram no painel, vão em Configurações e preenchem tudo.
-- O slug: 3 a 40 caracteres, só letras minúsculas, números e hífen.
-- =====================================================================================

select public.create_couple(
  'ana-e-pedro',            -- código do casal (slug)
  'Ana & Pedro',            -- como aparece no site
  'TROQUE-senha-noivos',    -- senha dos noivos (mín. 6)
  'TROQUE-senha-cerim'      -- senha da cerimonialista (mín. 6)
);
