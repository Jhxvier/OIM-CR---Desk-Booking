-- ============================================================================
-- OIM CR - Desk Booking | Mostrar RMU4 en mayúsculas
-- Ejecutar en: Supabase Dashboard -> SQL Editor -> New query
-- Seguro de re-ejecutar.
-- Renombra el escritorio "rmu4" a "RMU4" conservando su id, por lo que
-- las reservas existentes no se pierden.
-- ============================================================================

do $$
begin
    -- Si ya existe "RMU4", no hacemos nada para no duplicar ni tocar reservas.
    if exists (
        select 1
        from public.desks
        where lower(trim(nombre)) = 'rmu4'
          and nombre <> 'RMU4'
    ) and not exists (
        select 1
        from public.desks
        where nombre = 'RMU4'
    ) then
        update public.desks
           set nombre = 'RMU4'
         where lower(trim(nombre)) = 'rmu4'
           and nombre <> 'RMU4';
    end if;
end $$;

-- ============================================================================
-- LISTO. El nombre visible del puesto queda "RMU4", igual que los demás.
-- ============================================================================
