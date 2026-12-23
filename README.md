# Sistema de pedidos · Matilda (prototipo)

Prototipo de tienda en línea para Matilda, Tarta Vasca & Croissant, con tres sucursales: Plaza Turquesa, Plaza Villas y Plaza Cibeles.

**En pruebas.** El menú, los pedidos, los regalos y el seguimiento ya usan Supabase. Los pagos todavía no se cobran.

## Archivos

| Archivo | Qué es |
| --- | --- |
| `sitio/index.html` | La tienda: sucursal, menú, carrito, pago y seguimiento |
| `sitio/panel.html` | Panel de la sucursal: pedidos, qué preparar por día, menú con fotos y horarios. Pide correo y contraseña |
| `sitio/datos.js` | Conexión con Supabase: menú, horarios, pedidos, panel y fotos |
| `sitio/menu.js` | Copia de respaldo del menú, solo si Supabase no responde |
| `sql/` | La base de datos, paso por paso. Se corren en orden, una sola vez, en Supabase → SQL Editor |
| `extras/repartidor-3d.html` | Escena 3D con la que se hizo la animación del repartidor (no se publica) |
| `sitio/manifest.json`, `sitio/icono-*.png` | Nombre e ícono al agregar la página a la pantalla de inicio |
| `sitio/fotos/` | Logo y fotos recortadas del menú |

## Cómo verlo

Abre `sitio/index.html` en el navegador. En internet lo publica Cloudflare (Worker `matilda-prototipo`): cada cambio en `main` se publica solo, y `wrangler.jsonc` le dice que use la carpeta `sitio/`.

## Accesos al panel

1. La cuenta (correo y contraseña) se crea en Supabase → Authentication → Users → Add user.
2. El permiso está en la tabla `personal`: correo, nombre, rol (`dueno`, `gerente` o `personal`) y sucursal (vacía = todas).

Hacen falta las dos cosas. Una cuenta sin renglón en `personal` no puede ver ni cambiar nada.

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
