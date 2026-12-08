-- Food Cost Calculator — Supabase database
-- Paste this whole file into Supabase → SQL Editor → New query → Run, on a NEW project.
--
-- Each restaurant is completely separate: its own suppliers, ingredients, prices and recipes.
-- A login only sees the restaurant(s) listed for its email in the `members` table.
-- Staff of Sambal cannot see Sabang Merauke and vice versa. The owner can be added to both.

create extension if not exists pgcrypto;

-- ---------- restaurants & who belongs where ----------
create table public.restaurants (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  target_pct numeric not null default 30,        -- kitchen food-cost target
  bar_target_pct numeric not null default 22,    -- bar pour-cost target
  created_at timestamptz not null default now(),
  updated_at timestamptz, updated_by text
);

create table public.members (
  email text not null,
  restaurant_id uuid not null references public.restaurants(id) on delete cascade,
  primary key (email, restaurant_id)
);

-- true when the signed-in user belongs to restaurant `rid`
create or replace function public.is_member(rid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.members m
                 where m.restaurant_id = rid and lower(m.email) = lower(auth.jwt() ->> 'email'));
$$;

-- stamps who changed a row and when
create or replace function public.stamp_row() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.updated_at := now();
  new.updated_by := coalesce(auth.jwt() ->> 'email', new.updated_by);
  return new;
end $$;

-- ---------- per-restaurant data ----------
create table public.suppliers (
  id uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants(id) on delete cascade,
  name text not null,
  contact text, phone text, email text, notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz, updated_by text,
  unique (id, restaurant_id)
);

create table public.ingredients (
  id uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants(id) on delete cascade,
  name text not null,
  dept text not null default 'kitchen' check (dept in ('kitchen','bar','both')),
  category text,
  base_type text not null check (base_type in ('w','v','c')),   -- weight (g) / volume (ml) / count (each)
  yield_pct numeric not null default 100 check (yield_pct > 0 and yield_pct <= 100),
  alt_qty numeric, alt_unit text,                                -- optional conversion, e.g. 1 each = 50 g
  preferred_supplier_id uuid,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz, updated_by text,
  unique (id, restaurant_id),
  foreign key (preferred_supplier_id, restaurant_id) references public.suppliers(id, restaurant_id) on delete set null (preferred_supplier_id)
);
create unique index ingredients_name_uq on public.ingredients (restaurant_id, lower(name));

create table public.purchases (                                  -- every delivery / price, kept as history
  id uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants(id) on delete cascade,
  ingredient_id uuid not null,
  supplier_id uuid,
  date date not null default current_date,
  price numeric not null check (price >= 0),
  qty numeric not null check (qty > 0),
  size numeric not null default 1 check (size > 0),
  unit text not null,
  note text,
  entered_by text default (auth.jwt() ->> 'email'),
  created_at timestamptz not null default now(),
  updated_at timestamptz, updated_by text,
  foreign key (ingredient_id, restaurant_id) references public.ingredients(id, restaurant_id) on delete cascade,
  foreign key (supplier_id, restaurant_id) references public.suppliers(id, restaurant_id) on delete set null (supplier_id)
);
create index purchases_ing_idx on public.purchases (ingredient_id, date desc);

create table public.recipes (
  id uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants(id) on delete cascade,
  dept text not null default 'kitchen' check (dept in ('kitchen','bar')),
  name text not null,
  category text,
  is_sub boolean not null default false,                         -- true = sub-recipe / bar base
  yield_qty numeric not null default 1,
  yield_unit text not null default 'portion',
  selling_price numeric,
  target_pct numeric,                                            -- blank = use restaurant target
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz, updated_by text,
  unique (id, restaurant_id)
);

create table public.recipe_lines (
  id uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants(id) on delete cascade,
  recipe_id uuid not null,
  ingredient_id uuid,
  sub_recipe_id uuid,
  qty numeric not null default 1,
  unit text not null default 'each',
  label text,                                                    -- fixed-cost lines (no ingredient linked)
  note text,
  manual_cost numeric,
  sort int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz, updated_by text,
  check (ingredient_id is null or sub_recipe_id is null),
  foreign key (recipe_id, restaurant_id) references public.recipes(id, restaurant_id) on delete cascade,
  foreign key (ingredient_id, restaurant_id) references public.ingredients(id, restaurant_id) on delete restrict,
  foreign key (sub_recipe_id, restaurant_id) references public.recipes(id, restaurant_id) on delete restrict
);
create index recipe_lines_recipe_idx on public.recipe_lines (recipe_id);

-- ---------- security: every row is visible only to members of its restaurant ----------
alter table public.restaurants enable row level security;
create policy "members read"   on public.restaurants for select to authenticated using (public.is_member(id));
create policy "members update" on public.restaurants for update to authenticated using (public.is_member(id)) with check (public.is_member(id));
create trigger stamp before update on public.restaurants for each row execute function public.stamp_row();

alter table public.members enable row level security;
create policy "see own membership" on public.members for select to authenticated using (lower(email) = lower(auth.jwt() ->> 'email'));

do $$
declare t text;
begin
  foreach t in array array['suppliers','ingredients','purchases','recipes','recipe_lines'] loop
    execute format('create trigger stamp before insert or update on public.%I for each row execute function public.stamp_row()', t);
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy "members only" on public.%I for all to authenticated using (public.is_member(restaurant_id)) with check (public.is_member(restaurant_id))', t);
  end loop;
end $$;

-- ---------- your two restaurants ----------
insert into public.restaurants (name, target_pct, bar_target_pct) values ('Sambal', 30, 22), ('Sabang Merauke', 30, 22);

-- ---------- give people access (edit the emails, then run these lines) ----------
-- Owner sees both restaurants:
-- insert into public.members (email, restaurant_id) select 'owner@example.com', id from public.restaurants;
-- Sambal staff:
-- insert into public.members (email, restaurant_id) select 'cook@example.com', id from public.restaurants where name = 'Sambal';
-- Sabang Merauke staff:
-- insert into public.members (email, restaurant_id) select 'bartender@example.com', id from public.restaurants where name = 'Sabang Merauke';
