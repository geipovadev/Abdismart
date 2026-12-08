-- Migración: ping diario para que el plan gratuito no pause el proyecto.
-- Proyecto: abdi-platform (zmlslhftqjljhvetmbya)
--
-- NO se aplica sola. Péguela completa en el SQL Editor del proyecto, con el
-- proyecto ya reanudado. El flujo de GitHub no la ejecuta.
--
-- En octubre de 2026 el proyecto se pausó. El ping de entonces leía la API
-- dos veces por semana. Esta función hace una consulta real:
--   1. count(*) sobre public.waitlist
--   2. reescribe la única fila de public.keep_alive_ping
--
-- El conteo no se devuelve. anon no debe poder ver cuántos leads hay.
-- Es security definer porque anon no tiene SELECT sobre waitlist (RLS).
-- No lleva auth.uid(): la llama el rol anon del ping, no recibe parámetros
-- y solo devuelve {"ok": true}. search_path queda fijo.
--
-- La tabla del ping tiene RLS y ningún privilegio para anon, authenticated
-- ni service_role. Desde el 30/10/2026 las tablas nuevas del esquema public
-- tampoco se exponen solas: el GRANT de la función va explícito.
--
-- Ejecutar como postgres, que es el rol del SQL Editor.

create table if not exists public.keep_alive_ping (
  id smallint primary key,
  last_seen timestamptz not null default now(),
  constraint keep_alive_ping_una_fila check (id = 1)
);

comment on table public.keep_alive_ping is
  'Una sola fila. La reescribe public.keep_alive() para que el proyecto registre actividad. No guarda leads.';

alter table public.keep_alive_ping enable row level security;

revoke all on table public.keep_alive_ping from public, anon, authenticated, service_role;

create or replace function public.keep_alive()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  total bigint;
begin
  -- Lectura real de waitlist. El número no sale de la función.
  select count(*) into total from public.waitlist;

  insert into public.keep_alive_ping (id, last_seen)
  select 1, now()
  from (select total as total) as conteo
  where conteo.total >= 0
  on conflict (id) do update
    set last_seen = excluded.last_seen;

  return jsonb_build_object('ok', true);
end;
$$;

comment on function public.keep_alive() is
  'Ping diario del plan gratuito. Cuenta waitlist, actualiza keep_alive_ping y devuelve solo {"ok": true}.';

revoke all on function public.keep_alive() from public, anon, authenticated;
grant execute on function public.keep_alive() to anon;

alter function public.keep_alive() owner to postgres;

notify pgrst, 'reload schema';

-- Comprobación, después de aplicar:
--   select public.keep_alive();
--   select id, last_seen from public.keep_alive_ping;
