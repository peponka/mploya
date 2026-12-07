-- 076 — Historias: reglas por rol en la base y registro de vistas (7/12/2026).
--
-- Antes:
--  - stories_select era `true`: cualquiera leía todas las historias; la regla
--    "candidatos ven empresas, empresas ven candidatos" estaba sólo en la app.
--  - stories_insert y story_likes_insert no tenían WITH CHECK: se podía
--    publicar o dar "me gusta" a nombre de otra persona.
--  - story_likes_select era `true`.
--
-- Reglas (Pedro):
--  - Candidato (y confidencial): ve historias de EMPRESAS.
--  - Empresa y headhunter: ven historias de CANDIDATOS. Las de candidatos
--    confidenciales ('confidencial', 'stealth') no se muestran: delatarían su cara.
--  - Cada uno ve siempre las suyas.
--  - Sólo historias activas y sin vencer (salvo las propias, para administrarlas).

-- ── Quién puede ver la historia de [autor] ──────────────────────────────────
create or replace function public.puede_ver_historia(autor uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select case
    when auth.uid() is null then false
    when auth.uid() = autor then true
    else exists (
      select 1
        from public.users yo, public.users el
       where yo.id = auth.uid()
         and el.id = autor
         and (
           -- candidato (o confidencial) mira empresas
           (yo.account_type in ('candidato', 'confidencial', 'stealth')
              and el.account_type = 'empresa')
           or
           -- empresa o headhunter mira candidatos visibles
           (yo.account_type in ('empresa', 'headhunter')
              and el.account_type = 'candidato')
         )
    )
  end;
$$;

revoke all on function public.puede_ver_historia(uuid) from public, anon;
grant execute on function public.puede_ver_historia(uuid) to authenticated, service_role;

-- ── stories ─────────────────────────────────────────────────────────────────
alter table public.stories enable row level security;

drop policy if exists stories_select on public.stories;
drop policy if exists stories_select_por_rol on public.stories;
create policy stories_select_por_rol on public.stories
  for select to authenticated
  using (
    auth.uid() = user_id
    or (is_active and expires_at > now() and public.puede_ver_historia(user_id))
  );

drop policy if exists stories_insert on public.stories;
create policy stories_insert on public.stories
  for insert to authenticated
  with check (auth.uid() = user_id);

-- stories_delete ya era (auth.uid() = user_id): queda igual.

revoke all on public.stories from anon;
grant select, insert, delete on public.stories to authenticated;
grant select, insert, update, delete on public.stories to service_role;

create index if not exists stories_activas_idx
  on public.stories (expires_at desc) where is_active;
create index if not exists stories_user_idx on public.stories (user_id);

-- ── story_likes ─────────────────────────────────────────────────────────────
alter table public.story_likes enable row level security;

drop policy if exists story_likes_select on public.story_likes;
create policy story_likes_select on public.story_likes
  for select to authenticated
  using (
    auth.uid() = user_id
    or exists (select 1 from public.stories s
                where s.id = story_id and s.user_id = auth.uid())
  );

drop policy if exists story_likes_insert on public.story_likes;
create policy story_likes_insert on public.story_likes
  for insert to authenticated
  with check (
    auth.uid() = user_id
    and exists (select 1 from public.stories s
                 where s.id = story_id and public.puede_ver_historia(s.user_id))
  );

revoke all on public.story_likes from anon;
grant select, insert, delete on public.story_likes to authenticated;
grant select, insert, update, delete on public.story_likes to service_role;

-- ── story_views (nueva): quién vio cada historia ────────────────────────────
create table if not exists public.story_views (
  story_id uuid not null references public.stories(id) on delete cascade,
  viewer_id uuid not null references public.users(id) on delete cascade,
  seen_at timestamptz not null default now(),
  primary key (story_id, viewer_id)
);

alter table public.story_views enable row level security;

drop policy if exists story_views_select on public.story_views;
create policy story_views_select on public.story_views
  for select to authenticated
  using (
    -- lo que vi yo (para marcar vistas) o quién vio las mías
    auth.uid() = viewer_id
    or exists (select 1 from public.stories s
                where s.id = story_id and s.user_id = auth.uid())
  );

drop policy if exists story_views_insert on public.story_views;
create policy story_views_insert on public.story_views
  for insert to authenticated
  with check (
    auth.uid() = viewer_id
    and exists (select 1 from public.stories s
                 where s.id = story_id
                   and s.user_id <> auth.uid()
                   and public.puede_ver_historia(s.user_id))
  );

grant select, insert on public.story_views to authenticated;
grant select, insert, update, delete on public.story_views to service_role;

create index if not exists story_views_viewer_idx on public.story_views (viewer_id);

-- Revisión: select * from pg_policies where tablename like 'stor%';
