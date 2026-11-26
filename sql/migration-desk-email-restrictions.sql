-- ============================================================================
-- OIM CR - Desk Booking | Restricción de escritorios por correo
-- Ejecutar en: Supabase Dashboard -> SQL Editor -> New query
-- Seguro de re-ejecutar.
--   D1   -> solo administradores, wrojas@iom.int, rjenkins@iom.int y samejia@iom.int
--           (también aplica cuando un admin reserva "en nombre de")
--   D7   -> reserva propia solo de acalvo@iom.int y jleiba@iom.int
--   RMU4 -> reserva propia solo de acalvo@iom.int, jleiba@iom.int y gpoulson@iom.int
-- La app muestra estos escritorios en rojo (ocupado, sin nombre) al resto de
-- usuarios. Este trigger evita que se puedan reservar insertando directamente.
-- En D7/RMU4 los administradores pueden reservar "en nombre de" cualquier
-- persona; en D1 no, porque es un puesto asignado a personas específicas.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Asegurar que los escritorios existan. Si ya existen (aunque tengan otra
--    capitalización), se dejan intactos.
-- ----------------------------------------------------------------------------
insert into public.desks (nombre, zona, pos_x, pos_y)
select 'D1', 'Área común', 100, 100
where not exists (
    select 1 from public.desks where lower(trim(nombre)) = 'd1'
);

insert into public.desks (nombre, zona, pos_x, pos_y)
select 'D7', 'Área común', 700, 100
where not exists (
    select 1 from public.desks where lower(trim(nombre)) = 'd7'
);

insert into public.desks (nombre, zona, pos_x, pos_y)
select 'RMU4', 'Sala RMU', 450, 640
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
        when 'd1' then
            lower(trim(p_email)) in ('wrojas@iom.int', 'rjenkins@iom.int', 'samejia@iom.int')
            or exists (
                select 1
                from public.allowed_users au
                where lower(trim(au.email)) = lower(trim(p_email))
                  and au.rol = 'admin'
                  and au.activo = true
            )
        when 'd7' then
            lower(trim(p_email)) in ('acalvo@iom.int', 'jleiba@iom.int')
        when 'rmu4' then
            lower(trim(p_email)) in ('acalvo@iom.int', 'jleiba@iom.int', 'gpoulson@iom.int')
        else true
    end;
$$;

revoke all on function public.desk_allows_email(uuid, text) from public;

-- ----------------------------------------------------------------------------
-- 3. Trigger: valida la reserva por user_email. Si la inserción viene de un
--    admin, se omite la restricción salvo en D1, donde el beneficiario también
--    debe estar autorizado.
-- ----------------------------------------------------------------------------
create or replace function public.enforce_desk_email_restriction()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    -- En D7/RMU4 un admin puede disponer del espacio a nombre de cualquiera.
    -- En D1 NO: la regla también aplica al beneficiario de la reserva.
    if public.is_admin()
       and coalesce(lower(trim((
           select d.nombre
           from public.desks d
           where d.id = NEW.desk_id
       ))), '') <> 'd1'
    then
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
-- LISTO. D7/RMU4 se omiten cuando reserva un admin; D1 valida siempre.
-- ============================================================================
