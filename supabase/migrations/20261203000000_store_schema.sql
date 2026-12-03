-- Rorisang Lu store: tables, security rules, order function and photo bucket.
--
-- Everything is locked down with row level security (RLS). Visitors can read the
-- visible catalogue and place orders through place_order(). Only staff (rows in
-- public.staff) can change products, stock, delivery rates and order status.
-- Payments and order emails are added later and never trust the browser.

-- ---------------------------------------------------------------------------
-- Staff
-- ---------------------------------------------------------------------------
create table public.staff (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.staff enable row level security;
revoke all on public.staff from anon, authenticated;
-- No policies on purpose: staff are added with SQL by the project owner only.

create function public.is_staff()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.staff where user_id = (select auth.uid()));
$$;
revoke all on function public.is_staff() from public;
grant execute on function public.is_staff() to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Catalogue
-- ---------------------------------------------------------------------------
create table public.products (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (char_length(btrim(name)) between 1 and 120),
  category    text not null check (char_length(category) between 1 and 40),
  price       numeric(10,2) not null check (price >= 0),
  tag         text not null default '' check (char_length(tag) <= 20),
  description text not null default '' check (char_length(description) <= 2000),
  hue         text not null default '#7A1F3D' check (hue ~ '^#[0-9A-Fa-f]{6}$'),
  fig         text not null default 'dress' check (fig in ('hat','bag','handbag','dress','gown')),
  photos      text[] not null default '{}' check (cardinality(photos) <= 6),
  hidden      boolean not null default false,
  sort_order  integer not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index products_sort_idx on public.products (sort_order, created_at);

-- One row per size (and optional colour) with its own stock count.
create table public.product_variants (
  id         uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products (id) on delete cascade,
  size       text not null check (char_length(size) between 1 and 20),
  colour     text not null default '' check (char_length(colour) <= 40),
  colour_hex text not null default '' check (colour_hex = '' or colour_hex ~ '^#[0-9A-Fa-f]{6}$'),
  stock      integer not null default 0 check (stock >= 0),
  unique (product_id, size, colour)
);

create table public.shipping_zones (
  code          text primary key check (code ~ '^[a-z]{2,10}$'),
  label         text not null,
  fee           numeric(10,2) not null check (fee >= 0),
  free_over     numeric(10,2) check (free_over >= 0),
  needs_address boolean not null default true,
  active        boolean not null default true,
  sort_order    integer not null default 0
);
insert into public.shipping_zones (code, label, fee, free_over, needs_address, sort_order) values
  ('gab',  'Gaborone courier',      60,  2500, true,  1),
  ('col',  'Collect in Gaborone',    0,  null, false, 2),
  ('nat',  'Elsewhere in Botswana', 120, null, true,  3),
  ('intl', 'International',         450, null, true,  4);

-- ---------------------------------------------------------------------------
-- Customers
-- ---------------------------------------------------------------------------
create table public.profiles (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  full_name  text not null default '' check (char_length(full_name) <= 120),
  phone      text not null default '' check (char_length(phone) <= 40),
  created_at timestamptz not null default now()
);

create function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (user_id, full_name)
  values (new.id, left(coalesce(new.raw_user_meta_data ->> 'full_name', ''), 120));
  return new;
end;
$$;
revoke all on function public.handle_new_user() from public, anon, authenticated;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create table public.wishlists (
  user_id    uuid not null references auth.users (id) on delete cascade,
  product_id uuid not null references public.products (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, product_id)
);
create index wishlists_product_idx on public.wishlists (product_id);

-- ---------------------------------------------------------------------------
-- Orders
-- ---------------------------------------------------------------------------
create sequence public.order_number_seq start 1001;

create table public.orders (
  id                uuid primary key default gen_random_uuid(),
  number            text not null unique default ('RL-' || nextval('public.order_number_seq')),
  user_id           uuid references auth.users (id) on delete set null,
  customer_name     text not null,
  email             text not null,
  phone             text not null,
  address           text not null default '',
  shipping_zone     text not null references public.shipping_zones (code),
  subtotal          numeric(10,2) not null default 0,
  shipping_fee      numeric(10,2) not null default 0,
  total             numeric(10,2) not null default 0,
  payment_method    text not null check (payment_method in ('card','paypal','eft','orange','plan')),
  payment_status    text not null default 'pending' check (payment_status in ('pending','paid','failed','refunded')),
  payment_reference text not null default '',
  status            text not null default 'new' check (status in ('new','packed','shipped','delivered','cancelled')),
  notes             text not null default '',
  paid_at           timestamptz,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);
create index orders_user_idx on public.orders (user_id);
create index orders_created_idx on public.orders (created_at desc);
create index orders_zone_idx on public.orders (shipping_zone);

create table public.order_items (
  id         uuid primary key default gen_random_uuid(),
  order_id   uuid not null references public.orders (id) on delete cascade,
  product_id uuid references public.products (id) on delete set null,
  variant_id uuid references public.product_variants (id) on delete set null,
  name       text not null,
  size       text not null,
  colour     text not null default '',
  unit_price numeric(10,2) not null,
  qty        integer not null check (qty between 1 and 20)
);
create index order_items_order_idx on public.order_items (order_id);
create index order_items_product_idx on public.order_items (product_id);
create index order_items_variant_idx on public.order_items (variant_id);

-- Payment plan: three equal instalments (today, 30 days, 60 days).
create table public.order_instalments (
  id      uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders (id) on delete cascade,
  due_on  date not null,
  amount  numeric(10,2) not null,
  paid_at timestamptz
);
create index order_instalments_order_idx on public.order_instalments (order_id);

-- Keep timestamps right, stamp paid_at, and put stock back when an order is cancelled.
create function public.orders_before_update()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.updated_at := now();
  if new.payment_status = 'paid' and old.payment_status <> 'paid' and new.paid_at is null then
    new.paid_at := now();
  end if;
  if new.status = 'cancelled' and old.status <> 'cancelled' then
    update public.product_variants v
       set stock = v.stock + i.qty
      from public.order_items i
     where i.order_id = new.id and i.variant_id = v.id;
  end if;
  return new;
end;
$$;
revoke all on function public.orders_before_update() from public, anon, authenticated;
create trigger orders_before_update
  before update on public.orders
  for each row execute function public.orders_before_update();

create function public.touch_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;
create trigger products_touch before update on public.products
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------------
-- Placing an order
-- Prices, stock and delivery fees are all decided here, never by the browser.
-- ---------------------------------------------------------------------------
create function public.place_order(
  p_name    text,
  p_email   text,
  p_phone   text,
  p_address text,
  p_zone    text,
  p_method  text,
  p_items   jsonb,
  p_notes   text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_zone     public.shipping_zones%rowtype;
  v_order    public.orders%rowtype;
  v_variant  public.product_variants%rowtype;
  v_product  public.products%rowtype;
  v_item     jsonb;
  v_qty      integer;
  v_subtotal numeric(10,2) := 0;
  v_fee      numeric(10,2);
  v_total    numeric(10,2);
  v_part     numeric(10,2);
begin
  if btrim(coalesce(p_name, '')) = '' or char_length(p_name) > 120 then
    raise exception 'Enter your full name.' using errcode = '22023';
  end if;
  if coalesce(p_email, '') !~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' or char_length(p_email) > 200 then
    raise exception 'Enter a valid email address.' using errcode = '22023';
  end if;
  if char_length(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g')) < 7 or char_length(p_phone) > 40 then
    raise exception 'Enter a phone or WhatsApp number.' using errcode = '22023';
  end if;
  if p_method is null or p_method not in ('card','paypal','eft','orange','plan') then
    raise exception 'Choose a payment method.' using errcode = '22023';
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) not between 1 and 20 then
    raise exception 'Your bag is empty.' using errcode = '22023';
  end if;

  select * into v_zone from public.shipping_zones where code = p_zone and active;
  if not found then
    raise exception 'Choose a delivery option.' using errcode = '22023';
  end if;
  if v_zone.needs_address and btrim(coalesce(p_address, '')) = '' then
    raise exception 'Enter a delivery address.' using errcode = '22023';
  end if;

  insert into public.orders (user_id, customer_name, email, phone, address,
                             shipping_zone, payment_method, notes)
  values ((select auth.uid()), btrim(p_name), lower(btrim(p_email)), btrim(p_phone),
          left(btrim(coalesce(p_address, '')), 400), v_zone.code, p_method,
          left(coalesce(p_notes, ''), 500))
  returning * into v_order;

  for v_item in select * from jsonb_array_elements(p_items) loop
    v_qty := (v_item ->> 'qty')::integer;
    if v_qty is null or v_qty < 1 or v_qty > 20 then
      raise exception 'Check the quantity of each item.' using errcode = '22023';
    end if;

    select * into v_variant
      from public.product_variants
     where id = (v_item ->> 'variant_id')::uuid
       for update;
    if not found then
      raise exception 'An item in your bag is no longer available.' using errcode = '22023';
    end if;

    select * into v_product
      from public.products
     where id = v_variant.product_id and not hidden;
    if not found then
      raise exception 'An item in your bag is no longer available.' using errcode = '22023';
    end if;

    if v_variant.stock < v_qty then
      raise exception '% (size %) has only % left.', v_product.name, v_variant.size, v_variant.stock
        using errcode = '22023';
    end if;

    update public.product_variants set stock = stock - v_qty where id = v_variant.id;

    insert into public.order_items (order_id, product_id, variant_id, name, size, colour, unit_price, qty)
    values (v_order.id, v_product.id, v_variant.id, v_product.name, v_variant.size,
            v_variant.colour, v_product.price, v_qty);

    v_subtotal := v_subtotal + v_product.price * v_qty;
  end loop;

  v_fee := case
             when v_zone.free_over is not null and v_subtotal >= v_zone.free_over then 0
             else v_zone.fee
           end;
  v_total := v_subtotal + v_fee;

  update public.orders
     set subtotal = v_subtotal, shipping_fee = v_fee, total = v_total
   where id = v_order.id;

  if p_method = 'plan' then
    v_part := round(v_total / 3, 2);
    insert into public.order_instalments (order_id, due_on, amount) values
      (v_order.id, current_date,       v_part),
      (v_order.id, current_date + 30,  v_part),
      (v_order.id, current_date + 60,  v_total - 2 * v_part);
  end if;

  return jsonb_build_object(
    'order_id',       v_order.id,
    'number',         v_order.number,
    'subtotal',       v_subtotal,
    'shipping_fee',   v_fee,
    'total',          v_total,
    'payment_method', p_method
  );
end;
$$;
revoke all on function public.place_order(text, text, text, text, text, text, jsonb, text) from public;
grant execute on function public.place_order(text, text, text, text, text, text, jsonb, text) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Row level security
-- ---------------------------------------------------------------------------
alter table public.products          enable row level security;
alter table public.product_variants  enable row level security;
alter table public.shipping_zones    enable row level security;
alter table public.profiles          enable row level security;
alter table public.wishlists         enable row level security;
alter table public.orders            enable row level security;
alter table public.order_items       enable row level security;
alter table public.order_instalments enable row level security;

-- Catalogue: everyone reads what is visible, staff manage everything.
create policy products_read on public.products for select to anon, authenticated
  using (not hidden or public.is_staff());
create policy products_insert on public.products for insert to authenticated
  with check (public.is_staff());
create policy products_update on public.products for update to authenticated
  using (public.is_staff()) with check (public.is_staff());
create policy products_delete on public.products for delete to authenticated
  using (public.is_staff());

-- A variant is visible whenever its product is (the products policy applies inside).
create policy variants_read on public.product_variants for select to anon, authenticated
  using (exists (select 1 from public.products p where p.id = product_id));
create policy variants_insert on public.product_variants for insert to authenticated
  with check (public.is_staff());
create policy variants_update on public.product_variants for update to authenticated
  using (public.is_staff()) with check (public.is_staff());
create policy variants_delete on public.product_variants for delete to authenticated
  using (public.is_staff());

create policy zones_read on public.shipping_zones for select to anon, authenticated
  using (active or public.is_staff());
create policy zones_insert on public.shipping_zones for insert to authenticated
  with check (public.is_staff());
create policy zones_update on public.shipping_zones for update to authenticated
  using (public.is_staff()) with check (public.is_staff());
create policy zones_delete on public.shipping_zones for delete to authenticated
  using (public.is_staff());

-- Customers see and edit only their own profile and wishlist.
create policy profiles_read on public.profiles for select to authenticated
  using (user_id = (select auth.uid()) or public.is_staff());
create policy profiles_update on public.profiles for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy wishlists_read on public.wishlists for select to authenticated
  using (user_id = (select auth.uid()));
create policy wishlists_insert on public.wishlists for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy wishlists_delete on public.wishlists for delete to authenticated
  using (user_id = (select auth.uid()));

-- Orders: customers read their own, staff read and update all. Nobody inserts
-- directly; orders come only from place_order().
create policy orders_read on public.orders for select to authenticated
  using (user_id = (select auth.uid()) or public.is_staff());
create policy orders_update on public.orders for update to authenticated
  using (public.is_staff()) with check (public.is_staff());

create policy order_items_read on public.order_items for select to authenticated
  using (exists (select 1 from public.orders o where o.id = order_id));

create policy instalments_read on public.order_instalments for select to authenticated
  using (exists (select 1 from public.orders o where o.id = order_id));
create policy instalments_update on public.order_instalments for update to authenticated
  using (public.is_staff()) with check (public.is_staff());

-- ---------------------------------------------------------------------------
-- Product photos (public to view, staff only to change)
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('product-photos', 'product-photos', true, 5242880,
        array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

create policy "Staff add product photos" on storage.objects for insert to authenticated
  with check (bucket_id = 'product-photos' and public.is_staff());
create policy "Staff change product photos" on storage.objects for update to authenticated
  using (bucket_id = 'product-photos' and public.is_staff())
  with check (bucket_id = 'product-photos' and public.is_staff());
create policy "Staff remove product photos" on storage.objects for delete to authenticated
  using (bucket_id = 'product-photos' and public.is_staff());
