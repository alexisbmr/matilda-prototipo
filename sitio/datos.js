// Conexión con Supabase: menú, horarios, pedidos, panel y fotos.
// La URL y la llave "publishable" son públicas por diseño. NUNCA poner aquí una llave sb_secret_.
const SUPA_URL = 'https://cvxnlhlogobrjdjrqfim.supabase.co';
const SUPA_KEY = 'sb_publishable_M50bA8dCpDDcBu_Gt-WFLg_1d5ESQQ8';

let CONECTADO = false;   // true cuando el menú llegó de la base de datos
let LLAVE_PANEL = null;  // la sesión de quien entró al panel (solo en panel.html)

// Pide algo a Supabase. Si algo sale mal, lanza un error con un mensaje que se le puede mostrar a la persona.
async function supa(ruta, { cuerpo, metodo, tipo = 'application/json', corte } = {}) {
  let r;
  try {
    r = await fetch(SUPA_URL + ruta, {
      method: metodo || (cuerpo === undefined ? 'GET' : 'POST'), signal: corte,
      headers: { apikey: SUPA_KEY, ...(LLAVE_PANEL && { Authorization: 'Bearer ' + LLAVE_PANEL }), ...(cuerpo !== undefined && { 'Content-Type': tipo }) },
      body: cuerpo === undefined ? undefined : tipo === 'application/json' ? JSON.stringify(cuerpo) : cuerpo,
    });
  } catch (e) { throw Object.assign(new Error('No hay conexión. Revisa tu internet e intenta otra vez.'), { red: true }); }
  const t = await r.text(); let d = null;
  try { d = t ? JSON.parse(t) : null; } catch (e) {}
  if (!r.ok) throw Object.assign(new Error(d?.message || d?.msg || d?.error_description || 'Algo salió mal (' + r.status + '). Intenta otra vez.'), { estado: r.status });
  return d;
}
const leerTabla = (ruta, corte) => supa('/rest/v1/' + ruta, { corte });
const pideFn = (nombre, datos = {}) => supa('/rest/v1/rpc/' + nombre, { cuerpo: datos });

// Llena las listas de menu.js con lo que hay en la base de datos.
// Si no hay conexión en 6 segundos, la página usa la copia de respaldo de menu.js.
async function cargarMenu() {
  const c = new AbortController(), reloj = setTimeout(() => c.abort(), 6000);
  try {
    const [suc, aj, cat, prod, ana, foam] = await Promise.all([
      leerTabla('sucursales?select=id,nombre,lema,telefono,pausada,horarios(dia,abre,cierra),dias_cerrados(fecha)&order=orden', c.signal),
      leerTabla('ajustes?select=*', c.signal),
      leerTabla('categorias?select=id,nombre,descripcion&order=orden', c.signal),
      leerTabla('productos?select=*,presentaciones(*),producto_sucursal(sucursal_id,disponible),producto_anadidos(anadido_id)&order=orden', c.signal),
      leerTabla('anadidos?select=id,nombre,precio&order=orden', c.signal),
      leerTabla('foam_sabores?select=nombre&order=orden', c.signal),
    ]);
    if (!suc.length || !prod.length || !aj.length) throw new Error('El menú llegó vacío');
    const cambia = (lista, nueva) => lista.splice(0, lista.length, ...nueva);
    const nuevos = prod.map(p => ({
      id: p.id, cat: p.categoria_id, n: p.nombre, d: p.descripcion, img: p.foto, foto: p.foto_llena, tag: p.etiqueta,
      destacado: p.destacado, foam: p.acepta_foam, pide: p.pregunta, ph: p.pregunta_ayuda, activo: p.activo,
      suc: p.producto_sucursal.map(x => x.sucursal_id),
      agotado: p.producto_sucursal.filter(x => !x.disponible).map(x => x.sucursal_id),
      add: ana.filter(a => p.producto_anadidos.some(x => x.anadido_id === a.id)).map(a => a.id),
      v: p.presentaciones.sort((a, b) => a.orden - b.orden || a.id - b.id)
        .map(v => ({ id: v.id, k: v.nombre, d: v.detalle, p: +v.precio, img: v.foto, regla: v.regla, frio: v.es_frio })),
    })).filter(p => p.v.length);
    const tiendas = suc.map(s => ({ id: s.id, n: s.nombre, sub: s.lema, tel: s.telefono || '', pausa: s.pausada, cer: s.dias_cerrados.map(x => x.fecha).sort(),
      h: Object.fromEntries(s.horarios.map(h => [h.dia, [h.abre.slice(0, 5), h.cierra.slice(0, 5)]])) }));
    cambia(PRODUCTOS, nuevos); cambia(SUCURSALES, tiendas);
    cambia(CATEGORIAS, cat.map(x => ({ id: x.id, n: x.nombre, d: x.descripcion })));
    for (const k in ANADIDOS) delete ANADIDOS[k];
    for (const a of ana) ANADIDOS[a.id] = { n: a.nombre, p: +a.precio };
    COLD_FOAM.p = +aj[0].foam_precio; cambia(COLD_FOAM.sabores, foam.map(x => x.nombre));
    ANTICIPO_HORAS = aj[0].anticipo_horas; PREPARAR_MIN = aj[0].preparar_min;
    return CONECTADO = true;
  } catch (e) {
    console.warn('Menú de respaldo:', e.message);
    return false;
  } finally { clearTimeout(reloj); }
}

// ---------- Avisos al instante ----------
// Una conexión abierta por la que Supabase avisa "algo cambió". Si falla, se reintenta sola,
// y mientras tanto las páginas preguntan cada pocos segundos.
let SB = null, cargaSB = null;
const libSB = () => cargaSB ??= new Promise((ok, no) => {
  const s = document.createElement('script');
  s.src = 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.120.0/dist/umd/supabase.js';
  s.integrity = 'sha384-52qrr4g2otI6DO3GY9aVkrMvpcIQmZsUFXzMF3SqV/x7cWDxfdXmNBaNj1lio1MV'; s.crossOrigin = 'anonymous';
  s.onload = () => ok(SB = window.supabase.createClient(SUPA_URL, SUPA_KEY, { auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false } }));
  s.onerror = () => { cargaSB = null; s.remove(); no(new Error('sin librería')); };
  document.head.append(s);
});
// nombre del canal, qué escuchar en él, y a quién avisarle si está conectado. Regresa cómo dejar de escuchar.
function escuchar(nombre, arma, estado) {
  let canal = null, fin = false, reloj = 0;
  const conecta = async () => {
    if (fin) return;
    try {
      const c = await libSB();
      if (LLAVE_PANEL) await c.realtime.setAuth(LLAVE_PANEL);
      if (fin) return;
      const este = canal = arma(c.channel(nombre));
      este.subscribe(st => {
        if (fin || este !== canal) return;
        if (st === 'SUBSCRIBED') return estado(true);
        canal = null; estado(false); c.removeChannel(este);
        clearTimeout(reloj); reloj = setTimeout(conecta, 5000);
      });
    } catch (e) { estado(false); reloj = setTimeout(conecta, 15000); }
  };
  conecta();
  return () => { fin = true; clearTimeout(reloj); const c = canal; canal = null; if (c) SB.removeChannel(c); };
}
const alCambiar = (canal, tabla, f) => canal.on('postgres_changes', { event: '*', schema: 'public', table: tabla }, f);
