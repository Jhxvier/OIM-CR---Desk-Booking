-- ============================================================================
-- OIM CR - Desk Booking | Restricción del escritorio D1
-- Ejecutar en: Supabase Dashboard -> SQL Editor -> New query
-- Seguro de re-ejecutar.
--   D1 -> solo administradores, William (wrojas@iom.int),
--         Sandro (samejia@iom.int) y Rodolfo (rjenkins@iom.int).
-- A diferencia de D7/RMU4, la regla también aplica cuando un admin reserva
-- "en nombre de" alguien.
-- ============================================================================

-- 1. Asegurar que D1 exista (si ya existe con otra capitalización se respeta).
insert into public.desks (nombre, zona, pos_x, pos_y)
select 'D1', 'Área común', 100, 100
where not exists (
    select 1 from public.desks where lower(trim(nombre)) = 'd1'
);

-- Si ya existía con otra capitalización o desactivado, se normaliza y activa.
update public.desks
   set nombre = 'D1', activo = true
 where lower(trim(nombre)) = 'd1'
   and (nombre <> 'D1' or activo is distinct from true);

-- 2. Regla final de acceso por correo (D1, D7 y RMU4).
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

-- 3. Trigger: se omite para D7/RMU4 cuando inserta un admin; D1 se valida siempre.
create or replace function public.enforce_desk_email_restriction()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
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
-- LISTO. Verificación:
--   select id, nombre, activo from public.desks where lower(trim(nombre)) = 'd1';
--   select public.desk_allows_email(
--     (select id from public.desks where lower(trim(nombre)) = 'd1'),
--     'wrojas@iom.int'
--   ) as william,
--   public.desk_allows_email(
--     (select id from public.desks where lower(trim(nombre)) = 'd1'),
--     'otro@iom.int'
--   ) as otro;
-- ============================================================================
