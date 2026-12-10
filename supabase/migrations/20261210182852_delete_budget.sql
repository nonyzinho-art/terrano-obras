-- Exclusão de orçamento e exclusão conjunta cotação aprovada ↔ orçamento gerado por ela.
-- Apaga itens, medições (e adiantamentos), linha de base e vínculos de documentos.
-- Diários e fotos continuam na obra, apenas sem o vínculo com o orçamento.

-- Partes internas (sem acesso direto pelo aplicativo).
create function private.purge_quote(p_quote uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 update public.quote_requests set selected_proposal=null where id=p_quote;
 delete from public.quote_prices pr using public.quote_proposals p, public.quote_invites i
  where pr.proposal_id=p.id and p.invite_id=i.id and i.quote_id=p_quote;
 delete from public.quote_proposals p using public.quote_invites i where p.invite_id=i.id and i.quote_id=p_quote;
 delete from public.quote_approvals where quote_id=p_quote;
 delete from public.quote_documents where quote_id=p_quote;
 delete from public.quote_invites where quote_id=p_quote;
 delete from public.quote_items where quote_id=p_quote;
 delete from public.quote_requests where id=p_quote;
end $$;
revoke all on function private.purge_quote(uuid) from public,anon,authenticated;

create function private.purge_budget(p_budget uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 delete from public.telegram_conversations where budget_id=p_budget;
 delete from public.daily_report_items where budget_id=p_budget
  or budget_item_id in (select id from public.budget_items where budget_id=p_budget);
 update public.photos set budget_id=null where budget_id=p_budget;
 update public.daily_reports set budget_id=null where budget_id=p_budget;
 delete from public.budget_measurement_items where budget_id=p_budget;
 update public.budget_measurements set replaces_id=null where budget_id=p_budget and replaces_id is not null;
 delete from public.budget_measurements where budget_id=p_budget;
 delete from public.budget_documents where budget_id=p_budget;
 delete from public.budgets where id=p_budget;
end $$;
revoke all on function private.purge_budget(uuid) from public,anon,authenticated;

-- Excluir cotação: quem criou ou a coordenação; cotação aprovada só a coordenação, e leva junto
-- o orçamento que ela gerou.
create or replace function private.delete_quote(p_quote uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare q public.quote_requests%rowtype; role_name text; coord boolean;
begin
 if auth.uid() is null then raise exception 'Entre na sua conta';end if;
 select * into q from public.quote_requests where id=p_quote for update;
 if not found or not public.can_access_work(q.work_id,true) then raise exception 'Cotação não encontrada ou sem acesso';end if;
 select role into role_name from public.app_profiles where user_id=auth.uid() and active;
 coord:=coalesce(role_name,'') in ('administrador','diretor','coordenador_obras');
 if q.created_by is distinct from auth.uid() and not coord then
  raise exception 'Somente quem criou a cotação ou a coordenação pode excluí-la';
 end if;
 if (q.status='aprovada' or q.budget_id is not null) and not coord then
  raise exception 'Somente a coordenação pode excluir uma cotação aprovada, porque ela gerou um orçamento';
 end if;
 perform private.purge_quote(q.id);
 if q.budget_id is not null then perform private.purge_budget(q.budget_id); end if;
 return q.work_id;
end $$;

-- Excluir orçamento: somente a coordenação; se veio de uma cotação aprovada, ela é excluída junto.
create function private.delete_budget(p_budget uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare b public.budgets%rowtype; role_name text; q uuid;
begin
 if auth.uid() is null then raise exception 'Entre na sua conta';end if;
 select * into b from public.budgets where id=p_budget for update;
 if not found or not public.can_access_work(b.work_id,true) then raise exception 'Orçamento não encontrado ou sem acesso';end if;
 select role into role_name from public.app_profiles where user_id=auth.uid() and active;
 if coalesce(role_name,'') not in ('administrador','diretor','coordenador_obras') then
  raise exception 'Somente coordenador de obras, diretor ou administrador pode excluir orçamentos';
 end if;
 for q in select id from public.quote_requests where budget_id=p_budget loop
  perform private.purge_quote(q);
 end loop;
 perform private.purge_budget(p_budget);
 return b.work_id;
end $$;
revoke all on function private.delete_budget(uuid) from public,anon,authenticated;
grant execute on function private.delete_budget(uuid) to authenticated;
create function public.delete_budget(p_budget uuid) returns uuid
language sql security invoker set search_path='' as $$select private.delete_budget(p_budget)$$;
revoke all on function public.delete_budget(uuid) from public,anon;
grant execute on function public.delete_budget(uuid) to authenticated;
