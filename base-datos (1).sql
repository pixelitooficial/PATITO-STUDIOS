-- Pega TODO esto en Supabase > SQL Editor y presiona Run (una sola vez).
-- La contraseña del admin está más abajo: 'pixel123'
create table ajustes(id int primary key, nombres text[] not null);
insert into ajustes values (1, array['Pixel','Amigo 2','Amigo 3','Amigo 4']);
create table boletas(disp text primary key, nombre text not null, votos int[] not null);
create unique index on boletas (lower(trim(nombre)));
create table premios(cat int primary key, ganadores int[] not null);

-- Nadie puede leer las tablas directamente
alter table ajustes enable row level security;
alter table boletas enable row level security;
alter table premios enable row level security;

create function estado(p_disp text) returns json
language sql security definer set search_path = public as $$
  select json_build_object(
    'nombres', (select nombres from ajustes where id = 1),
    'voto', exists(select 1 from boletas where disp = p_disp),
    'premios', coalesce((select json_object_agg(cat, ganadores) from premios), '{}'::json));
$$;

create function votar(p_disp text, p_nombre text, p_votos int[]) returns void
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(length(trim(p_nombre)), 0) = 0
     or array_length(p_votos, 1) is distinct from 10
     or not (p_votos <@ array[0,1,2,3]) then
    raise exception 'Voto incompleto';
  end if;
  insert into boletas values (p_disp, trim(p_nombre), p_votos);
exception when unique_violation then
  raise exception 'Este celular o este nombre ya votó';
end $$;

create function admin(p_clave text, p_accion text, p_cat int default null, p_nombres text[] default null)
returns json language plpgsql security definer set search_path = public as $$
begin
  if p_clave is distinct from 'pixel123' then
    raise exception 'Contraseña incorrecta';
  end if;
  if p_accion = 'revelar' then
    insert into premios
      select p_cat, array_agg(x)
      from (select votos[p_cat + 1] as x, rank() over (order by count(*) desc) as r
            from boletas group by 1) t
      where r = 1
      having count(*) > 0
    on conflict (cat) do nothing;
  elsif p_accion = 'reiniciar' then
    delete from boletas where true;
    delete from premios where true;
  elsif p_accion = 'nombres' and array_length(p_nombres, 1) = 4 then
    update ajustes set nombres = p_nombres where id = 1;
  end if;
  return json_build_object('boletas',
    coalesce((select json_agg(json_build_object('n', nombre, 'v', votos)) from boletas), '[]'::json));
end $$;

grant execute on function estado(text), votar(text, text, int[]), admin(text, text, int, text[]) to anon;
