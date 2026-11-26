-- ============================================================================
-- OIM CR - Desk Booking | Restricción de escritorios por correo
-- Ejecutar en: Supabase Dashboard -> SQL Editor -> New query
-- Seguro de re-ejecutar.
--   D1   -> solo administradores, wrojas@iom.int, rjenkins@iom.int y samejia@iom.int
--   D7   -> solo administradores
--   RMU4 -> solo administradores y gpoulson@iom.int
-- La app muestra estos escritorios en rojo (ocupado, sin nombre) al resto de
-- usuarios. Los administradores pueden asignar cualquiera de ellos "en nombre
-- de" cualquier persona desde el panel.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Asegurar que los escritorios existan. Si ya existen (aunque tengan otra
--    capitalización), se normalizan y activan.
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

update public.desks
   set nombre = 'D1', activo = true
 where lower(trim(nombre)) = 'd1'
   and (nombre <> 'D1' or activo is distinct from true);

update public.desks
   set nombre = 'D7', activo = true
 where lower(trim(nombre)) = 'd7'
   and (nombre <> 'D7' or activo is distinct from true);

update public.desks
   set nombre = 'RMU4', activo = true
 where lower(trim(nombre)) = 'rmu4'
   and (nombre <> 'RMU4' or activo is distinct from true);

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
            exists (
                select 1
                from public.allowed_users au
                where lower(trim(au.email)) = lower(trim(p_email))
                  and au.rol = 'admin'
                  and au.activo = true
            )
        when 'rmu4' then
            lower(trim(p_email)) = 'gpoulson@iom.int'
            or exists (
                select 1
                from public.allowed_users au
                where lower(trim(au.email)) = lower(trim(p_email))
                  and au.rol = 'admin'
                  and au.activo = true
            )
        else true
    end;
$$;

revoke all on function public.desk_allows_email(uuid, text) from public;

-- ----------------------------------------------------------------------------
-- 3. Trigger: valida el correo del beneficiario cuando inserta un no-admin.
--    Los admins pueden reservar/asignar cualquier escritorio sin restricción.
-- ----------------------------------------------------------------------------
create or replace function public.enforce_desk_email_restriction()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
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
-- LISTO. D1/D7/RMU4 se omiten cuando reserva un admin; el resto se valida.
-- ============================================================================
