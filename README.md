# Sistema de pedidos · Matilda (prototipo)

Prototipo de tienda en línea para Matilda, Tarta Vasca & Croissant, con tres sucursales: Plaza Turquesa, Plaza Villas y Plaza Cibeles.

**Por ahora solo es el front end.** No cobra, no envía pedidos y no usa base de datos: el pago y el seguimiento son simulados.

## Archivos

| Archivo | Qué es |
| --- | --- |
| `sitio/index.html` | La tienda: sucursal, menú, carrito, pago y seguimiento |
| `sitio/menu.js` | Productos, precios, horarios y anticipación. **Los cambios de menú se hacen aquí** |
| `extras/repartidor-3d.html` | Escena 3D con la que se hizo la animación del repartidor (no se publica) |
| `sitio/manifest.json`, `sitio/icono-*.png` | Nombre e ícono al agregar la página a la pantalla de inicio |
| `sitio/fotos/` | Logo y fotos recortadas del menú |

## Cómo verlo

Abre `sitio/index.html` en el navegador. En internet lo publica Cloudflare (Worker `matilda-prototipo`): cada cambio en `main` se publica solo, y `wrangler.jsonc` le dice que use la carpeta `sitio/`.

## Por confirmar con Matilda

- Anticipación de los productos bajo pedido (se puso 24 horas)
- Precio del Tiramisú (se puso $765, leído de una foto chica)
- Horario de Plaza Cibeles (se puso 11:00 am a 9:00 pm)
- Si las bebidas se venden también en Villas y Cibeles (hoy solo salen en Turquesa)
- Si entregan a domicilio y cuánto cuesta el envío
- Que la foto usada en Café de Olla sea la correcta

## Falta

- Teléfono de cada sucursal (campo `tel` en `menu.js`), para WhatsApp y llamadas
- Menú de croissants
- Fotos de Tortuga, Dubai, Manzana, Fresas con Crema, Chocolate Semiamargo y Cookies & Cream
- Fotos en mejor calidad de Brazo Gitano, Carrot Cake y Tiramisú
- Siguientes fases: base de datos en Supabase, panel de la sucursal y pagos con Stripe

## Importante

Ninguna llave secreta va en este repositorio.
