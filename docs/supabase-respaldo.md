# Respaldo y pausa de Supabase

Proyecto **abdi-platform**, referencia `zmlslhftqjljhvetmbya`.
La landing sigue usando la misma URL y la misma anon key.

El plan gratuito pausa el proyecto cuando la base tiene poca actividad durante unos 7 días. Con el proyecto pausado, el CRM no abre y los formularios de la landing no guardan nada.

## Reanudar un proyecto pausado

Un flujo de GitHub no despierta un proyecto que ya está en pausa. Reanúdelo usted desde el panel.

1. Entre a [supabase.com/dashboard](https://supabase.com/dashboard).
2. Abra la organización y el proyecto **abdi-platform**.
3. Pulse **Resume project** y confirme.
4. Espere a que el panel lo marque activo antes de correr SQL o un volcado.

El panel permite reanudar hasta un año después de la pausa. Pasado ese plazo, Studio ya no restaura el proyecto: queda la opción de bajar el último respaldo lógico desde la vista general del proyecto. Conviene no dejarlo llegar ahí.

Supabase avisa por correo cerca de una semana antes de pausar, y otra vez cuando ya pausó. Esos correos van a la cuenta dueña del proyecto.

## Respaldo inmediato, una sola vez

Hágalo en cuanto el proyecto vuelva a estar activo, antes de seguir con el resto. Así queda una copia fuera de Supabase si la pausa se repite.

Necesita la [CLI de Supabase](https://supabase.com/docs/guides/cli) y Docker. La CLI corre `pg_dump` dentro de un contenedor.

En el proyecto, abra **Connect** y copie la cadena del **Session pooler**, puerto **5432**. No use el pooler de transacción (puerto 6543): `pg_dump` necesita una sesión. No use el host directo `db.zmlslhftqjljhvetmbya.supabase.co` si la máquina solo tiene IPv4. Ese host es IPv6, salvo que el proyecto tenga el complemento de IPv4.

La forma es esta. La región va en el host que le muestra el panel. Sustituya la clave. Si la clave tiene caracteres como `@` o `#`, codifíquela en la URL.

```text
postgresql://postgres.zmlslhftqjljhvetmbya:[CLAVE]@aws-0-[region].pooler.supabase.com:5432/postgres
```

Guarde la cadena en una variable de su terminal, fuera del repositorio:

```bash
export SUPABASE_DB_URL='postgresql://postgres.zmlslhftqjljhvetmbya:[CLAVE]@aws-0-[region].pooler.supabase.com:5432/postgres'
```

Volcado actual de la CLI. Son tres archivos: roles, esquema y datos.

```bash
supabase db dump --remote="$SUPABASE_DB_URL" -f roles.sql --role-only
supabase db dump --remote="$SUPABASE_DB_URL" -f schema.sql
supabase db dump --remote="$SUPABASE_DB_URL" -f data.sql --data-only --use-copy -x "storage.buckets_vectors" -x "storage.vector_indexes"
```

En la CLI v3 el mismo destino se llamaba `--db-url`. En la v4 ese flag ya no está. Si su instalación todavía es la v3:

```bash
supabase db dump --db-url "$SUPABASE_DB_URL" -f roles.sql --role-only
supabase db dump --db-url "$SUPABASE_DB_URL" -f schema.sql
supabase db dump --db-url "$SUPABASE_DB_URL" -f data.sql --data-only
```

Corra estos comandos fuera de la carpeta del repositorio, o dentro de `respaldo/`, que está en `.gitignore`. No haga commit de `roles.sql`, `schema.sql` ni `data.sql`. Llevan datos de personas: nombres, teléfonos y correos de `waitlist` y del CRM.

La CLI omite esquemas que gestiona Supabase (`auth`, `storage` y los de extensiones). Las dos tablas excluidas con `-x` son internas. Si entran en el volcado, restaurarlo falla con permiso denegado. Este respaldo cubre el esquema `public`. No es una copia byte a byte del clúster ni de los usuarios de Auth.

## Secreto SUPABASE_DB_URL

El flujo [`.github/workflows/supabase-backup.yml`](../.github/workflows/supabase-backup.yml) repite ese volcado cada domingo a las 09:00, hora de Costa Rica, y también cuando usted lo lanza a mano. Sube los tres archivos como artefacto de Actions y los conserva 30 días. No hace commit.

Cree el secreto en el repositorio de GitHub:

1. **Settings → Secrets and variables → Actions → New repository secret**.
2. Nombre: `SUPABASE_DB_URL`.
3. Valor: la misma cadena del Session pooler, puerto 5432.

Si el secreto no está, el flujo escribe un aviso en español y termina en verde. No intenta conectar.

El artefacto lo puede bajar quien tenga acceso a Actions en este repositorio. Trátelo como datos personales. El repositorio tiene que seguir privado.

## Aplicar keep-alive.sql

El archivo [`Resultado/CRM-docs/migraciones/keep-alive.sql`](../Resultado/CRM-docs/migraciones/keep-alive.sql) crea `public.keep_alive()` y la tabla `public.keep_alive_ping`. No se aplica al fusionar nada. Péguelo usted en el SQL Editor y ejecute el archivo completo, con el proyecto activo.

La función cuenta `waitlist` y actualiza una sola fila de control. Devuelve `{"ok": true}`. No devuelve el conteo ni filas de leads. `anon` puede ejecutarla. No puede leer ni escribir la tabla del ping: tiene RLS y ningún privilegio para ese rol.

El flujo [`.github/workflows/keep-alive.yml`](../.github/workflows/keep-alive.yml) corre todos los días a las 07:00, hora de Costa Rica, y cuando usted lo lanza a mano. Hace `POST /rest/v1/rpc/keep_alive` con la anon key. Si la función todavía no existe, la API responde 404 y el flujo consulta `page_views?select=id&limit=1` para que la petición igual llegue a la base. En ese caso el job queda en verde y deja un aviso: falta aplicar el SQL.

Si el DNS falla, si no hay respuesta (HTTP 000) o si la API responde 5xx o 540, el job falla con un mensaje en español. El 540 es la señal habitual de un proyecto pausado. Reanúdelo en el panel y lance el flujo otra vez.

La URL y la anon key salen de variables o secretos del repositorio. Si usted no configura nada, el flujo usa los valores públicos que ya están en la landing:

| Dónde | Nombre | Obligatorio |
|---|---|---|
| Variable | `SUPABASE_URL` | No. Respaldo: `https://zmlslhftqjljhvetmbya.supabase.co` |
| Variable o secreto | `SUPABASE_ANON_KEY` | No. Respaldo: la anon key pública de la landing |
| Secreto | `SUPABASE_DB_URL` | Sí, para el respaldo. El ping diario no lo usa |

El secreto gana sobre la variable si definió los dos para la anon key.

Después de pegar el SQL, lance a mano **Mantener Supabase despierta** en la pestaña Actions. Tiene que terminar en verde sin el aviso de que falta el archivo.

GitHub desactiva las tareas programadas si el repositorio pasa 60 días sin actividad. Avisa por correo antes de hacerlo. Un commit de vez en cuando las mantiene habilitadas.

## Comprobar que la landing vuelve a escribir

La landing no cambió. Sigue insertando en `page_views` al cargar, y en `waitlist` cuando alguien envía un formulario.

1. Abra [abdismart.com](https://abdismart.com/) y espere a que termine de cargar.
2. En el SQL Editor:

```sql
select id, created_at, path
from public.page_views
order by created_at desc
limit 5;
```

Una fila nueva, con `path` `/` y `created_at` de ahora, confirma que el insert anónimo volvió a funcionar.

3. Para `waitlist`, envíe el formulario de contacto con un dato que usted reconozca como prueba. Luego:

```sql
select id, created_at, nombre, negocio
from public.waitlist
order by created_at desc
limit 5;
```

4. Compruebe el ping:

```sql
select public.keep_alive();
select id, last_seen from public.keep_alive_ping;
```

`keep_alive()` debe devolver `{"ok": true}` y `last_seen` debe ser de ese momento.

## El plan gratuito no garantiza que siga despierta

El ping diario reduce el riesgo. No es una garantía. Supabase describe la actividad suficiente como unas cuantas consultas reales de usuario cada día, durante la semana, y puede pausar igual si esa actividad le parece baja.

Solo un plan de pago deja fuera la pausa por inactividad. **Pro cuesta desde USD 25 al mes.** Los proyectos de un plan de pago no se pausan por estar quietos. El precio y lo que incluye están en [supabase.com/pricing](https://supabase.com/pricing). El cómputo del proyecto se factura aparte de esa mensualidad cuando se sale del crédito incluido.

Fusionar el cambio de estos flujos no publica la landing ni el CRM, y no ejecuta el SQL.
