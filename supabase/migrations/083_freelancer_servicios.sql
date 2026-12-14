-- 083 — Freelancer: servicios, contacto con créditos, chat con datos ocultos
-- y reseñas listas pero apagadas (14/12/2026). Correr DESPUÉS de la 082.
--
-- Reglas (Pedro, aprobadas el 14/12/2026):
--  - El freelancer publica servicios con precio "desde" y plazo de entrega.
--  - Empresas y headhunters lo ven en el feed. Para abrir una conversación con
--    un freelancer gastan créditos, como al desbloquear un confidencial.
--    Precio: 2 créditos, configurable en candidate_unlock_pricing
--    ('freelancer_contact'). Mientras los cobros estén apagados (active = false)
--    la conversación se abre igual, sin descontar créditos, y queda anotada.
--  - El perfil no muestra teléfono, mail ni redes. En los chats donde hay un
--    freelancer, la base oculta teléfonos, mails y redes antes de guardar.
--  - Reseñas y "trabajo verificado" salen sólo de trabajos pagados por Mploya.
--    La tabla queda lista pero nadie puede escribirla hasta que haya pagos.
--
-- Todo compara account_type::text, así funciona sea enum o texto.

-- ── 0) Ayudantes ────────────────────────────────────────────────────────────
create or replace function public._es_freelancer(p_uid uuid)
returns boolean
language sql stable security definer set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.users u
     where u.id = p_uid and u.deleted_at is null
       and lower(btrim(coalesce(u.account_type::text, ''))) = 'freelancer');
$$;
alter function public._es_freelancer(uuid) owner to postgres;
revoke all on function public._es_freelancer(uuid) from public, anon, authenticated, service_role;
grant execute on function public._es_freelancer(uuid) to authenticated, service_role;

-- Tapa mails, redes y teléfonos en un texto. No toca precios con puntos de
-- miles (1.500.000) ni números de menos de 8 dígitos.
create or replace function public._ocultar_contacto(p_texto text)
returns text
language plpgsql immutable set search_path = public, pg_temp
as $$
declare
  v text := p_texto;
  m text[];
  v_cand text;
begin
  if v is null or v = '' then
    return v;
  end if;

  -- mails
  v := regexp_replace(v, '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}', '•••••@•••••', 'g');

  -- enlaces a WhatsApp, Telegram y redes
  v := regexp_replace(v,
    '(https?://)?(www\.)?(wa\.me|api\.whatsapp\.com|chat\.whatsapp\.com|whatsapp\.com|t\.me|telegram\.me|instagram\.com|facebook\.com|fb\.com|m\.me|linkedin\.com|tiktok\.com|twitter\.com|x\.com)(/[^[:space:]]*)?',
    '••••', 'gi');

  -- @usuario de redes
  v := regexp_replace(v, '(^|[^A-Za-z0-9.•])@[A-Za-z0-9_.]{3,}', '\1@•••••', 'g');

  -- teléfonos: 8 dígitos o más, con espacios, guiones, puntos o paréntesis
  for m in select regexp_matches(v, '\+?\(?\d[\d .()-]{6,}\d', 'g') loop
    v_cand := m[1];
    continue when length(regexp_replace(v_cand, '\D', '', 'g')) < 8;
    continue when v_cand ~ '^\d{1,3}([.,]\d{3})+$';
    v := replace(v, v_cand, '•••• ••• •••');
  end loop;

  return v;
end;
$$;
alter function public._ocultar_contacto(text) owner to postgres;
revoke all on function public._ocultar_contacto(text) from public, anon, authenticated, service_role;
grant execute on function public._ocultar_contacto(text) to authenticated, service_role;

-- ── 1) Servicios del freelancer ─────────────────────────────────────────────
create table if not exists public.freelancer_services (
  id             uuid primary key default gen_random_uuid(),
  freelancer_id  uuid not null references public.users(id) on delete cascade,
  title          text not null check (char_length(btrim(title)) between 3 and 80),
  description    text check (description is null or char_length(description) <= 600),
  price_from_usd numeric(10,2) not null check (price_from_usd >= 0 and price_from_usd <= 1000000),
  delivery_days  integer not null check (delivery_days between 1 and 365),
  sort           smallint not null default 0,
  active         boolean not null default true,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);

create index if not exists freelancer_services_freelancer_idx
  on public.freelancer_services (freelancer_id, sort, created_at);

-- Máximo 10 servicios por persona, updated_at y textos sin datos de contacto.
create or replace function public.freelancer_services_guardar()
returns trigger
language plpgsql security definer set search_path = public, pg_temp
as $$
begin
  if tg_op = 'INSERT' and (
    select count(*) from public.freelancer_services s
     where s.freelancer_id = new.freelancer_id) >= 10 then
    raise exception 'freelancer_services: máximo 10 servicios' using errcode = '23514';
  end if;
  new.title := public._ocultar_contacto(btrim(new.title));
  new.description := public._ocultar_contacto(new.description);
  new.updated_at := now();
  return new;
end;
$$;
alter function public.freelancer_services_guardar() owner to postgres;
revoke all on function public.freelancer_services_guardar() from public, anon, authenticated, service_role;

drop trigger if exists freelancer_services_guardar on public.freelancer_services;
create trigger freelancer_services_guardar
  before insert or update on public.freelancer_services
  for each row execute function public.freelancer_services_guardar();

alter table public.freelancer_services enable row level security;

-- Ven los servicios activos de freelancers vigentes; cada uno ve los suyos.
drop policy if exists freelancer_services_select on public.freelancer_services;
create policy freelancer_services_select on public.freelancer_services
  for select to authenticated
  using (
    freelancer_id = auth.uid()
    or (active and public._es_freelancer(freelancer_id)
        and not public.is_blocked_with(freelancer_id))
  );

-- Sólo el propio freelancer crea, cambia y borra los suyos.
drop policy if exists freelancer_services_insert on public.freelancer_services;
create policy freelancer_services_insert on public.freelancer_services
  for insert to authenticated
  with check (freelancer_id = auth.uid() and public._es_freelancer(auth.uid()));

drop policy if exists freelancer_services_update on public.freelancer_services;
create policy freelancer_services_update on public.freelancer_services
  for update to authenticated
  using (freelancer_id = auth.uid())
  with check (freelancer_id = auth.uid() and public._es_freelancer(auth.uid()));

drop policy if exists freelancer_services_delete on public.freelancer_services;
create policy freelancer_services_delete on public.freelancer_services
  for delete to authenticated
  using (freelancer_id = auth.uid());

revoke all on public.freelancer_services from public, anon;
grant select, insert, update, delete on public.freelancer_services to authenticated;
grant select, insert, update, delete on public.freelancer_services to service_role;

-- ── 2) Precio para abrir una conversación con un freelancer ────────────────
-- Misma tabla de precios que el confidencial. active = false: cobros apagados.
alter table public.candidate_unlock_pricing
  drop constraint if exists candidate_unlock_pricing_product_check;
alter table public.candidate_unlock_pricing
  add constraint candidate_unlock_pricing_product_check
  check (product_key in ('stealth_profile', 'freelancer_contact'));

insert into public.candidate_unlock_pricing (product_key, credit_cost, active)
values ('freelancer_contact', 2, false)
on conflict (product_key) do nothing;

-- Lo que la app necesita saber del precio (la tabla sigue cerrada).
create or replace function public.freelancer_contact_price()
returns jsonb
language sql stable security definer set search_path = public, pg_temp
as $$
  select coalesce(
    (select jsonb_build_object('credit_cost', p.credit_cost, 'charging', p.active)
       from public.candidate_unlock_pricing p
      where p.product_key = 'freelancer_contact'),
    jsonb_build_object('credit_cost', null, 'charging', false));
$$;
alter function public.freelancer_contact_price() owner to postgres;
revoke all on function public.freelancer_contact_price() from public, anon, authenticated, service_role;
grant execute on function public.freelancer_contact_price() to authenticated;

-- ── 3) Conversaciones abiertas con freelancers (registro que no se toca) ───
create table if not exists public.freelancer_contact_ledger (
  id             uuid primary key default gen_random_uuid(),
  actor_id       uuid not null references public.users(id) on delete restrict,
  freelancer_id  uuid not null references public.users(id) on delete restrict,
  service_id     uuid references public.freelancer_services(id) on delete set null,
  credit_cost    integer not null check (credit_cost >= 0),
  charged        boolean not null,
  balance_before integer check (balance_before >= 0),
  balance_after  integer check (balance_after >= 0),
  created_at     timestamptz not null default now(),
  constraint freelancer_contact_ledger_par_uniq unique (actor_id, freelancer_id),
  constraint freelancer_contact_ledger_cobro_check check (
    (charged and credit_cost > 0 and balance_after = balance_before - credit_cost)
    or (not charged and credit_cost = 0 and balance_before is null and balance_after is null)
  )
);

create index if not exists freelancer_contact_ledger_freelancer_idx
  on public.freelancer_contact_ledger (freelancer_id, created_at desc);

alter table public.freelancer_contact_ledger enable row level security;
alter table public.freelancer_contact_ledger force row level security;

-- Cada uno ve las suyas: la empresa las que abrió, el freelancer quién le escribió.
drop policy if exists freelancer_contact_ledger_select on public.freelancer_contact_ledger;
create policy freelancer_contact_ledger_select on public.freelancer_contact_ledger
  for select to authenticated
  using (actor_id = auth.uid() or freelancer_id = auth.uid());

revoke all on public.freelancer_contact_ledger from public, anon, authenticated, service_role;
grant select on public.freelancer_contact_ledger to authenticated;
grant select on public.freelancer_contact_ledger to service_role;

-- Abrir la conversación: valida, cobra si los cobros están activos y anota.
create or replace function public.open_freelancer_conversation(
  p_freelancer uuid,
  p_service uuid default null
)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_actor uuid := auth.uid();
  v_actor_type text;
  v_cost integer;
  v_charging boolean;
  v_balance integer;
begin
  if v_actor is null then
    return jsonb_build_object('error', 'not_authenticated');
  end if;

  select lower(btrim(coalesce(u.account_type::text, '')))
    into v_actor_type
    from public.users u
   where u.id = v_actor and u.deleted_at is null;
  if not found or v_actor_type not in ('empresa', 'company', 'headhunter') then
    return jsonb_build_object('error', 'not_allowed');
  end if;

  if p_freelancer is null or p_freelancer = v_actor
     or not public._es_freelancer(p_freelancer)
     or public.is_blocked_with(p_freelancer) then
    return jsonb_build_object('error', 'freelancer_unavailable');
  end if;

  if p_service is not null and not exists (
    select 1 from public.freelancer_services s
     where s.id = p_service and s.freelancer_id = p_freelancer) then
    p_service := null;
  end if;

  if exists (select 1 from public.freelancer_contact_ledger l
              where l.actor_id = v_actor and l.freelancer_id = p_freelancer) then
    return jsonb_build_object('status', 'already_open');
  end if;

  select p.credit_cost, p.active into v_cost, v_charging
    from public.candidate_unlock_pricing p
   where p.product_key = 'freelancer_contact';
  if not found or v_cost is null or v_cost <= 0 then
    return jsonb_build_object('error', 'configuration_unavailable');
  end if;

  -- Cobros apagados: se abre igual, sin descontar.
  if not v_charging then
    insert into public.freelancer_contact_ledger
      (actor_id, freelancer_id, service_id, credit_cost, charged)
    values (v_actor, p_freelancer, p_service, 0, false)
    on conflict on constraint freelancer_contact_ledger_par_uniq do nothing;
    return jsonb_build_object('status', 'opened', 'charged', false, 'credit_cost', v_cost);
  end if;

  select w.credits_balance into v_balance
    from public.company_wallets w
   where w.company_id = v_actor
   for update;
  if not found or v_balance < v_cost then
    return jsonb_build_object('error', 'insufficient_funds',
                              'balance', coalesce(v_balance, 0), 'credit_cost', v_cost);
  end if;

  update public.company_wallets
     set credits_balance = v_balance - v_cost, updated_at = now()
   where company_id = v_actor;

  insert into public.freelancer_contact_ledger
    (actor_id, freelancer_id, service_id, credit_cost, charged, balance_before, balance_after)
  values (v_actor, p_freelancer, p_service, v_cost, true, v_balance, v_balance - v_cost);

  return jsonb_build_object('status', 'opened', 'charged', true,
                            'credit_cost', v_cost, 'remaining_balance', v_balance - v_cost);
end;
$$;
alter function public.open_freelancer_conversation(uuid, uuid) owner to postgres;
revoke all on function public.open_freelancer_conversation(uuid, uuid) from public, anon, authenticated, service_role;
grant execute on function public.open_freelancer_conversation(uuid, uuid) to authenticated;

-- ── 4) Mensajes con freelancers ─────────────────────────────────────────────
-- Para escribirle a un freelancer hay que haber abierto la conversación, o que
-- él te haya escrito antes. Con el resto de las personas no cambia nada.
create or replace function public.puede_escribir_a(p_receiver uuid)
returns boolean
language sql stable security definer set search_path = public, pg_temp
as $$
  select case
    when auth.uid() is null then false
    when not public._es_freelancer(p_receiver) then true
    when public._es_freelancer(auth.uid()) then true
    else exists (select 1 from public.freelancer_contact_ledger l
                  where l.actor_id = auth.uid() and l.freelancer_id = p_receiver)
      or exists (select 1 from public.messages m
                  where m.sender_id = p_receiver and m.receiver_id = auth.uid())
  end;
$$;
alter function public.puede_escribir_a(uuid) owner to postgres;
revoke all on function public.puede_escribir_a(uuid) from public, anon, authenticated, service_role;
grant execute on function public.puede_escribir_a(uuid) to authenticated;

-- Igual a la 057, más la regla de arriba.
drop policy if exists "messages_insert" on public.messages;
create policy "messages_insert" on public.messages
  for insert to authenticated
  with check (
    auth.uid() = sender_id
    and not public.is_blocked_with(receiver_id)
    and public.puede_escribir_a(receiver_id)
  );

-- Marca para que la app muestre el aviso cuando se ocultó algo.
alter table public.messages
  add column if not exists datos_ocultos boolean not null default false;

-- Si alguno de los dos es freelancer, se tapan teléfonos, mails y redes antes
-- de guardar. Cuando existan trabajos pagados por Mploya se puede abrir esto.
create or replace function public.messages_ocultar_contacto()
returns trigger
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_content text;
  v_text text;
begin
  if not (public._es_freelancer(new.sender_id) or public._es_freelancer(new.receiver_id)) then
    return new;
  end if;
  v_content := public._ocultar_contacto(new.content);
  v_text := public._ocultar_contacto(new.text);
  if v_content is distinct from new.content or v_text is distinct from new.text then
    new.content := v_content;
    new.text := v_text;
    new.datos_ocultos := true;
  end if;
  return new;
end;
$$;
alter function public.messages_ocultar_contacto() owner to postgres;
revoke all on function public.messages_ocultar_contacto() from public, anon, authenticated, service_role;

drop trigger if exists messages_ocultar_contacto on public.messages;
create trigger messages_ocultar_contacto
  before insert or update of content, text on public.messages
  for each row execute function public.messages_ocultar_contacto();

-- ── 5) Perfil del freelancer sin datos de contacto en los textos ───────────
create or replace function public.users_freelancer_sin_contacto()
returns trigger
language plpgsql security definer set search_path = public, pg_temp
as $$
begin
  if lower(btrim(coalesce(new.account_type::text, ''))) = 'freelancer' then
    new.headline := public._ocultar_contacto(new.headline);
    new.about := public._ocultar_contacto(new.about);
  end if;
  return new;
end;
$$;
alter function public.users_freelancer_sin_contacto() owner to postgres;
revoke all on function public.users_freelancer_sin_contacto() from public, anon, authenticated, service_role;

drop trigger if exists users_freelancer_sin_contacto on public.users;
create trigger users_freelancer_sin_contacto
  before insert or update of headline, about, account_type on public.users
  for each row execute function public.users_freelancer_sin_contacto();

-- ── 6) Historias: el freelancer ve empresas; empresas ven freelancers ──────
-- Igual a la 076, más freelancer.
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
           (yo.account_type::text in ('candidato', 'confidencial', 'stealth', 'freelancer')
              and el.account_type::text = 'empresa')
           or
           (yo.account_type::text in ('empresa', 'headhunter')
              and el.account_type::text in ('candidato', 'freelancer'))
         )
    )
  end;
$$;
revoke all on function public.puede_ver_historia(uuid) from public, anon;
grant execute on function public.puede_ver_historia(uuid) to authenticated, service_role;

-- ── 7) Reseñas: listas, apagadas hasta que haya trabajos pagados ───────────
-- Una reseña por trabajo pagado (payment_orders). Nadie escribe desde la app:
-- sin grants de insert/update/delete para authenticated. Se habilitan cuando
-- dLocal Go esté funcionando, con una función que verifique el pago.
create table if not exists public.freelancer_reviews (
  id             uuid primary key default gen_random_uuid(),
  order_id       uuid not null unique references public.payment_orders(id) on delete restrict,
  freelancer_id  uuid not null references public.users(id) on delete cascade,
  reviewer_id    uuid not null references public.users(id) on delete cascade,
  rating         smallint not null check (rating between 1 and 5),
  comment        text check (comment is null or char_length(comment) <= 600),
  created_at     timestamptz not null default now()
);

create index if not exists freelancer_reviews_freelancer_idx
  on public.freelancer_reviews (freelancer_id, created_at desc);

alter table public.freelancer_reviews enable row level security;
alter table public.freelancer_reviews force row level security;

drop policy if exists freelancer_reviews_select on public.freelancer_reviews;
create policy freelancer_reviews_select on public.freelancer_reviews
  for select to authenticated
  using (true);

revoke all on public.freelancer_reviews from public, anon, authenticated, service_role;
grant select on public.freelancer_reviews to authenticated;
grant select, insert, update, delete on public.freelancer_reviews to service_role;

-- Revisión:
--   select * from pg_policies where tablename in
--     ('freelancer_services','freelancer_contact_ledger','freelancer_reviews','messages');
--   select public.freelancer_contact_price();
--   select public._ocultar_contacto('escribime a juan@gmail.com o al 0981 123 456, cobro 1.500.000');
