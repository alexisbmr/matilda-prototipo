-- ============================================================
-- MATILDA · Paso 2: pedidos, accesos al panel, edición del menú y fotos
-- Se corre UNA sola vez, después del paso 1, en Supabase → SQL Editor → Run.
-- Va todo junto: si algo falla, no se guarda nada a medias.
-- ============================================================
begin;

-- ---------- Quién entra al panel ----------
create table personal (
  id          bigint generated always as identity primary key,
  email       text not null unique check (email = lower(email)),
  nombre      text not null,
  rol         text not null check (rol in ('dueno','gerente','personal')),
  sucursal_id text references sucursales(id) on delete cascade,   -- vacío = todas
  activo      boolean not null default true
);
-- Primera cuenta: dueño, con todas las sucursales. Al entregar, se cambia por la de Matilda.
insert into personal (email, nombre, rol) values ('alexisborjamr@gmail.com', 'Alexis', 'dueno');

-- El correo sale de la sesión que revisa Supabase, no de lo que mande la página
create function yo() returns personal language sql stable security definer set search_path = '' as $$
  select p.* from public.personal p join auth.users u on lower(u.email) = p.email
  where u.id = auth.uid() and u.email_confirmed_at is not null and p.activo $$;
create function puede(p_sucursal text) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select (y).id is not null and ((y).sucursal_id is null or (y).sucursal_id = p_sucursal) from public.yo() y), false) $$;
create function tiene_rol(variadic p_roles text[]) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select (y).rol = any (p_roles) from public.yo() y), false) $$;
create function mi_acceso() returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('nombre', (y).nombre, 'rol', (y).rol, 'sucursal_id', (y).sucursal_id) from public.yo() y where (y).id is not null $$;

-- ---------- Pausas y días cerrados ----------
alter table sucursales add column pausada boolean not null default false;
create table dias_cerrados (
  sucursal_id text not null references sucursales(id) on delete cascade,
  fecha       date not null,
  primary key (sucursal_id, fecha)
);

-- ---------- Pedidos ----------
create table pedidos (
  id              bigint generated always as identity (start with 1001) primary key,
  clave           uuid not null unique,                              -- evita pedidos dobles si tocan dos veces
  token           uuid not null unique default gen_random_uuid(),    -- link del cliente
  regalo_token    uuid unique,                                       -- link de quien recibe el regalo (sin precios)
  sucursal_id     text not null references sucursales(id),
  cliente_nombre  text not null,
  cliente_tel     text not null,
  tipo            text not null check (tipo in ('domicilio','recoger')),
  direccion       text,
  referencias     text,
  metodo_pago     text not null check (metodo_pago in ('tarjeta','transferencia','efectivo')),
  pagado          boolean not null default false,
  estado          text not null default 'nuevo' check (estado in ('nuevo','prep','listo','camino','entregado','cancelado')),
  motivo          text,
  fecha           date not null,
  hora            time,                                              -- vacío = lo antes posible
  total           numeric(10,2) not null,
  regalo_para     text,
  regalo_tel      text,
  regalo_mensaje  text,
  regalo_sorpresa boolean not null default false,
  creado          timestamptz not null default now(),
  actualizado     timestamptz not null default now()
);
create table pedido_items (
  id              bigint generated always as identity primary key,
  pedido_id       bigint not null references pedidos(id) on delete cascade,
  producto_id     text references productos(id) on delete set null,
  presentacion_id bigint references presentaciones(id) on delete set null,
  nombre          text not null,              -- se guarda como estaba ese día, aunque luego cambie el menú
  presentacion    text not null,
  extras          text not null default '',
  nota            text,
  cantidad        int not null check (cantidad between 1 and 50),
  precio_unitario numeric(10,2) not null
);
create table pedido_eventos (
  id        bigint generated always as identity primary key,
  pedido_id bigint not null references pedidos(id) on delete cascade,
  que       text not null,
  quien     text,
  cuando    timestamptz not null default now()
);
create index on pedidos (sucursal_id, estado, fecha);
create index on pedidos (cliente_tel, creado);
create index on pedido_items (pedido_id);
create index on pedido_eventos (pedido_id);

-- ---------- La tienda guarda un pedido. El precio y las fechas los revisa la base de datos ----------
create function crear_pedido(p jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_suc public.sucursales; v_aj public.ajustes; v_pre public.presentaciones; v_pro public.productos; v_h public.horarios;
  v_ped public.pedidos; it jsonb; ex text; v_an public.anadidos;
  v_ahora timestamp := now() at time zone 'America/Mexico_City';
  v_clave uuid; v_nom text := trim(coalesce(p->>'nombre','')); v_tel text := regexp_replace(coalesce(p->>'telefono',''),'\D','','g');
  v_tipo text := p->>'tipo'; v_dir text := nullif(trim(coalesce(p->>'direccion','')),''); v_pago text := p->>'pago';
  v_regalo boolean := coalesce((p->>'es_regalo')::boolean,false); v_para text := nullif(trim(coalesce(p->>'regalo_para','')),'');
  v_rtel text := regexp_replace(coalesce(p->>'regalo_tel',''),'\D','','g');
  v_fecha date; v_hora time; v_unit numeric; v_total numeric := 0; v_txt text; v_q int; v_anticipo boolean := false; v_finde boolean := false; v_min timestamp;
begin
  begin v_clave := (p->>'clave')::uuid; v_fecha := (p->>'fecha')::date; v_hora := nullif(p->>'hora','')::time;
  exception when others then raise exception 'No entendimos la fecha del pedido. Recarga la página.'; end;
  if v_clave is null then raise exception 'Recarga la página e intenta otra vez.'; end if;
  select * into v_ped from public.pedidos where clave = v_clave;
  if found then return jsonb_build_object('id',v_ped.id,'token',v_ped.token,'regalo_token',v_ped.regalo_token,'total',v_ped.total); end if;

  select * into v_suc from public.sucursales where id = p->>'sucursal' and activo;
  if not found then raise exception 'Esa sucursal no está disponible.'; end if;
  if v_suc.pausada then raise exception '% no está recibiendo pedidos en este momento.', v_suc.nombre; end if;
  if length(v_nom) not between 2 and 60 then raise exception 'Escribe tu nombre.'; end if;
  if v_tel !~ '^[0-9]{10}$' then raise exception 'Tu teléfono debe tener 10 dígitos.'; end if;
  if v_tipo is null or v_tipo not in ('domicilio','recoger') then raise exception 'Elige cómo recibes tu pedido.'; end if;
  if v_tipo = 'domicilio' and coalesce(length(v_dir),0) not between 5 and 200 then raise exception 'Escribe la dirección de entrega.'; end if;
  if v_pago is null or v_pago not in ('tarjeta','transferencia','efectivo') then raise exception 'Elige cómo quieres pagar.'; end if;
  if v_regalo then
    if coalesce(length(v_para),0) not between 1 and 40 then raise exception 'Escribe el nombre de quien recibe el regalo.'; end if;
    if v_tipo = 'domicilio' and v_rtel !~ '^[0-9]{10}$' then raise exception 'El teléfono de quien lo recibe debe tener 10 dígitos.'; end if;
    if v_tipo = 'domicilio' and v_pago = 'efectivo' then raise exception 'Los regalos a domicilio no se pueden pagar en efectivo.'; end if;
  end if;
  if jsonb_typeof(p->'items') is distinct from 'array' or jsonb_array_length(p->'items') not between 1 and 40 then raise exception 'Tu pedido está vacío.'; end if;
  -- freno contra pedidos falsos: máximo 5 sin aceptar por teléfono en una hora
  if (select count(*) from public.pedidos where cliente_tel = v_tel and estado = 'nuevo' and creado > now() - interval '1 hour') >= 5 then
    raise exception 'Ya tienes varios pedidos por confirmar. Espera a que la sucursal los acepte.'; end if;

  select * into v_aj from public.ajustes where id = 1;
  insert into public.pedidos (clave, regalo_token, sucursal_id, cliente_nombre, cliente_tel, tipo, direccion, referencias, metodo_pago, fecha, hora, total, regalo_para, regalo_tel, regalo_mensaje, regalo_sorpresa)
  values (v_clave, case when v_regalo then gen_random_uuid() end, v_suc.id, v_nom, v_tel, v_tipo, case when v_tipo='domicilio' then v_dir end,
    case when v_tipo='domicilio' then nullif(left(trim(coalesce(p->>'referencias','')),120),'') end, v_pago, coalesce(v_fecha, v_ahora::date), v_hora, 0,
    case when v_regalo then v_para end, case when v_regalo then nullif(v_rtel,'') end, case when v_regalo then nullif(left(trim(coalesce(p->>'regalo_mensaje','')),160),'') end,
    v_regalo and coalesce((p->>'regalo_sorpresa')::boolean,false))
  returning * into v_ped;

  for it in select * from jsonb_array_elements(p->'items') loop
    select * into v_pre from public.presentaciones where id = (it->>'presentacion')::bigint and activo;
    if not found then raise exception 'El menú cambió. Recarga la página y revisa tu pedido.'; end if;
    select * into v_pro from public.productos where id = v_pre.producto_id and activo;
    if not found then raise exception 'El menú cambió. Recarga la página y revisa tu pedido.'; end if;
    if not exists (select 1 from public.producto_sucursal where producto_id = v_pro.id and sucursal_id = v_suc.id and disponible) then
      raise exception '% está agotado en %.', v_pro.nombre, v_suc.nombre; end if;
    v_q := (it->>'cantidad')::int;
    if v_q is null or v_q not between 1 and 50 then raise exception 'Revisa las cantidades.'; end if;
    v_unit := v_pre.precio; v_txt := '';
    if nullif(it->>'foam','') is not null then
      if not v_pro.acepta_foam or not exists (select 1 from public.foam_sabores where nombre = it->>'foam' and activo) then raise exception 'Ese cold foam no está disponible.'; end if;
      v_unit := v_unit + v_aj.foam_precio; v_txt := 'Cold foam ' || lower(it->>'foam');
    end if;
    for ex in select distinct x from jsonb_array_elements_text(coalesce(it->'extras','[]')) x loop
      select a.* into v_an from public.anadidos a join public.producto_anadidos pa on pa.anadido_id = a.id where a.id = ex and a.activo and pa.producto_id = v_pro.id;
      if not found then raise exception 'Uno de los añadidos ya no está disponible.'; end if;
      v_unit := v_unit + v_an.precio; v_txt := concat_ws(', ', nullif(v_txt,''), v_an.nombre);
    end loop;
    v_anticipo := v_anticipo or v_pre.regla is not null; v_finde := v_finde or v_pre.regla is not distinct from 'finde';
    v_total := v_total + v_unit * v_q;
    insert into public.pedido_items (pedido_id, producto_id, presentacion_id, nombre, presentacion, extras, nota, cantidad, precio_unitario)
    values (v_ped.id, v_pro.id, v_pre.id, v_pro.nombre, v_pre.nombre, v_txt, nullif(left(trim(coalesce(it->>'nota','')),140),''), v_q, v_unit);
  end loop;

  -- ¿se puede entregar ese día y a esa hora?
  select * into v_h from public.horarios where sucursal_id = v_suc.id and dia = extract(dow from v_ped.fecha);
  if not found or exists (select 1 from public.dias_cerrados where sucursal_id = v_suc.id and fecha = v_ped.fecha) then raise exception 'Ese día % está cerrada.', v_suc.nombre; end if;
  if v_ped.fecha > v_ahora::date + 60 then raise exception 'Elige una fecha más cercana.'; end if;
  if v_finde and extract(dow from v_ped.fecha) not in (0,6) then raise exception 'Tu pedido lleva productos que solo salen en sábado o domingo.'; end if;
  -- dos minutos de tolerancia, por lo que tarda en llegar el pedido
  v_min := v_ahora - interval '2 minutes' + case when v_anticipo then make_interval(hours => v_aj.anticipo_horas) else make_interval(mins => v_aj.preparar_min) end;
  if v_hora is null then
    if v_anticipo then raise exception 'Tu pedido lleva productos que se piden con anticipación. Elige día y hora.'; end if;
    if v_ped.fecha <> v_ahora::date or v_ahora::time not between v_h.abre and v_h.cierra or v_min > v_ped.fecha + v_h.cierra then raise exception 'La sucursal ya no alcanza a prepararlo hoy. Elige día y hora.'; end if;
  elsif v_hora < v_h.abre or v_hora >= v_h.cierra then raise exception 'A esa hora la sucursal está cerrada.';
  elsif v_ped.fecha + v_hora < v_min then raise exception 'Ese horario ya no está disponible. Elige otro.';
  end if;

  update public.pedidos set total = v_total where id = v_ped.id returning * into v_ped;
  insert into public.pedido_eventos (pedido_id, que) values (v_ped.id, 'nuevo');
  return jsonb_build_object('id',v_ped.id,'token',v_ped.token,'regalo_token',v_ped.regalo_token,'total',v_ped.total);
end $$;

-- Seguimiento del cliente (con su link secreto)
create function ver_pedido(p_token uuid) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id',p.id,'estado',p.estado,'tipo',p.tipo,'sucursal',p.sucursal_id,'fecha',p.fecha,'hora',p.hora,'total',p.total,'pagado',p.pagado)
  from public.pedidos p where p.token = p_token $$;
-- Lo que ve quien recibe el regalo: nunca precio, pago, teléfonos ni dirección
create function ver_regalo(p_token uuid) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('para',p.regalo_para,'de',p.cliente_nombre,'mensaje',p.regalo_mensaje,'estado',p.estado,'tipo',p.tipo,'sucursal',p.sucursal_id,'fecha',p.fecha,'hora',p.hora,
    'items', case when p.regalo_sorpresa then null else (select jsonb_agg(jsonb_build_object('cantidad',i.cantidad,'nombre',i.nombre,'presentacion',i.presentacion,'foto',coalesce(pr.foto,pd.foto),'foto_llena',coalesce(pd.foto_llena,false)) order by i.id)
      from public.pedido_items i left join public.presentaciones pr on pr.id = i.presentacion_id left join public.productos pd on pd.id = i.producto_id where i.pedido_id = p.id) end)
  from public.pedidos p where p.regalo_token = p_token $$;

-- ---------- Lo que hace el panel con los pedidos ----------
create function cambiar_estado(p_id bigint, p_estado text, p_motivo text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare v public.pedidos;
begin
  select * into v from public.pedidos where id = p_id for update;
  if not found or not public.puede(v.sucursal_id) then raise exception 'No tienes acceso a ese pedido.'; end if;
  if p_estado is null or p_estado not in ('nuevo','prep','listo','camino','entregado','cancelado') then raise exception 'Estado desconocido.'; end if;
  if p_estado = 'cancelado' and v.estado <> 'nuevo' and not public.tiene_rol('dueno','gerente') then raise exception 'Solo el dueño o el gerente pueden cancelar un pedido ya aceptado.'; end if;
  if p_estado = 'cancelado' and nullif(trim(coalesce(p_motivo,'')),'') is null then raise exception 'Elige el motivo.'; end if;
  update public.pedidos set estado = p_estado, motivo = case when p_estado = 'cancelado' then left(trim(p_motivo),120) end, actualizado = now(),
    pagado = case when metodo_pago = 'efectivo' then p_estado = 'entregado' else pagado end where id = p_id;
  insert into public.pedido_eventos (pedido_id, que, quien) values (p_id, p_estado, (select (y).nombre from public.yo() y));
end $$;
create function marcar_pagado(p_id bigint, p_pagado boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare v public.pedidos;
begin
  select * into v from public.pedidos where id = p_id;
  if not found or not public.puede(v.sucursal_id) or not public.tiene_rol('dueno','gerente') then raise exception 'Solo el dueño o el gerente pueden confirmar pagos.'; end if;
  update public.pedidos set pagado = p_pagado, actualizado = now() where id = p_id;
  insert into public.pedido_eventos (pedido_id, que, quien) values (p_id, case when p_pagado then 'pagado' else 'pago quitado' end, (select (y).nombre from public.yo() y));
end $$;

-- ---------- Lo que hace el panel con el menú y los horarios ----------
create function guardar_producto(p jsonb) returns text
language plpgsql security definer set search_path = '' as $$
declare v_id text := nullif(p->>'id',''); v_cat text := p->>'categoria'; v jsonb; n int := 0; v_ids bigint[] := '{}'; v_pid bigint;
begin
  if not public.tiene_rol('dueno') then raise exception 'Solo el dueño puede editar el menú.'; end if;
  if length(trim(coalesce(p->>'nombre',''))) not between 2 and 60 then raise exception 'Escribe el nombre del producto.'; end if;
  if jsonb_typeof(p->'presentaciones') is distinct from 'array' or jsonb_array_length(p->'presentaciones') = 0 then raise exception 'Agrega al menos una presentación con precio.'; end if;
  if nullif(trim(coalesce(p->>'categoria_nueva','')),'') is not null then
    insert into public.categorias (id, nombre, orden) values (gen_random_uuid()::text, left(trim(p->>'categoria_nueva'),40), (select coalesce(max(orden),0)+1 from public.categorias)) returning id into v_cat;
  end if;
  if v_id is null then
    insert into public.productos (categoria_id, nombre, orden) values (v_cat, trim(p->>'nombre'), (select coalesce(max(orden),0)+1 from public.productos)) returning id into v_id;
  end if;
  update public.productos set categoria_id = v_cat, nombre = trim(p->>'nombre'), descripcion = nullif(trim(coalesce(p->>'descripcion','')),''), foto = nullif(p->>'foto',''),
    foto_llena = coalesce((p->>'foto_llena')::boolean,false), etiqueta = nullif(trim(coalesce(p->>'etiqueta','')),''), acepta_foam = coalesce((p->>'acepta_foam')::boolean,false) where id = v_id;
  if not found then raise exception 'Ese producto ya no existe.'; end if;
  for v in select * from jsonb_array_elements(p->'presentaciones') loop
    n := n + 1; v_pid := null;
    if length(trim(coalesce(v->>'nombre',''))) = 0 or coalesce((v->>'precio')::numeric,-1) < 0 then raise exception 'Revisa los nombres y precios de las presentaciones.'; end if;
    update public.presentaciones set nombre = trim(v->>'nombre'), detalle = nullif(trim(coalesce(v->>'detalle','')),''), precio = (v->>'precio')::numeric, foto = nullif(v->>'foto',''), regla = nullif(v->>'regla',''), es_frio = coalesce((v->>'es_frio')::boolean,false), orden = n
      where id = (v->>'id')::bigint and producto_id = v_id returning id into v_pid;
    if v_pid is null then
      insert into public.presentaciones (producto_id, nombre, detalle, precio, foto, regla, es_frio, orden) values (v_id, trim(v->>'nombre'), nullif(trim(coalesce(v->>'detalle','')),''), (v->>'precio')::numeric, nullif(v->>'foto',''), nullif(v->>'regla',''), coalesce((v->>'es_frio')::boolean,false), n) returning id into v_pid;
    end if;
    v_ids := v_ids || v_pid;
  end loop;
  delete from public.presentaciones where producto_id = v_id and id <> all (v_ids);
  delete from public.producto_sucursal where producto_id = v_id and sucursal_id not in (select jsonb_array_elements_text(p->'sucursales'));
  insert into public.producto_sucursal (producto_id, sucursal_id) select v_id, x from jsonb_array_elements_text(p->'sucursales') x on conflict do nothing;
  delete from public.producto_anadidos where producto_id = v_id;
  insert into public.producto_anadidos (producto_id, anadido_id) select distinct v_id, x from jsonb_array_elements_text(coalesce(p->'anadidos','[]')) x;
  return v_id;
end $$;
create function poner_activo(p_producto text, p_activo boolean) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.tiene_rol('dueno') then raise exception 'Solo el dueño puede editar el menú.'; end if;
  update public.productos set activo = p_activo where id = p_producto;
end $$;
create function poner_disponible(p_producto text, p_sucursal text, p_disponible boolean) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.puede(p_sucursal) then raise exception 'No tienes acceso a esa sucursal.'; end if;
  update public.producto_sucursal set disponible = p_disponible where producto_id = p_producto and sucursal_id = p_sucursal;
end $$;
create function pausar(p_sucursal text, p_pausar boolean) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.puede(p_sucursal) or not public.tiene_rol('dueno','gerente') then raise exception 'Solo el dueño o el gerente pueden pausar pedidos.'; end if;
  update public.sucursales set pausada = p_pausar where id = p_sucursal;
end $$;
create function cerrar_dia(p_sucursal text, p_fecha date, p_cerrar boolean) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.puede(p_sucursal) or not public.tiene_rol('dueno','gerente') then raise exception 'Solo el dueño o el gerente pueden cambiar los horarios.'; end if;
  if p_cerrar then insert into public.dias_cerrados values (p_sucursal, p_fecha) on conflict do nothing;
  else delete from public.dias_cerrados where sucursal_id = p_sucursal and fecha = p_fecha; end if;
end $$;
create function guardar_horario(p_sucursal text, p_horario jsonb, p_telefono text, p_anticipo int) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.puede(p_sucursal) or not public.tiene_rol('dueno','gerente') then raise exception 'Solo el dueño o el gerente pueden cambiar los horarios.'; end if;
  delete from public.horarios where sucursal_id = p_sucursal;
  insert into public.horarios (sucursal_id, dia, abre, cierra) select p_sucursal, k::int, (v->>0)::time, (v->>1)::time from jsonb_each(p_horario) e(k,v);
  update public.sucursales set telefono = nullif(regexp_replace(coalesce(p_telefono,''),'\D','','g'),'') where id = p_sucursal;
  if public.tiene_rol('dueno') and p_anticipo between 0 and 240 then update public.ajustes set anticipo_horas = p_anticipo where id = 1; end if;
end $$;

-- ---------- Seguridad ----------
do $$
declare t text; f text;
begin
  foreach t in array array['personal','dias_cerrados','pedidos','pedido_items','pedido_eventos'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
  -- nadie llama funciones que no le tocan
  for f in select oid::regprocedure::text from pg_proc where pronamespace = 'public'::regnamespace and proname in
    ('yo','puede','tiene_rol','mi_acceso','crear_pedido','ver_pedido','ver_regalo','cambiar_estado','marcar_pagado','guardar_producto','poner_activo','poner_disponible','pausar','cerrar_dia','guardar_horario') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;
grant execute on function crear_pedido(jsonb), ver_pedido(uuid), ver_regalo(uuid) to anon, authenticated;
grant execute on function puede(text), tiene_rol(text[]), mi_acceso(), cambiar_estado(bigint,text,text), marcar_pagado(bigint,boolean), guardar_producto(jsonb),
  poner_activo(text,boolean), poner_disponible(text,text,boolean), pausar(text,boolean), cerrar_dia(text,date,boolean), guardar_horario(text,jsonb,text,int) to authenticated;

grant select on dias_cerrados to anon, authenticated;
create policy "dias publicos" on dias_cerrados for select to anon, authenticated using (true);
-- los pedidos solo los lee el personal de esa sucursal, y nadie los cambia sin pasar por las funciones
grant select on pedidos, pedido_items, pedido_eventos to authenticated;
create policy "personal lee pedidos"  on pedidos        for select to authenticated using ((select tiene_rol('dueno','gerente','personal')) and puede(sucursal_id));
create policy "personal lee items"    on pedido_items   for select to authenticated using (exists (select 1 from pedidos p where p.id = pedido_id));
create policy "personal lee eventos"  on pedido_eventos for select to authenticated using (exists (select 1 from pedidos p where p.id = pedido_id));
-- el dueño también ve lo descontinuado
create policy "dueno ve todo" on productos for select to authenticated using ((select tiene_rol('dueno')));

-- ---------- Fotos ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('fotos', 'fotos', true, 3145728, array['image/webp','image/jpeg','image/png']);
create policy "dueno sube fotos" on storage.objects for insert to authenticated with check (bucket_id = 'fotos' and (select public.tiene_rol('dueno')));

commit;

-- Al terminar debe salir: 1 persona, 0 pedidos y el almacén de fotos listo
select (select count(*) from personal) as personas, (select count(*) from pedidos) as pedidos, (select public from storage.buckets where id='fotos') as fotos_listas;
