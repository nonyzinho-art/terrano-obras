-- Exclusão definitiva de cotação (limpeza de testes e cotações abandonadas).
-- Pode: quem criou a cotação ou a coordenação. Cotação aprovada não pode, porque gerou um orçamento.
-- Os projetos anexados continuam nos documentos da obra; só o vínculo com a cotação é removido.
create function private.delete_quote(p_quote uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare q public.quote_requests%rowtype; role_name text;
begin
 if auth.uid() is null then raise exception 'Entre na sua conta';end if;
 select * into q from public.quote_requests where id=p_quote for update;
 if not found or not public.can_access_work(q.work_id,true) then raise exception 'Cotação não encontrada ou sem acesso';end if;
 select role into role_name from public.app_profiles where user_id=auth.uid() and active;
 if q.created_by is distinct from auth.uid() and coalesce(role_name,'') not in ('administrador','diretor','coordenador_obras') then
  raise exception 'Somente quem criou a cotação ou a coordenação pode excluí-la';
 end if;
 if q.status='aprovada' or q.budget_id is not null then
  raise exception 'Cotação aprovada não pode ser excluída, porque gerou um orçamento';
 end if;
 update public.quote_requests set selected_proposal=null where id=q.id;
 delete from public.quote_prices pr using public.quote_proposals p, public.quote_invites i
  where pr.proposal_id=p.id and p.invite_id=i.id and i.quote_id=q.id;
 delete from public.quote_proposals p using public.quote_invites i where p.invite_id=i.id and i.quote_id=q.id;
 delete from public.quote_approvals where quote_id=q.id;
 delete from public.quote_documents where quote_id=q.id;
 delete from public.quote_invites where quote_id=q.id;
 delete from public.quote_items where quote_id=q.id;
 delete from public.quote_requests where id=q.id;
 return q.work_id;
end $$;
revoke all on function private.delete_quote(uuid) from public,anon,authenticated;
grant execute on function private.delete_quote(uuid) to authenticated;
create function public.delete_quote(p_quote uuid) returns uuid
language sql security invoker set search_path='' as $$select private.delete_quote(p_quote)$$;
revoke all on function public.delete_quote(uuid) from public,anon;
grant execute on function public.delete_quote(uuid) to authenticated;
