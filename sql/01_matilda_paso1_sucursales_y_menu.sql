-- ============================================================
-- MATILDA · Paso 1: sucursales y menú
-- Se corre UNA sola vez en Supabase → SQL Editor → Run.
-- Va todo junto: si algo falla, no se guarda nada a medias.
-- No toca pedidos, pagos ni cuentas; eso viene en los siguientes pasos.
-- ============================================================
begin;

create table sucursales (
  id       text primary key,
  nombre   text not null,
  lema     text,
  telefono text check (telefono ~ '^[0-9]{10}$'),   -- 10 dígitos, para WhatsApp y llamadas
  orden    int not null default 0,
  activo   boolean not null default true
);

-- Un renglón por día que abre. Si un día no está, ese día cierra.
create table horarios (
  sucursal_id text not null references sucursales(id) on delete cascade,
  dia    int  not null check (dia between 0 and 6),   -- 0 = domingo … 6 = sábado
  abre   time not null,
  cierra time not null,
  primary key (sucursal_id, dia),
  check (cierra > abre)
);

-- Reglas generales de la tienda (siempre un solo renglón)
create table ajustes (
  id             int primary key default 1 check (id = 1),
  anticipo_horas int not null check (anticipo_horas >= 0),   -- para lo que es bajo pedido
  preparar_min   int not null check (preparar_min >= 0),     -- para lo que sale el mismo día
  foam_precio    numeric(10,2) not null check (foam_precio >= 0)
);

create table categorias (
  id          text primary key,
  nombre      text not null,
  descripcion text,
  orden       int not null default 0,
  activo      boolean not null default true
);

create table productos (
  id             text primary key default gen_random_uuid()::text,
  categoria_id   text not null references categorias(id),
  nombre         text not null,
  descripcion    text,
  foto           text,                              -- dirección de la foto; vacío = ícono azul
  foto_llena     boolean not null default false,    -- true = la foto llena todo el cuadro
  etiqueta       text,                              -- "Best seller", "De temporada"…
  destacado      boolean not null default false,    -- sale en el recuadro grande
  acepta_foam    boolean not null default false,
  pregunta       text,                              -- p. ej. "¿Qué sabor prefieres?"
  pregunta_ayuda text,
  orden          int not null default 0,
  activo         boolean not null default true      -- false = descontinuado
);

-- Rebanada / Entera, Caliente / Frío… cada una con su precio
create table presentaciones (
  id          bigint generated always as identity primary key,
  producto_id text not null references productos(id) on delete cascade,
  nombre      text not null,
  detalle     text,                                 -- p. ej. "355 ml"
  precio      numeric(10,2) not null check (precio >= 0),
  foto        text,                                 -- si es distinta a la del producto
  regla       text check (regla in ('pedido','finde')),  -- pedido = con anticipación; finde = además solo sábado o domingo
  es_frio     boolean not null default false,
  orden       int not null default 0,
  activo      boolean not null default true
);

-- Dónde se vende cada producto. disponible = false es AGOTADO en esa sucursal.
create table producto_sucursal (
  producto_id text not null references productos(id) on delete cascade,
  sucursal_id text not null references sucursales(id) on delete cascade,
  disponible  boolean not null default true,
  primary key (producto_id, sucursal_id)
);

create table anadidos (
  id     text primary key default gen_random_uuid()::text,
  nombre text not null,
  precio numeric(10,2) not null check (precio >= 0),
  orden  int not null default 0,
  activo boolean not null default true
);
create table producto_anadidos (
  producto_id text not null references productos(id) on delete cascade,
  anadido_id  text not null references anadidos(id) on delete cascade,
  primary key (producto_id, anadido_id)
);
create table foam_sabores (
  nombre text primary key,
  orden  int not null default 0,
  activo boolean not null default true
);

create index on productos (categoria_id);
create index on presentaciones (producto_id);
create index on producto_sucursal (sucursal_id);
create index on producto_anadidos (anadido_id);

-- ---------- Seguridad: cualquiera puede LEER el menú, nadie puede cambiarlo ----------
-- (los permisos para editar desde el panel llegan con el paso del panel)
do $$
declare t text;
begin
  foreach t in array array['sucursales','horarios','ajustes','categorias','productos','presentaciones','producto_sucursal','anadidos','producto_anadidos','foam_sabores'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to anon, authenticated', t);
    execute format('create policy "menu publico" on public.%I for select to anon, authenticated using (%s)', t,
      case when t in ('sucursales','categorias','productos','presentaciones','anadidos','foam_sabores') then 'activo' else 'true' end);
  end loop;
end $$;

-- ---------- Datos: lo mismo que hoy tiene el prototipo ----------
-- POR CONFIRMAR con Matilda: anticipación de 24 h, horario de Cibeles, precio del Tiramisú,
-- bebidas solo en Turquesa y teléfonos. Falta el menú de croissants.
insert into sucursales (id, nombre, lema, telefono, orden) values
  ('turquesa', 'Plaza Turquesa', 'Croissant Society', null, 1),
  ('villas', 'Plaza Villas', 'Sweet & Salty', null, 2),
  ('cibeles', 'Plaza Cibeles', 'Tartas Vascas', null, 3);

insert into horarios (sucursal_id, dia, abre, cierra) values
  ('turquesa', 0, '08:00', '14:00'),
  ('turquesa', 2, '08:00', '14:00'),
  ('turquesa', 3, '08:00', '14:00'),
  ('turquesa', 4, '08:00', '14:00'),
  ('turquesa', 5, '08:00', '14:00'),
  ('turquesa', 6, '08:00', '14:00'),
  ('villas', 0, '15:00', '21:30'),
  ('villas', 2, '15:00', '21:30'),
  ('villas', 3, '15:00', '21:30'),
  ('villas', 4, '15:00', '21:30'),
  ('villas', 5, '15:00', '21:30'),
  ('villas', 6, '15:00', '21:30'),
  ('cibeles', 0, '11:00', '21:00'),
  ('cibeles', 1, '11:00', '21:00'),
  ('cibeles', 2, '11:00', '21:00'),
  ('cibeles', 3, '11:00', '21:00'),
  ('cibeles', 4, '11:00', '21:00'),
  ('cibeles', 5, '11:00', '21:00'),
  ('cibeles', 6, '11:00', '21:00');

insert into ajustes (anticipo_horas, preparar_min, foam_precio) values
  (24, 30, 25);

insert into categorias (id, nombre, descripcion, orden) values
  ('tarta', 'Tarta vasca', 'Entera: 22 cm, 8 a 10 porciones, 1,200 g aprox.', 1),
  ('temporada', 'De temporada', 'Tartas especiales del mes.', 2),
  ('pedido', 'Bajo pedido', 'Se preparan con anticipación. Eliges el día al finalizar.', 3),
  ('matcha', 'Matcha bar', 'Matcha de Shizuoka, Japón.', 4),
  ('cafe', 'Café', null, 5),
  ('lattes', 'Lattes de sabores', null, 6),
  ('otras', 'Tisanas y leche', null, 7);

insert into anadidos (id, nombre, precio, orden) values
  ('almendra', 'Leche de almendra', 18, 1),
  ('avena', 'Leche de avena Oatly', 18, 2),
  ('jarabe', 'Jarabe', 19, 3),
  ('espresso', 'Espresso extra', 18, 4);

insert into foam_sabores (nombre, orden) values
  ('Frutos rojos', 1),
  ('Caramelo', 2),
  ('Plátano', 3),
  ('Vainilla', 4),
  ('Chocolate oscuro', 5);

insert into productos (id, categoria_id, nombre, descripcion, foto, foto_llena, etiqueta, destacado, acepta_foam, pregunta, pregunta_ayuda, orden) values
  ('mix', 'tarta', 'Tarta Vasca Mix', 'Nutella, Pistella, Frutos Rojos, Clásica, Lotus Biscoff y Tortuga: una rebanada de cada una.', 'fotos/mix.webp', false, null, true, false, null, null, 1),
  ('clasica', 'tarta', 'Clásica', null, 'fotos/e-clasica.webp', false, null, false, false, null, null, 2),
  ('nutella', 'tarta', 'Nutella & Kinder', null, 'fotos/nutella.webp', false, null, false, false, null, null, 3),
  ('frutos', 'tarta', 'Frutos Rojos', null, 'fotos/frutos.webp', false, null, false, false, null, null, 4),
  ('tortuga', 'tarta', 'Tortuga', null, null, false, null, false, false, null, null, 5),
  ('lotus', 'tarta', 'Lotus Biscoff', null, 'fotos/lotus.webp', false, null, false, false, null, null, 6),
  ('pistella', 'tarta', 'Pistella', null, 'fotos/pistella.webp', false, null, false, false, null, null, 7),
  ('dubai', 'tarta', 'Dubai', null, null, false, null, false, false, null, null, 8),
  ('cafeolla', 'temporada', 'Café de Olla', null, 'fotos/cafeolla.webp', false, null, false, false, null, null, 9),
  ('manzana', 'temporada', 'Manzana', null, null, false, null, false, false, null, null, 10),
  ('baileys', 'temporada', 'Baileys', null, 'fotos/baileys.webp', false, null, false, false, null, null, 11),
  ('fresas', 'temporada', 'Fresas con Crema', null, null, false, null, false, false, null, null, 12),
  ('chocolate', 'pedido', 'Tarta Chocolate Semiamargo', null, null, false, null, false, false, null, null, 13),
  ('cookies', 'pedido', 'Tarta Cookies & Cream Oreo', null, null, false, null, false, false, null, null, 14),
  ('brazo', 'pedido', 'Brazo Gitano', 'Bizcocho de vainilla, con nata, queso crema y frutos rojos.', 'fotos/brazo.webp', true, null, false, false, null, null, 15),
  ('carrot', 'pedido', 'Carrot Cake', 'Bizcocho de zanahoria especiado, con cremoso de Philadelphia.', 'fotos/carrot.webp', true, null, false, false, null, null, 16),
  ('tiramisu', 'pedido', 'Tiramisú', null, 'fotos/tiramisu.webp', true, null, false, false, null, null, 17),
  ('m-clasico', 'matcha', 'Matcha Clásico', null, 'fotos/matcha-f1.webp', false, null, false, true, null, null, 18),
  ('m-caramel', 'matcha', 'Matcha Caramel', null, 'fotos/matcha-f2.webp', false, 'Best seller', false, true, null, null, 19),
  ('m-vainilla', 'matcha', 'Matcha Vainilla', null, 'fotos/matcha-m3.webp', false, null, false, true, null, null, 20),
  ('m-spanish', 'matcha', 'Spanish Matcha', null, 'fotos/matcha-m4.webp', false, null, false, true, null, null, 21),
  ('m-cindy', 'matcha', 'Cindy Lu', null, 'fotos/matcha-t1.webp', false, 'De temporada', false, true, null, null, 22),
  ('m-grinch', 'matcha', 'Grinch Merry', null, 'fotos/matcha-t2.webp', false, 'De temporada', false, true, null, null, 23),
  ('m-ginger', 'matcha', 'Gingerbread', null, 'fotos/matcha-t3.webp', false, 'De temporada', false, true, null, null, 24),
  ('c-spanish', 'cafe', 'Spanish Latte', null, 'fotos/spanish.webp', false, 'Best seller', false, true, null, null, 25),
  ('c-banana', 'cafe', 'Salted Caramel Banana', null, 'fotos/banana.webp', false, 'Best seller', false, true, null, null, 26),
  ('c-espresso', 'cafe', 'Espresso doble', null, null, false, null, false, false, null, null, 27),
  ('c-americano', 'cafe', 'Americano', null, null, false, null, false, true, null, null, 28),
  ('c-flat', 'cafe', 'Flat White', null, null, false, null, false, false, null, null, 29),
  ('c-cappu', 'cafe', 'Cappuccino', null, null, false, null, false, false, null, null, 30),
  ('c-latte', 'cafe', 'Latte', null, null, false, null, false, true, null, null, 31),
  ('c-caramel', 'cafe', 'Caramel Latte', null, null, false, null, false, true, null, null, 32),
  ('l-taro', 'lattes', 'Taro', null, null, false, null, false, false, null, null, 33),
  ('l-moca', 'lattes', 'Moca (café)', null, null, false, null, false, true, null, null, 34),
  ('l-chai', 'lattes', 'Chai', null, null, false, null, false, false, null, null, 35),
  ('l-dirty', 'lattes', 'Dirty Chai', null, null, false, null, false, true, null, null, 36),
  ('o-tisana', 'otras', 'Tisana', null, null, false, null, false, false, '¿Qué sabor prefieres?', 'Los sabores cambian; te confirmamos el disponible', 37),
  ('o-leche', 'otras', 'Vaso de leche', null, null, false, null, false, false, null, null, 38);

insert into presentaciones (producto_id, nombre, detalle, precio, foto, regla, es_frio, orden) values
  ('mix', '6 rebanadas', null, 675, null, null, false, 1),
  ('clasica', 'Rebanada', null, 95, null, null, false, 1),
  ('clasica', 'Entera', null, 520, null, null, false, 2),
  ('nutella', 'Rebanada', null, 110, null, null, false, 1),
  ('nutella', 'Entera', null, 620, null, null, false, 2),
  ('frutos', 'Rebanada', null, 110, null, null, false, 1),
  ('frutos', 'Entera', null, 620, 'fotos/e-frutos.webp', null, false, 2),
  ('tortuga', 'Rebanada', null, 115, null, null, false, 1),
  ('tortuga', 'Entera', null, 630, null, null, false, 2),
  ('lotus', 'Rebanada', null, 110, null, null, false, 1),
  ('lotus', 'Entera', null, 640, null, null, false, 2),
  ('pistella', 'Rebanada', null, 120, null, null, false, 1),
  ('pistella', 'Entera', null, 670, null, null, false, 2),
  ('dubai', 'Rebanada', null, 125, null, null, false, 1),
  ('dubai', 'Entera', null, 670, null, null, false, 2),
  ('cafeolla', 'Rebanada', null, 115, null, null, false, 1),
  ('cafeolla', 'Entera', null, 620, null, null, false, 2),
  ('manzana', 'Rebanada', null, 125, null, null, false, 1),
  ('manzana', 'Entera', null, 670, null, null, false, 2),
  ('baileys', 'Rebanada', null, 125, null, null, false, 1),
  ('baileys', 'Entera', null, 670, 'fotos/e-baileys.webp', null, false, 2),
  ('fresas', 'Rebanada', null, 115, null, 'finde', false, 1),
  ('fresas', 'Entera', null, 630, null, null, false, 2),
  ('chocolate', 'Rebanada', null, 120, null, 'finde', false, 1),
  ('chocolate', 'Entera', null, 640, null, 'pedido', false, 2),
  ('cookies', 'Rebanada', null, 120, null, 'finde', false, 1),
  ('cookies', 'Entera', null, 630, null, 'pedido', false, 2),
  ('brazo', 'Pieza', null, 590, null, 'pedido', false, 1),
  ('carrot', 'Pieza', null, 520, null, 'pedido', false, 1),
  ('tiramisu', 'Pieza', null, 765, null, 'pedido', false, 1),
  ('m-clasico', 'Caliente', null, 80, 'fotos/matcha-m1.webp', null, false, 1),
  ('m-clasico', 'Frío', null, 90, 'fotos/matcha-f1.webp', null, true, 2),
  ('m-caramel', 'Caliente', null, 99, 'fotos/matcha-m2.webp', null, false, 1),
  ('m-caramel', 'Frío', null, 125, 'fotos/matcha-f2.webp', null, true, 2),
  ('m-vainilla', 'Caliente', null, 99, 'fotos/matcha-m3.webp', null, false, 1),
  ('m-spanish', 'Caliente', null, 108, 'fotos/matcha-m4.webp', null, false, 1),
  ('m-cindy', 'Frío', null, 125, null, null, true, 1),
  ('m-grinch', 'Frío', null, 125, null, null, true, 1),
  ('m-ginger', 'Frío', null, 125, null, null, true, 1),
  ('c-spanish', 'Frío', null, 105, null, null, true, 1),
  ('c-banana', 'Frío', null, 115, null, null, true, 1),
  ('c-espresso', 'Caliente', '30 ml', 42, null, null, false, 1),
  ('c-americano', 'Caliente', '300 ml', 50, null, null, false, 1),
  ('c-americano', 'Frío', null, 60, null, null, true, 2),
  ('c-flat', 'Caliente', '160 ml', 55, null, null, false, 1),
  ('c-cappu', 'Caliente', '300 ml', 72, null, null, false, 1),
  ('c-latte', 'Caliente', '355 ml', 72, null, null, false, 1),
  ('c-latte', 'Frío', '470 ml', 75, null, null, true, 2),
  ('c-caramel', 'Caliente', '355 ml', 85, null, null, false, 1),
  ('c-caramel', 'Frío', '470 ml', 95, null, null, true, 2),
  ('l-taro', 'Caliente', '355 ml', 80, null, null, false, 1),
  ('l-taro', 'Frío', '470 ml', 85, null, null, true, 2),
  ('l-moca', 'Caliente', '355 ml', 80, null, null, false, 1),
  ('l-moca', 'Frío', '470 ml', 85, null, null, true, 2),
  ('l-chai', 'Caliente', '355 ml', 80, null, null, false, 1),
  ('l-chai', 'Frío', '470 ml', 85, null, null, true, 2),
  ('l-dirty', 'Caliente', '355 ml', 92, null, null, false, 1),
  ('l-dirty', 'Frío', '470 ml', 98, null, null, true, 2),
  ('o-tisana', 'Caliente', '355 ml', 76, null, null, false, 1),
  ('o-tisana', 'Frío', '470 ml', 94, null, null, true, 2),
  ('o-leche', 'Mediano', '355 ml', 40, null, null, false, 1),
  ('o-leche', 'Grande', '470 ml', 45, null, null, false, 2);

insert into producto_sucursal (producto_id, sucursal_id) values
  ('mix', 'turquesa'),
  ('mix', 'villas'),
  ('mix', 'cibeles'),
  ('clasica', 'turquesa'),
  ('clasica', 'villas'),
  ('clasica', 'cibeles'),
  ('nutella', 'turquesa'),
  ('nutella', 'villas'),
  ('nutella', 'cibeles'),
  ('frutos', 'turquesa'),
  ('frutos', 'villas'),
  ('frutos', 'cibeles'),
  ('tortuga', 'turquesa'),
  ('tortuga', 'villas'),
  ('tortuga', 'cibeles'),
  ('lotus', 'turquesa'),
  ('lotus', 'villas'),
  ('lotus', 'cibeles'),
  ('pistella', 'turquesa'),
  ('pistella', 'villas'),
  ('pistella', 'cibeles'),
  ('dubai', 'turquesa'),
  ('dubai', 'villas'),
  ('dubai', 'cibeles'),
  ('cafeolla', 'turquesa'),
  ('cafeolla', 'villas'),
  ('cafeolla', 'cibeles'),
  ('manzana', 'turquesa'),
  ('manzana', 'villas'),
  ('manzana', 'cibeles'),
  ('baileys', 'turquesa'),
  ('baileys', 'villas'),
  ('baileys', 'cibeles'),
  ('fresas', 'turquesa'),
  ('fresas', 'villas'),
  ('fresas', 'cibeles'),
  ('chocolate', 'turquesa'),
  ('chocolate', 'villas'),
  ('chocolate', 'cibeles'),
  ('cookies', 'turquesa'),
  ('cookies', 'villas'),
  ('cookies', 'cibeles'),
  ('brazo', 'turquesa'),
  ('brazo', 'villas'),
  ('brazo', 'cibeles'),
  ('carrot', 'turquesa'),
  ('carrot', 'villas'),
  ('carrot', 'cibeles'),
  ('tiramisu', 'turquesa'),
  ('tiramisu', 'villas'),
  ('tiramisu', 'cibeles'),
  ('m-clasico', 'turquesa'),
  ('m-caramel', 'turquesa'),
  ('m-vainilla', 'turquesa'),
  ('m-spanish', 'turquesa'),
  ('m-cindy', 'turquesa'),
  ('m-grinch', 'turquesa'),
  ('m-ginger', 'turquesa'),
  ('c-spanish', 'turquesa'),
  ('c-banana', 'turquesa'),
  ('c-espresso', 'turquesa'),
  ('c-americano', 'turquesa'),
  ('c-flat', 'turquesa'),
  ('c-cappu', 'turquesa'),
  ('c-latte', 'turquesa'),
  ('c-caramel', 'turquesa'),
  ('l-taro', 'turquesa'),
  ('l-moca', 'turquesa'),
  ('l-chai', 'turquesa'),
  ('l-dirty', 'turquesa'),
  ('o-tisana', 'turquesa'),
  ('o-leche', 'turquesa');

insert into producto_anadidos (producto_id, anadido_id) values
  ('m-clasico', 'almendra'),
  ('m-clasico', 'avena'),
  ('m-clasico', 'jarabe'),
  ('m-clasico', 'espresso'),
  ('m-caramel', 'almendra'),
  ('m-caramel', 'avena'),
  ('m-caramel', 'jarabe'),
  ('m-caramel', 'espresso'),
  ('m-vainilla', 'almendra'),
  ('m-vainilla', 'avena'),
  ('m-vainilla', 'jarabe'),
  ('m-vainilla', 'espresso'),
  ('m-spanish', 'almendra'),
  ('m-spanish', 'avena'),
  ('m-spanish', 'jarabe'),
  ('m-spanish', 'espresso'),
  ('m-cindy', 'almendra'),
  ('m-cindy', 'avena'),
  ('m-cindy', 'jarabe'),
  ('m-cindy', 'espresso'),
  ('m-grinch', 'almendra'),
  ('m-grinch', 'avena'),
  ('m-grinch', 'jarabe'),
  ('m-grinch', 'espresso'),
  ('m-ginger', 'almendra'),
  ('m-ginger', 'avena'),
  ('m-ginger', 'jarabe'),
  ('m-ginger', 'espresso'),
  ('c-spanish', 'almendra'),
  ('c-spanish', 'avena'),
  ('c-spanish', 'jarabe'),
  ('c-spanish', 'espresso'),
  ('c-banana', 'almendra'),
  ('c-banana', 'avena'),
  ('c-banana', 'jarabe'),
  ('c-banana', 'espresso'),
  ('c-espresso', 'almendra'),
  ('c-espresso', 'avena'),
  ('c-espresso', 'jarabe'),
  ('c-espresso', 'espresso'),
  ('c-americano', 'almendra'),
  ('c-americano', 'avena'),
  ('c-americano', 'jarabe'),
  ('c-americano', 'espresso'),
  ('c-flat', 'almendra'),
  ('c-flat', 'avena'),
  ('c-flat', 'jarabe'),
  ('c-flat', 'espresso'),
  ('c-cappu', 'almendra'),
  ('c-cappu', 'avena'),
  ('c-cappu', 'jarabe'),
  ('c-cappu', 'espresso'),
  ('c-latte', 'almendra'),
  ('c-latte', 'avena'),
  ('c-latte', 'jarabe'),
  ('c-latte', 'espresso'),
  ('c-caramel', 'almendra'),
  ('c-caramel', 'avena'),
  ('c-caramel', 'jarabe'),
  ('c-caramel', 'espresso'),
  ('l-taro', 'almendra'),
  ('l-taro', 'avena'),
  ('l-taro', 'jarabe'),
  ('l-taro', 'espresso'),
  ('l-moca', 'almendra'),
  ('l-moca', 'avena'),
  ('l-moca', 'jarabe'),
  ('l-moca', 'espresso'),
  ('l-chai', 'almendra'),
  ('l-chai', 'avena'),
  ('l-chai', 'jarabe'),
  ('l-chai', 'espresso'),
  ('l-dirty', 'almendra'),
  ('l-dirty', 'avena'),
  ('l-dirty', 'jarabe'),
  ('l-dirty', 'espresso');

commit;

-- Al terminar debe salir: 3 sucursales, 38 productos y 62 presentaciones
select (select count(*) from sucursales) as sucursales,
       (select count(*) from productos) as productos,
       (select count(*) from presentaciones) as presentaciones;
