// MENÚ DE MATILDA · prototipo
// COPIA DE RESPALDO: el menú real se lee de Supabase (ver datos.js).
// Esto solo se usa si la base de datos no responde.
//
// Producto: id, cat (categoría), n (nombre), d (descripción), img (foto), tag (etiqueta)
//   v = presentaciones: k (nombre), p (precio), img (foto propia)
//       regla: 'pedido' = con anticipación · 'finde' = con anticipación y solo sábado o domingo
//       frio: true = se le puede poner cold foam
//   suc = sucursales donde se vende (si no está, se vende en todas)
//   add = añadidos permitidos · foam = acepta cold foam · pide = pregunta de texto

const SITIO = 'https://matilda-prototipo.pizzas.workers.dev/';   // dirección pública, para el link de los regalos
let ANTICIPO_HORAS = 24;   // SUPUESTO: falta que Matilda confirme la anticipación
let PREPARAR_MIN = 30;     // SUPUESTO: tiempo mínimo para lo que sale el mismo día

// dias: 0 = domingo … 6 = sábado · tel: 10 dígitos, para WhatsApp y llamadas (POR AGREGAR)
const SUCURSALES = [
  { id: 'turquesa', n: 'Plaza Turquesa', sub: 'Croissant Society', dias: [0,2,3,4,5,6], txt: 'Martes a domingo', abre: '08:00', cierra: '14:00', tel: '' },
  { id: 'villas',   n: 'Plaza Villas',   sub: 'Sweet & Salty',     dias: [0,2,3,4,5,6], txt: 'Martes a domingo', abre: '15:00', cierra: '21:30', tel: '' },
  { id: 'cibeles',  n: 'Plaza Cibeles',  sub: 'Tartas Vascas',     dias: [0,1,2,3,4,5,6], txt: 'Lunes a domingo', abre: '11:00', cierra: '21:00', tel: '' },
];

const CATEGORIAS = [
  { id: 'tarta',     n: 'Tarta vasca',        d: 'Entera: 22 cm, 8 a 10 porciones, 1,200 g aprox.' },
  { id: 'temporada', n: 'De temporada',       d: 'Tartas especiales del mes.' },
  { id: 'pedido',    n: 'Bajo pedido',        d: 'Se preparan con anticipación. Eliges el día al finalizar.' },
  { id: 'matcha',    n: 'Matcha bar',         d: 'Matcha de Shizuoka, Japón.' },
  { id: 'cafe',      n: 'Café',               d: '' },
  { id: 'lattes',    n: 'Lattes de sabores',  d: '' },
  { id: 'otras',     n: 'Tisanas y leche',    d: '' },
];

const ANADIDOS = {
  almendra: { n: 'Leche de almendra', p: 18 },
  avena:    { n: 'Leche de avena Oatly', p: 18 },
  jarabe:   { n: 'Jarabe', p: 19 },
  espresso: { n: 'Espresso extra', p: 18 },
};
const COLD_FOAM = { p: 25, sabores: ['Frutos rojos', 'Caramelo', 'Plátano', 'Vainilla', 'Chocolate oscuro'] };

const T = ['turquesa'];                                   // las bebidas vienen en el menú de Plaza Turquesa
const LECHE = ['almendra', 'avena', 'jarabe', 'espresso'];
const tarta = (id, n, reb, ent, img, x = {}) => ({ id, cat: 'tarta', n, img, v: [{ k: 'Rebanada', p: reb }, { k: 'Entera', p: ent }], ...x });
const bebida = (id, cat, n, cal, frio, x = {}) => ({ id, cat, n, suc: T, add: LECHE, v: [
  cal && { k: 'Caliente', d: cal[1], p: cal[0], img: cal[2] }, frio && { k: 'Frío', d: frio[1], p: frio[0], img: frio[2], frio: true } ].filter(Boolean), ...x });

const PRODUCTOS = [
  // Tarta vasca
  { id: 'mix', cat: 'tarta', n: 'Tarta Vasca Mix', destacado: true, img: 'mix', d: 'Nutella, Pistella, Frutos Rojos, Clásica, Lotus Biscoff y Tortuga: una rebanada de cada una.', v: [{ k: '6 rebanadas', p: 675 }] },
  { ...tarta('clasica', 'Clásica', 95, 520, 'e-clasica') },
  tarta('nutella', 'Nutella & Kinder', 110, 620, 'nutella'),
  { id: 'frutos', cat: 'tarta', n: 'Frutos Rojos', img: 'frutos', v: [{ k: 'Rebanada', p: 110 }, { k: 'Entera', p: 620, img: 'e-frutos' }] },
  tarta('tortuga', 'Tortuga', 115, 630),
  tarta('lotus', 'Lotus Biscoff', 110, 640, 'lotus'),
  tarta('pistella', 'Pistella', 120, 670, 'pistella'),
  tarta('dubai', 'Dubai', 125, 670),
  // De temporada
  tarta('cafeolla', 'Café de Olla', 115, 620, 'cafeolla', { cat: 'temporada' }),
  tarta('manzana', 'Manzana', 125, 670, null, { cat: 'temporada' }),
  { id: 'baileys', cat: 'temporada', n: 'Baileys', img: 'baileys', v: [{ k: 'Rebanada', p: 125 }, { k: 'Entera', p: 670, img: 'e-baileys' }] },
  { id: 'fresas', cat: 'temporada', n: 'Fresas con Crema', v: [{ k: 'Rebanada', p: 115, regla: 'finde' }, { k: 'Entera', p: 630 }] },
  // Bajo pedido
  { id: 'chocolate', cat: 'pedido', n: 'Tarta Chocolate Semiamargo', v: [{ k: 'Rebanada', p: 120, regla: 'finde' }, { k: 'Entera', p: 640, regla: 'pedido' }] },
  { id: 'cookies', cat: 'pedido', n: 'Tarta Cookies & Cream Oreo', v: [{ k: 'Rebanada', p: 120, regla: 'finde' }, { k: 'Entera', p: 630, regla: 'pedido' }] },
  { id: 'brazo', cat: 'pedido', n: 'Brazo Gitano', img: 'brazo', foto: true, d: 'Bizcocho de vainilla, con nata, queso crema y frutos rojos.', v: [{ k: 'Pieza', p: 590, regla: 'pedido' }] },
  { id: 'carrot', cat: 'pedido', n: 'Carrot Cake', img: 'carrot', foto: true, d: 'Bizcocho de zanahoria especiado, con cremoso de Philadelphia.', v: [{ k: 'Pieza', p: 520, regla: 'pedido' }] },
  { id: 'tiramisu', cat: 'pedido', n: 'Tiramisú', img: 'tiramisu', foto: true, v: [{ k: 'Pieza', p: 765, regla: 'pedido' }] },  // POR CONFIRMAR: el precio se leyó de una foto muy chica
  // Matcha
  bebida('m-clasico', 'matcha', 'Matcha Clásico', [80, '', 'matcha-m1'], [90, '', 'matcha-f1'], { img: 'matcha-f1', foam: true }),
  bebida('m-caramel', 'matcha', 'Matcha Caramel', [99, '', 'matcha-m2'], [125, '', 'matcha-f2'], { img: 'matcha-f2', foam: true, tag: 'Best seller' }),
  bebida('m-vainilla', 'matcha', 'Matcha Vainilla', [99, '', 'matcha-m3'], null, { img: 'matcha-m3', foam: true }),
  bebida('m-spanish', 'matcha', 'Spanish Matcha', [108, '', 'matcha-m4'], null, { img: 'matcha-m4', foam: true }),
  bebida('m-cindy', 'matcha', 'Cindy Lu', null, [125], { img: 'matcha-t1', foam: true, tag: 'De temporada' }),
  bebida('m-grinch', 'matcha', 'Grinch Merry', null, [125], { img: 'matcha-t2', foam: true, tag: 'De temporada' }),
  bebida('m-ginger', 'matcha', 'Gingerbread', null, [125], { img: 'matcha-t3', foam: true, tag: 'De temporada' }),
  // Café
  bebida('c-spanish', 'cafe', 'Spanish Latte', null, [105], { img: 'spanish', foam: true, tag: 'Best seller' }),
  bebida('c-banana', 'cafe', 'Salted Caramel Banana', null, [115], { img: 'banana', foam: true, tag: 'Best seller' }),
  bebida('c-espresso', 'cafe', 'Espresso doble', [42, '30 ml'], null),
  bebida('c-americano', 'cafe', 'Americano', [50, '300 ml'], [60, ''], { foam: true }),
  bebida('c-flat', 'cafe', 'Flat White', [55, '160 ml'], null),
  bebida('c-cappu', 'cafe', 'Cappuccino', [72, '300 ml'], null),
  bebida('c-latte', 'cafe', 'Latte', [72, '355 ml'], [75, '470 ml'], { foam: true }),
  bebida('c-caramel', 'cafe', 'Caramel Latte', [85, '355 ml'], [95, '470 ml'], { foam: true }),
  // Lattes de sabores
  bebida('l-taro', 'lattes', 'Taro', [80, '355 ml'], [85, '470 ml']),
  bebida('l-moca', 'lattes', 'Moca (café)', [80, '355 ml'], [85, '470 ml'], { foam: true }),
  bebida('l-chai', 'lattes', 'Chai', [80, '355 ml'], [85, '470 ml']),
  bebida('l-dirty', 'lattes', 'Dirty Chai', [92, '355 ml'], [98, '470 ml'], { foam: true }),
  // Tisanas y leche
  bebida('o-tisana', 'otras', 'Tisana', [76, '355 ml'], [94, '470 ml'], { add: [], pide: '¿Qué sabor prefieres?', ph: 'Los sabores cambian; te confirmamos el disponible' }),
  { id: 'o-leche', cat: 'otras', n: 'Vaso de leche', suc: T, add: [], v: [{ k: 'Mediano', d: '355 ml', p: 40 }, { k: 'Grande', d: '470 ml', p: 45 }] },
];
