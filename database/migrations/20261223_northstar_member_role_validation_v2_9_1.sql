-- Explicitly reject a missing actor role or null target role in member administration.
-- The complete function body is present in 20261223_northstar_completion_v2_9.sql for clean installs.
-- This migration reapplies the same role checks on already-running installations.
create or replace function private.manage_company_member(p_company_id uuid,p_email text,p_role text,p_is_active boolean,p_branch_ids uuid[])
returns uuid language plpgsql security definer set search_path='' as $$
declare v_actor uuid:=auth.uid(); v_actor_role text; v_target uuid; v_existing_role text; v_membership_id uuid; v_branches uuid[]:=coalesce(p_branch_ids,'{}'::uuid[]);
begin
 if v_actor is null then raise exception 'Authentication required'; end if;
 select role into v_actor_role from public.company_users where company_id=p_company_id and user_id=v_actor and is_active;
 if v_actor_role is null or v_actor_role not in ('owner','admin') then raise exception 'Only company owners and admins can manage members'; end if;
 if p_role is null or p_role not in ('owner','admin','main_manager','branch_manager','branch_staff','accountant') then raise exception 'Invalid company role'; end if;
 if p_role='owner' and v_actor_role<>'owner' then raise exception 'Only an owner can assign the owner role'; end if;
 if nullif(trim(coalesce(p_email,'')),'') is null then raise exception 'User email is required'; end if;
 select u.id into v_target from auth.users u where lower(u.email)=lower(trim(p_email)) and u.deleted_at is null;
 if v_target is null then raise exception 'No registered account was found for this email. The user must register first.'; end if;
 select role into v_existing_role from public.company_users where company_id=p_company_id and user_id=v_target;
 if v_existing_role='owner' and (p_role<>'owner' or not p_is_active) and not exists(select 1 from public.company_users cu where cu.company_id=p_company_id and cu.role='owner' and cu.is_active and cu.user_id<>v_target) then raise exception 'The company must retain at least one active owner'; end if;
 if p_role in ('main_manager','branch_manager','branch_staff','accountant') and cardinality(v_branches)=0 then raise exception 'Select at least one branch for this role'; end if;
 if exists(select 1 from unnest(v_branches) x(branch_id) left join public.branches b on b.id=x.branch_id and b.company_id=p_company_id and b.is_active where b.id is null) then raise exception 'One or more selected branches are invalid or inactive'; end if;
 insert into public.company_users(company_id,user_id,role,is_active) values(p_company_id,v_target,p_role,coalesce(p_is_active,true)) on conflict(company_id,user_id) do update set role=excluded.role,is_active=excluded.is_active returning id into v_membership_id;
 delete from public.branch_access where company_id=p_company_id and user_id=v_target;
 if coalesce(p_is_active,true) and p_role not in ('owner','admin') then
  insert into public.branch_access(company_id,branch_id,user_id,granted_by) select p_company_id,x.branch_id,v_target,v_actor from unnest(v_branches) x(branch_id) on conflict(branch_id,user_id) do update set company_id=excluded.company_id,granted_by=excluded.granted_by;
 end if;
 insert into public.audit_logs(company_id,actor_user_id,action,table_name,record_id,details) values(p_company_id,v_actor,'manage_company_member','company_users',v_membership_id,jsonb_build_object('user_id',v_target,'role',p_role,'is_active',coalesce(p_is_active,true),'branch_ids',v_branches));
 return v_membership_id;
end; $$;
revoke all on function private.manage_company_member(uuid,text,text,boolean,uuid[]) from public,anon;
grant execute on function private.manage_company_member(uuid,text,text,boolean,uuid[]) to authenticated;
