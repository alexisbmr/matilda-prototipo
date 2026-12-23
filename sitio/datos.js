// Conexión con Supabase: de aquí sale el menú, las sucursales y los horarios.
// La URL y la llave "publishable" son públicas por diseño. NUNCA poner aquí una llave sb_secret_.
const SUPA_URL = 'https://cvxnlhlogobrjdjrqfim.supabase.co';
const SUPA_KEY = 'sb_publishable_M50bA8dCpDDcBu_Gt-WFLg_1d5ESQQ8';

async function leer(ruta, corte) {
  const r = await fetch(SUPA_URL + '/rest/v1/' + ruta, { headers: { apikey: SUPA_KEY }, signal: corte });
  if (!r.ok) throw new Error('Supabase respondió ' + r.status);
  return r.json();
}

// Llena las listas de menu.js con lo que hay en la base de datos.
// Si no hay conexión en 6 segundos, la tienda usa la copia de respaldo de menu.js.
async function cargarMenu() {
  const c = new AbortController(), reloj = setTimeout(() => c.abort(), 6000);
  try {
    const [suc, aj, cat, prod, ana, foam] = await Promise.all([
      leer('sucursales?select=id,nombre,lema,telefono,horarios(dia,abre,cierra)&order=orden', c.signal),
      leer('ajustes?select=*', c.signal),
      leer('categorias?select=id,nombre,descripcion&order=orden', c.signal),
      leer('productos?select=*,presentaciones(*),producto_sucursal(sucursal_id,disponible),producto_anadidos(anadido_id)&order=orden', c.signal),
      leer('anadidos?select=id,nombre,precio&order=orden', c.signal),
      leer('foam_sabores?select=nombre&order=orden', c.signal),
    ]);
    if (!suc.length || !prod.length || !aj.length) throw new Error('El menú llegó vacío');
    const cambia = (lista, nueva) => lista.splice(0, lista.length, ...nueva);
    const nuevos = prod.map(p => ({
      id: p.id, cat: p.categoria_id, n: p.nombre, d: p.descripcion, img: p.foto, foto: p.foto_llena, tag: p.etiqueta,
      destacado: p.destacado, foam: p.acepta_foam, pide: p.pregunta, ph: p.pregunta_ayuda,
      suc: p.producto_sucursal.map(x => x.sucursal_id),
      agotado: p.producto_sucursal.filter(x => !x.disponible).map(x => x.sucursal_id),
      add: ana.filter(a => p.producto_anadidos.some(x => x.anadido_id === a.id)).map(a => a.id),
      v: p.presentaciones.sort((a, b) => a.orden - b.orden || a.id - b.id)
        .map(v => ({ k: v.nombre, d: v.detalle, p: +v.precio, img: v.foto, regla: v.regla, frio: v.es_frio })),
    })).filter(p => p.v.length);
    cambia(PRODUCTOS, nuevos);
    cambia(CATEGORIAS, cat.map(x => ({ id: x.id, n: x.nombre, d: x.descripcion })));
    cambia(SUCURSALES, suc.map(s => ({ id: s.id, n: s.nombre, sub: s.lema, tel: s.telefono || '',
      h: Object.fromEntries(s.horarios.map(h => [h.dia, [h.abre.slice(0, 5), h.cierra.slice(0, 5)]])) })));
    for (const k in ANADIDOS) delete ANADIDOS[k];
    for (const a of ana) ANADIDOS[a.id] = { n: a.nombre, p: +a.precio };
    COLD_FOAM.p = +aj[0].foam_precio; cambia(COLD_FOAM.sabores, foam.map(x => x.nombre));
    ANTICIPO_HORAS = aj[0].anticipo_horas; PREPARAR_MIN = aj[0].preparar_min;
    return true;
  } catch (e) {
    console.warn('Menú de respaldo:', e.message);
    return false;
  } finally { clearTimeout(reloj); }
}
