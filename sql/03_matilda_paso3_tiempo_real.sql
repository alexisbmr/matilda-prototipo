-- ============================================================
-- MATILDA · Paso 3: avisos al instante
-- Después de los pasos 1 y 2, en Supabase → SQL Editor → Run.
-- No cambia pedidos ni menú. Se puede volver a correr sin problema.
-- ============================================================
begin;

-- La tienda y el panel se enteran en cuanto cambia algo de estas tablas.
-- Cada quien recibe solo lo que ya tiene permiso de leer: los pedidos, solo el personal de esa sucursal.
do $$
declare t text;
begin
  foreach t in array array['pedidos','producto_sucursal','productos','presentaciones','sucursales','horarios','dias_cerrados'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- El cliente y quien recibe el regalo no pueden leer la tabla de pedidos, así que se les manda
-- un "algo cambió" vacío a su link secreto; su página pregunta entonces cómo va.
create or replace function avisar_pedido() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  begin
    perform realtime.send('{}'::jsonb, 'cambio', 'pedido-' || new.token, false);
    if new.regalo_token is not null then perform realtime.send('{}'::jsonb, 'cambio', 'pedido-' || new.regalo_token, false); end if;
  exception when others then null;   -- un aviso que falla nunca debe detener un pedido
  end;
  return null;
end $$;
revoke all on function avisar_pedido() from public, anon, authenticated;
drop trigger if exists avisar_pedido on pedidos;
create trigger avisar_pedido after update of estado, pagado on pedidos for each row execute function avisar_pedido();

commit;

-- Al terminar debe salir: 7
select count(*) as tablas_en_vivo from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public'
  and tablename in ('pedidos','producto_sucursal','productos','presentaciones','sucursales','horarios','dias_cerrados');
