-- ============================================================
-- MATILDA · Paso 4: confirmar existencias antes de aceptar
-- Después de los pasos 1, 2 y 3, en Supabase → SQL Editor → Run.
-- No borra pedidos ni cambia el menú. Se puede volver a correr sin problema.
-- ============================================================
begin;

-- Seguro: si este no es el proyecto de Matilda, se detiene aquí y no cambia nada
do $$ begin
  if to_regclass('public.presentaciones') is null or to_regclass('public.producto_sucursal') is null then
    raise exception 'Este no es el proyecto de Matilda. No se cambió nada. Cambia de proyecto arriba a la izquierda y corre el archivo ahí.';
  end if;
end $$;

-- 'falta' = la sucursal avisó que no hay algo y se espera la respuesta del cliente
alter table pedidos drop constraint if exists pedidos_estado_check;
alter table pedidos add constraint pedidos_estado_check check (estado in ('nuevo','falta','prep','listo','camino','entregado','cancelado'));
-- cuántas piezas quedan de lo que pidió; vacío = sí hay
alter table pedido_items add column if not exists quedan int;
alter table pedido_items drop constraint if exists pedido_items_quedan_check;
alter table pedido_items add constraint pedido_items_quedan_check check (quedan >= 0 and quedan < cantidad);

-- ---------- La sucursal avisa qué falta. Con la lista vacía corrige: "me equivoqué, sí hay" ----------
create or replace function faltan(p_id bigint, p_items jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare v public.pedidos; it jsonb; v_corrige boolean;
begin
  select * into v from public.pedidos where id = p_id for update;
  if not found or not public.puede(v.sucursal_id) then raise exception 'No tienes acceso a ese pedido.'; end if;
  if jsonb_typeof(p_items) is distinct from 'array' then raise exception 'Marca qué falta.'; end if;
  v_corrige := jsonb_array_length(p_items) = 0;
  if v_corrige and v.estado <> 'falta' then raise exception 'El cliente ya respondió. Revisa el pedido.'; end if;
  if not v_corrige and v.estado <> 'nuevo' then raise exception 'Ese pedido ya no está por confirmar.'; end if;
  if v.pagado then raise exception 'Este pedido ya está pagado. Llámale al cliente para cambiarlo.'; end if;
  update public.pedido_items set quedan = null where pedido_id = p_id;
  for it in select * from jsonb_array_elements(p_items) loop
    update public.pedido_items set quedan = (it->>'quedan')::int
      where id = (it->>'id')::bigint and pedido_id = p_id and (it->>'quedan')::int >= 0 and (it->>'quedan')::int < cantidad;
    if not found then raise exception 'El pedido cambió. Revísalo otra vez.'; end if;
  end loop;
  update public.pedidos set estado = case when v_corrige then 'nuevo' else 'falta' end, actualizado = now() where id = p_id;
  insert into public.pedido_eventos (pedido_id, que, quien) values (p_id, case when v_corrige then 'sí hay' else 'falta algo' end, (select (y).nombre from public.yo() y));
end $$;

-- ---------- El cliente responde con su link secreto: seguir, cambiar o cancelar ----------
create or replace function responder_pedido(p_token uuid, p_cambios jsonb default '[]', p_cancelar boolean default false) returns void
language plpgsql security definer set search_path = '' as $$
declare v public.pedidos; c jsonb; v_it public.pedido_items; v_pre public.presentaciones; v_pro public.productos; v_hechos bigint[] := '{}'; v_total numeric; v_cambia boolean;
begin
  select * into v from public.pedidos where token = p_token for update;
  if not found then raise exception 'Ese pedido ya no existe.'; end if;

  if p_cancelar then
    if v.estado not in ('nuevo','falta') or v.pagado then raise exception 'La sucursal ya confirmó tu pedido. Escríbeles para cancelarlo.'; end if;
    update public.pedidos set estado = 'cancelado', motivo = 'Canceló el cliente', actualizado = now() where id = v.id;
    insert into public.pedido_eventos (pedido_id, que, quien) values (v.id, 'cancelado', 'cliente');
    return;
  end if;

  if v.estado <> 'falta' then raise exception 'Tu pedido ya cambió. Revísalo otra vez.'; end if;
  if jsonb_typeof(p_cambios) is distinct from 'array' or jsonb_array_length(p_cambios) > 40 then raise exception 'Recarga la página e intenta otra vez.'; end if;
  v_cambia := jsonb_array_length(p_cambios) > 0;
  for c in select * from jsonb_array_elements(p_cambios) loop
    select * into v_it from public.pedido_items where id = (c->>'item')::bigint and pedido_id = v.id and quedan is not null;
    if not found or v_it.id = any (v_hechos) then raise exception 'Tu pedido ya cambió. Revísalo otra vez.'; end if;
    v_hechos := v_hechos || v_it.id;
    select * into v_pre from public.presentaciones where id = (c->>'presentacion')::bigint and activo;
    if not found then raise exception 'El menú cambió. Elige otra cosa.'; end if;
    select * into v_pro from public.productos where id = v_pre.producto_id and activo;
    if not found or not exists (select 1 from public.producto_sucursal where producto_id = v_pro.id and sucursal_id = v.sucursal_id and disponible) then
      raise exception 'Eso se acaba de agotar. Elige otra cosa.'; end if;
    if exists (select 1 from public.pedido_items where pedido_id = v.id and presentacion_id = v_pre.id and quedan is not null) then raise exception 'Tampoco queda suficiente de %. Elige otra cosa.', v_pro.nombre; end if;
    -- lo que va con anticipación solo puede cambiarse por algo con la misma regla
    if v_pre.regla is not null and v_pre.regla is distinct from (select regla from public.presentaciones where id = v_it.presentacion_id) then
      raise exception '% se pide con anticipación. Elige otra cosa.', v_pro.nombre; end if;
    insert into public.pedido_items (pedido_id, producto_id, presentacion_id, nombre, presentacion, cantidad, precio_unitario)
    values (v.id, v_pro.id, v_pre.id, v_pro.nombre, v_pre.nombre, v_it.cantidad - v_it.quedan, v_pre.precio);
  end loop;
  delete from public.pedido_items where pedido_id = v.id and quedan = 0;
  update public.pedido_items set cantidad = quedan, quedan = null where pedido_id = v.id and quedan > 0;
  select sum(cantidad * precio_unitario) into v_total from public.pedido_items where pedido_id = v.id;
  if v_total is null then raise exception 'Tu pedido quedaría vacío. Elige otra cosa o cancélalo.'; end if;
  -- si cambió algo, la sucursal revisa que haya; si solo quitó lo que falta, ya queda confirmado
  update public.pedidos set total = v_total, estado = case when v_cambia then 'nuevo' else 'prep' end, actualizado = now() where id = v.id;
  insert into public.pedido_eventos (pedido_id, que, quien) values (v.id, case when v_cambia then 'cambió productos' else 'siguió sin lo que falta' end, 'cliente');
end $$;

-- ---------- El seguimiento ahora también trae los productos, porque pueden cambiar ----------
create or replace function ver_pedido(p_token uuid) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id',p.id,'estado',p.estado,'tipo',p.tipo,'sucursal',p.sucursal_id,'fecha',p.fecha,'hora',p.hora,'total',p.total,'pagado',p.pagado,'motivo',p.motivo,
    'items',(select jsonb_agg(jsonb_build_object('id',i.id,'producto',i.producto_id,'presentacion_id',i.presentacion_id,'nombre',i.nombre,'presentacion',i.presentacion,'extras',i.extras,'nota',i.nota,'cantidad',i.cantidad,'precio',i.precio_unitario,'quedan',i.quedan) order by i.id)
      from public.pedido_items i where i.pedido_id = p.id))
  from public.pedidos p where p.token = p_token $$;

-- ---------- Igual que antes, más: respeta si el cliente ya canceló y permite rechazar mientras se espera su respuesta ----------
create or replace function cambiar_estado(p_id bigint, p_estado text, p_motivo text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare v public.pedidos;
begin
  select * into v from public.pedidos where id = p_id for update;
  if not found or not public.puede(v.sucursal_id) then raise exception 'No tienes acceso a ese pedido.'; end if;
  if p_estado is null or p_estado not in ('nuevo','prep','listo','camino','entregado','cancelado') then raise exception 'Estado desconocido.'; end if;
  if v.estado = 'cancelado' and v.motivo = 'Canceló el cliente' then raise exception 'El cliente ya canceló este pedido.'; end if;
  if v.estado = 'falta' and p_estado <> 'cancelado' then raise exception 'Estamos esperando la respuesta del cliente.'; end if;
  if p_estado = 'cancelado' and v.estado not in ('nuevo','falta') and not public.tiene_rol('dueno','gerente') then raise exception 'Solo el dueño o el gerente pueden cancelar un pedido ya aceptado.'; end if;
  if p_estado = 'cancelado' and nullif(trim(coalesce(p_motivo,'')),'') is null then raise exception 'Elige el motivo.'; end if;
  if p_estado <> 'cancelado' then update public.pedido_items set quedan = null where pedido_id = p_id and quedan is not null; end if;
  update public.pedidos set estado = p_estado, motivo = case when p_estado = 'cancelado' then left(trim(p_motivo),120) end, actualizado = now(),
    pagado = case when metodo_pago = 'efectivo' then p_estado = 'entregado' else pagado end where id = p_id;
  insert into public.pedido_eventos (pedido_id, que, quien) values (p_id, p_estado, (select (y).nombre from public.yo() y));
end $$;

revoke all on function faltan(bigint,jsonb), responder_pedido(uuid,jsonb,boolean) from public, anon, authenticated;
grant execute on function faltan(bigint,jsonb) to authenticated;
grant execute on function responder_pedido(uuid,jsonb,boolean) to anon, authenticated;

commit;
notify pgrst, 'reload schema';

-- Al terminar debe salir: 2
select count(*) as funciones_nuevas from pg_proc where pronamespace = 'public'::regnamespace and proname in ('faltan','responder_pedido');
