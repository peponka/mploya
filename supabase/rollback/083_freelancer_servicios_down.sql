-- Deshace la 083. No toca la 082 (el valor 'freelancer' de un enum no se puede quitar).
drop trigger if exists users_freelancer_sin_contacto on public.users;
drop function if exists public.users_freelancer_sin_contacto();
drop trigger if exists messages_ocultar_contacto on public.messages;
drop function if exists public.messages_ocultar_contacto();
alter table public.messages drop column if exists datos_ocultos;

drop policy if exists "messages_insert" on public.messages;
create policy "messages_insert" on public.messages
  for insert to authenticated
  with check (auth.uid() = sender_id and not public.is_blocked_with(receiver_id));
drop function if exists public.puede_escribir_a(uuid);

create or replace function public.puede_ver_historia(autor uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select case
    when auth.uid() is null then false
    when auth.uid() = autor then true
    else exists (
      select 1 from public.users yo, public.users el
       where yo.id = auth.uid() and el.id = autor
         and ((yo.account_type in ('candidato', 'confidencial', 'stealth') and el.account_type = 'empresa')
           or (yo.account_type in ('empresa', 'headhunter') and el.account_type = 'candidato')))
  end;
$$;

drop table if exists public.freelancer_reviews;
drop function if exists public.open_freelancer_conversation(uuid, uuid);
drop table if exists public.freelancer_contact_ledger;
drop function if exists public.freelancer_contact_price();
delete from public.candidate_unlock_pricing where product_key = 'freelancer_contact';
alter table public.candidate_unlock_pricing drop constraint if exists candidate_unlock_pricing_product_check;
alter table public.candidate_unlock_pricing add constraint candidate_unlock_pricing_product_check
  check (product_key = 'stealth_profile');
drop table if exists public.freelancer_services;
drop function if exists public.freelancer_services_guardar();
drop function if exists public._ocultar_contacto(text);
drop function if exists public._es_freelancer(uuid);
