-- ============================================================================
-- OIM CR - Desk Booking | Restricción de escritorios por correo
-- Ejecutar en: Supabase Dashboard -> SQL Editor -> New query
-- Seguro de re-ejecutar.
--   D7   -> reserva propia solo de acalvo@iom.int y jleiba@iom.int
--   rmu4 -> reserva propia solo de acalvo@iom.int, jleiba@iom.int y gpoulson@iom.int
-- La app muestra estos escritorios en rojo (ocupado, sin nombre) al resto de
-- usuarios. Este trigger evita que se puedan reservar insertando directamente.
-- Los administradores pueden reservarlos "en nombre de" cualquier persona,
-- porque la sesión que inserta es la del admin.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Asegurar que los escritorios existan. Si ya existen (aunque tengan otra
--    capitalización), se dejan intactos.
-- ----------------------------------------------------------------------------
insert into public.desks (nombre, zona, pos_x, pos_y)
select 'D7', 'Área común', 700, 100
where not exists (
    select 1 from public.desks where lower(trim(nombre)) = 'd7'
);

insert into public.desks (nombre, zona, pos_x, pos_y)
select 'rmu4', 'Sala RMU', 450, 640
where not exists (
    select 1 from public.desks where lower(trim(nombre)) = 'rmu4'
);

-- ----------------------------------------------------------------------------
-- 2. Regla de acceso por correo (comparación sin mayúsculas ni espacios).
-- ----------------------------------------------------------------------------
create or replace function public.desk_allows_email(p_desk_id uuid, p_email text)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
    select case lower(trim((
        select d.nombre
        from public.desks d
        where d.id = p_desk_id
    )))
        when 'd7' then
            lower(trim(p_email)) in ('acalvo@iom.int', 'jleiba@iom.int')
        when 'rmu4' then
            lower(trim(p_email)) in ('acalvo@iom.int', 'jleiba@iom.int', 'gpoulson@iom.int')
        else true
    end;
$$;

revoke all on function public.desk_allows_email(uuid, text) from public;

-- ----------------------------------------------------------------------------
-- 3. Trigger: valida las reservas propias por user_email. Si la inserción
--    viene de un admin, se permite cualquier beneficiario.
-- ----------------------------------------------------------------------------
create or replace function public.enforce_desk_email_restriction()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    -- Un admin reserva desde el panel "en nombre de" alguien; esa reserva
    -- representa una disposición del espacio, no una reserva propia.
    if public.is_admin() then
        return NEW;
    end if;

    if not public.desk_allows_email(NEW.desk_id, NEW.user_email) then
        raise exception 'Este escritorio no está disponible para este correo.'
            using errcode = '23514';
    end if;
    return NEW;
end;
$$;

revoke all on function public.enforce_desk_email_restriction() from public;
grant execute on function public.enforce_desk_email_restriction() to authenticated;

drop trigger if exists enforce_desk_email_restriction on public.reservas;
create trigger enforce_desk_email_restriction
  before insert on public.reservas
  for each row execute function public.enforce_desk_email_restriction();

-- ============================================================================
-- LISTO. D7 y rmu4 quedan bloqueados en BD para cualquier otro correo,
-- salvo cuando la reserva la crea un admin desde el panel.
-- ============================================================================
