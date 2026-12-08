-- =====================================================================================
-- 06 — "NOSSA HISTÓRIA" PERSONALIZÁVEL POR CASAL
-- =====================================================================================
-- Guarda a história como JSON em settings.story:
--   { "eyebrow": "...", "title": "...", "intro": "...",
--     "chapters": [ { "label": "...", "title": "...", "text": "..." }, ... ] }
-- Idempotente. Rode uma vez (depois do 04).
-- Casais novos começam sem história: a seção só aparece no site quando houver capítulos.
-- =====================================================================================

alter table public.settings add column if not exists story jsonb not null default '{}'::jsonb;

-- Preserva o texto que já estava no site do Thiago & Maria Júlia
update public.settings s
   set story = jsonb_build_object(
     'eyebrow', 'Capítulo por Capítulo',
     'title',   'Nossa História de Amor',
     'intro',   'Cada passo da nossa caminhada foi guiado pela cumplicidade, fé e pela certeza de termos encontrado um no outro o nosso lar.',
     'chapters', jsonb_build_array(
       jsonb_build_object('label','O Começo de Tudo','title','O Primeiro Encontro & O Olhar',
         'text','Entre conversas simples e sorrisos espontâneos, percebemos que a vida ficava infinitamente mais leve quando estávamos juntos. Uma amizade sincera floresceu e logo descobrimos que Deus estava desenhando algo muito maior para nós.'),
       jsonb_build_object('label','A Certeza','title','O Pedido e a Resposta: "Sim!"',
         'text','Com o coração repleto de amor e gratidão, veio a pergunta que mudou o nosso rumo. A resposta não poderia ser outra além de um "Sim" emocionado e cheio de planos para o futuro.'),
       jsonb_build_object('label','08 de Dezembro de 2026','title','A Bênção das Nossas Alianças',
         'text','Um rito sagrado e íntimo de consagração das alianças que levaremos para o altar, marcando o início da contagem final para o nosso matrimônio.'),
       jsonb_build_object('label','16 de Outubro de 2027','title','O Grande Dia: Altar e Celebração',
         'text','Na presença de nossos familiares e amigos mais queridos, selaremos nosso casamento com efeito civil e celebraremos este momento abençoado e inesquecível.')
     ))
  from public.couples c
 where c.id = s.couple_id and c.slug = 'thiago-maju'
   and (s.story is null or s.story = '{}'::jsonb);

notify pgrst, 'reload schema';

-- Endereço público do site dos convidados (ex.: https://casamento.seudominio.com.br)
alter table public.settings add column if not exists site_url text not null default '';
notify pgrst, 'reload schema';
