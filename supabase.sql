-- =====================================================================
--  Twenty Six Seven · Nochevieja 2026-2027 · lista de borrachos
--  Supabase → SQL Editor → pegar TODO → Run.
--  Se puede ejecutar varias veces (no borra datos). No contiene contraseñas.
--  Es independiente de Ca Gio: usa su propia tabla.
--
--  Para borrar a alguien a mano: Table Editor → tsix_guests → borrar fila.
-- =====================================================================

create table if not exists public.tsix_guests (
  id          uuid primary key default gen_random_uuid(),
  owner_hash  text not null,   -- huella del móvil que lo apuntó: solo ese puede borrarlo
  nombre      text not null check (char_length(nombre) between 1 and 40),
  created_at  timestamptz not null default now()
);

-- De parte de quién viene y qué va a beber (vacío en quien se apuntó antes de pedirlo)
alter table public.tsix_guests add column if not exists de_parte text not null default '' check (char_length(de_parte) <= 40);
alter table public.tsix_guests add column if not exists bebida   text not null default '' check (char_length(bebida) <= 40);

-- Nadie toca la tabla directamente: todo pasa por las funciones de abajo
alter table public.tsix_guests enable row level security;
revoke all on public.tsix_guests from anon, authenticated;

-- Ver la lista ("mio" indica los que has apuntado tú)
create or replace function public.tsix_list(p_token text)
returns jsonb language sql security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', g.id, 'nombre', g.nombre, 'de_parte', g.de_parte, 'bebida', g.bebida,
    'mio', g.owner_hash = md5(coalesce(p_token, ''))
  ) order by g.created_at), '[]'::jsonb)
  from public.tsix_guests g;
$$;

-- Apuntar a alguien (desde un mismo móvil se puede apuntar a varios)
drop function if exists public.tsix_add(text, text);   -- versión antigua, sin los dos campos nuevos
create or replace function public.tsix_add(p_token text, p_nombre text, p_de_parte text, p_bebida text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_token is null or char_length(p_token) < 20 then raise exception 'Token no válido'; end if;
  if trim(coalesce(p_de_parte, '')) = '' or trim(coalesce(p_bebida, '')) = '' then raise exception 'Faltan datos'; end if;
  if (select count(*) from public.tsix_guests) >= 300 then raise exception 'La lista está llena'; end if;
  insert into public.tsix_guests (owner_hash, nombre, de_parte, bebida)
  values (md5(p_token), trim(p_nombre), trim(p_de_parte), trim(p_bebida));
end $$;

-- Borrar a alguien que apuntaste tú
create or replace function public.tsix_delete(p_token text, p_id uuid)
returns void language sql security definer set search_path = public as $$
  delete from public.tsix_guests where id = p_id and owner_hash = md5(p_token);
$$;

grant execute on function public.tsix_list(text)         to anon, authenticated;
grant execute on function public.tsix_add(text, text, text, text) to anon, authenticated;
grant execute on function public.tsix_delete(text, uuid) to anon, authenticated;
