-- Deshace la 077 sin tocar datos de usuarios.
-- OJO: borra la auditoría del admin. Exportala antes si la necesitás.
begin;
drop function if exists public.admin_dashboard(int), public.admin_users(text,text,text,text,text,int,int),
  public.admin_user_detail(uuid), public.admin_reveal_confidential(uuid,text), public.admin_set_suspension(uuid,boolean,text),
  public.admin_jobs(text,text,int,int), public.admin_set_job_active(uuid,boolean,text), public.admin_funnel(int),
  public.admin_stories(text,int,int), public.admin_hide_story(uuid,text), public.admin_videos(int,int),
  public.admin_reports(text,int,int), public.admin_report_action(uuid,text,text), public.admin_payments(text,int,int),
  public.admin_finance(), public.admin_credits(int), public.admin_adjust_credits(uuid,int,text), public.admin_boosts(),
  public.admin_products(), public.admin_update_product(text,numeric,int,int,int,boolean,text), public.admin_geo(),
  public.admin_list_admins(), public.admin_set_admin(text,text,boolean,text), public.admin_audit(text,int,int),
  public.admin_log_export(text,int), public.admin_whoami(), public.admin_log(text,text,text,text,jsonb,jsonb,text),
  public.admin_motivo(text), public.admin_tipo(text);
drop table if exists public.admin_audit_log;
drop function if exists public.admin_audit_inmutable(), public.admin_require(text), public.admin_my_role(), public.admin_perms_for(text);
delete from public.payment_products p where p.product_key in ('plan_empresa_standard','plan_empresa_premium')
  and not exists (select 1 from public.payment_orders o where o.product_key = p.product_key);
alter table public.admin_memberships drop constraint if exists admin_memberships_role_chk;
alter table public.admin_memberships drop column if exists admin_role;
commit;
