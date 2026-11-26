-- ============================================================================
-- OIM CR - Desk Booking | Feriados obligatorios diciembre 2026
-- Ejecutar en: Supabase Dashboard -> SQL Editor -> New query
-- Seguro de re-ejecutar.
--   Martes 01 de diciembre  -> Abolición del Ejército
--   Viernes 25 de diciembre -> Día de Navidad
-- Si ya existen, se corrigen a obligatorio para que queden bloqueados.
-- ============================================================================

insert into public.dias_especiales (fecha, tipo, descripcion, creado_por)
values
    ('2026-12-01', 'obligatorio', 'Abolición del Ejército', 'migracion'),
    ('2026-12-25', 'obligatorio', 'Día de Navidad', 'migracion')
on conflict (fecha) do update
set
    tipo = excluded.tipo,
    descripcion = excluded.descripcion;

-- ============================================================================
-- LISTO. Verificación:
--   select fecha, tipo, descripcion
--   from public.dias_especiales
--   where fecha in ('2026-12-01', '2026-12-25')
--   order by fecha;
-- ============================================================================
