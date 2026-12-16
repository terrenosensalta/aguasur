-- ============================================================================
-- AGUASUR - ESQUEMA DE BASE DE DATOS SUPABASE (PostgreSQL)
-- ============================================================================
-- Proyecto: aguasur (ref mpcdcsbgoormhvxahmgn, región sa-east-1)
-- Ya está aplicado en Supabase. Para reinstalar en otro proyecto: SQL Editor > pegar > Run.
-- Acceso: SOLO usuarios autenticados que figuren en panel_admins.
-- La web pública solo puede crear pedidos con la función submit_web_order (al final).
-- Para dar acceso a otro usuario (después de crearlo en Authentication > Users):
--   insert into panel_admins (user_id) select id from auth.users where email = 'correo@ejemplo.com';
-- ============================================================================

-- Habilitar extensión para UUIDs si es necesario
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 1. TABLA: PRODUCTOS
CREATE TABLE IF NOT EXISTS products (
    id TEXT PRIMARY KEY,
    sku TEXT UNIQUE NOT NULL,
    name TEXT NOT NULL,
    category TEXT NOT NULL,
    stock INTEGER NOT NULL DEFAULT 0,
    empty INTEGER NOT NULL DEFAULT 0,
    min INTEGER NOT NULL DEFAULT 10,
    price NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    returnable BOOLEAN NOT NULL DEFAULT false,
    updated_at TIMESTAMPTZ DEFAULT TIMEZONE('utc'::text, NOW())
);

-- 2. TABLA: CLIENTES
CREATE TABLE IF NOT EXISTS clients (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    phone TEXT,
    address TEXT,
    obs TEXT,
    zone TEXT,
    maps_url TEXT,
    bottles_on_loan INTEGER DEFAULT 0,
    credit_balance NUMERIC NOT NULL DEFAULT 0,   -- saldo a favor del cliente
    created_at TIMESTAMPTZ DEFAULT TIMEZONE('utc'::text, NOW())
);

-- 3. TABLA: PEDIDOS Y DESPACHOS
CREATE TABLE IF NOT EXISTS orders (
    id TEXT PRIMARY KEY,
    date TEXT NOT NULL,
    client_id TEXT REFERENCES clients(id) ON DELETE SET NULL,
    client_name TEXT NOT NULL,
    phone TEXT,
    zone TEXT,
    address TEXT,
    maps_url TEXT,
    shift TEXT,
    urgent BOOLEAN NOT NULL DEFAULT false,
    note TEXT,
    items JSONB NOT NULL DEFAULT '[]'::jsonb,
    has_empties BOOLEAN NOT NULL DEFAULT true,
    returned_bottles INTEGER NOT NULL DEFAULT 0,
    new_bottle_cost NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    total NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    paid_amount NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    balance NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    credit_used NUMERIC NOT NULL DEFAULT 0,      -- saldo a favor descontado en este pedido
    credit_added NUMERIC NOT NULL DEFAULT 0,     -- excedente que quedó a favor del cliente
    payment_method TEXT NOT NULL DEFAULT 'Efectivo',
    payment_status TEXT NOT NULL DEFAULT 'Adeudado',
    due_date TEXT,
    status TEXT NOT NULL DEFAULT 'Pendiente',
    payment_id TEXT,
    invoice_id TEXT,
    created_at TIMESTAMPTZ DEFAULT TIMEZONE('utc'::text, NOW())
);

-- 4. TABLA: PAGOS Y COBRANZAS
CREATE TABLE IF NOT EXISTS payments (
    id TEXT PRIMARY KEY,
    order_id TEXT REFERENCES orders(id) ON DELETE SET NULL,
    client_id TEXT REFERENCES clients(id) ON DELETE SET NULL,
    client_name TEXT NOT NULL,
    phone TEXT,
    concept TEXT NOT NULL,
    amount NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    method TEXT NOT NULL DEFAULT 'Efectivo',
    status TEXT NOT NULL DEFAULT 'Adeudado',
    due_date TEXT,
    paid_date TEXT,
    created_at TIMESTAMPTZ DEFAULT TIMEZONE('utc'::text, NOW())
);

-- 5. TABLA: COMPROBANTES / FACTURAS / RECIBOS X
CREATE TABLE IF NOT EXISTS invoices (
    id TEXT PRIMARY KEY,
    type TEXT NOT NULL DEFAULT 'Recibo X',
    date TEXT NOT NULL,
    client_name TEXT NOT NULL,
    order_id TEXT REFERENCES orders(id) ON DELETE SET NULL,
    concept TEXT NOT NULL,
    total NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    status TEXT NOT NULL DEFAULT 'Adeudado',
    created_at TIMESTAMPTZ DEFAULT TIMEZONE('utc'::text, NOW())
);

-- 6. TABLA: GASTOS OPERATIVOS
CREATE TABLE IF NOT EXISTS expenses (
    id TEXT PRIMARY KEY,
    date TEXT NOT NULL,
    category TEXT NOT NULL,
    concept TEXT NOT NULL,
    method TEXT NOT NULL DEFAULT 'Efectivo',
    amount NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    created_at TIMESTAMPTZ DEFAULT TIMEZONE('utc'::text, NOW())
);

-- Índices para optimizar búsquedas frecuentes
CREATE INDEX IF NOT EXISTS idx_orders_client_id ON orders(client_id);
CREATE INDEX IF NOT EXISTS idx_orders_status ON orders(status);
CREATE INDEX IF NOT EXISTS idx_orders_payment_status ON orders(payment_status);
CREATE INDEX IF NOT EXISTS idx_payments_status ON payments(status);
CREATE INDEX IF NOT EXISTS idx_payments_due_date ON payments(due_date);
CREATE INDEX IF NOT EXISTS idx_expenses_date ON expenses(date);

-- ============================================================================
-- ADMINISTRADORES DEL PANEL
-- ============================================================================
CREATE TABLE IF NOT EXISTS panel_admins (
    user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================================
-- ROW LEVEL SECURITY: solo administradores autenticados
-- ============================================================================
ALTER TABLE panel_admins ENABLE ROW LEVEL SECURITY;
ALTER TABLE products ENABLE ROW LEVEL SECURITY;
ALTER TABLE clients ENABLE ROW LEVEL SECURITY;
ALTER TABLE orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE invoices ENABLE ROW LEVEL SECURITY;
ALTER TABLE expenses ENABLE ROW LEVEL SECURITY;

-- Un usuario solo puede ver su propia fila en panel_admins
DROP POLICY IF EXISTS "Admin lee su asignacion" ON panel_admins;
CREATE POLICY "Admin lee su asignacion" ON panel_admins FOR SELECT TO authenticated
    USING (user_id = (SELECT auth.uid()));

DO $$
DECLARE t TEXT;
BEGIN
  FOREACH t IN ARRAY ARRAY['products','clients','orders','payments','invoices','expenses'] LOOP
    EXECUTE format('DROP POLICY IF EXISTS "Permitir todo anon en %1$s" ON %1$I', t);
    EXECUTE format('DROP POLICY IF EXISTS "Admins gestionan %1$s" ON %1$I', t);
    EXECUTE format($p$CREATE POLICY "Admins gestionan %1$s" ON %1$I FOR ALL TO authenticated
      USING (EXISTS (SELECT 1 FROM panel_admins pa WHERE pa.user_id = (SELECT auth.uid())))
      WITH CHECK (EXISTS (SELECT 1 FROM panel_admins pa WHERE pa.user_id = (SELECT auth.uid())))$p$, t);
    EXECUTE format('REVOKE ALL ON %I FROM anon', t);
    EXECUTE format('GRANT SELECT, INSERT, UPDATE, DELETE ON %I TO authenticated', t);
  END LOOP;
END $$;

REVOKE ALL ON panel_admins FROM anon;
GRANT SELECT ON panel_admins TO authenticated;

-- ============================================================================
-- CATÁLOGO INICIAL (coincide con los productos del panel)
-- ============================================================================
INSERT INTO products (id, sku, name, category, stock, empty, min, price, returnable)
VALUES
    ('P1', 'AG-15L', 'Bidón Agua 15L', 'Agua Retornable', 120, 35, 25, 4000.00, true),
    ('P5', 'DP-USB', 'Dispenser Automático USB', 'Dispensers', 15, 0, 3, 12500.00, false)
ON CONFLICT (id) DO NOTHING;

-- ============================================================================
-- PEDIDOS DESDE LA WEB PÚBLICA (index.html)
-- La web no puede leer ni modificar tablas: solo llama a esta función, que
-- valida los datos, recalcula precios con el catálogo y crea cliente (si no
-- existe por teléfono), pedido, pago y comprobante.
-- ============================================================================
CREATE OR REPLACE FUNCTION public.submit_web_order(p jsonb)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_name    text := btrim(coalesce(p->>'name', ''));
  v_phone   text := btrim(coalesce(p->>'phone', ''));
  v_zone    text := left(btrim(coalesce(p->>'zone', '')), 60);
  v_shift   text := left(btrim(coalesce(p->>'shift', '')), 60);
  v_address text := btrim(coalesce(p->>'address', ''));
  v_maps    text := left(btrim(coalesce(p->>'maps_url', '')), 500);
  v_notes   text := left(btrim(coalesce(p->>'notes', '')), 500);
  v_payment text := left(btrim(coalesce(p->>'payment_method', 'Efectivo')), 40);
  v_urgent  boolean := coalesce((p->>'urgent')::boolean, false);
  v_empties boolean := coalesce((p->>'has_empties')::boolean, true);
  v_now     timestamp := now() AT TIME ZONE 'America/Argentina/Salta';
  v_date_ar text := to_char(v_now, 'DD/MM/YYYY');
  v_date_iso text := to_char(v_now, 'YYYY-MM-DD');
  v_suffix  text := upper(substr(md5(random()::text || clock_timestamp()::text), 1, 6));
  v_order_id text := 'WEB-' || v_suffix;
  v_pay_id  text := 'PAG-W' || v_suffix;
  v_inv_id  text := 'CMP-W' || v_suffix;
  v_client_id text;
  v_items   jsonb := '[]'::jsonb;
  v_subtotal numeric := 0;
  v_returnable int := 0;
  v_bottle_cost numeric := 0;
  v_total   numeric;
  v_concept text;
  it        jsonb;
  v_qty     int;
  prod      public.products%ROWTYPE;
BEGIN
  IF char_length(v_name) NOT BETWEEN 1 AND 120 THEN RAISE EXCEPTION 'Nombre inválido'; END IF;
  IF char_length(v_phone) NOT BETWEEN 6 AND 40 THEN RAISE EXCEPTION 'Teléfono inválido'; END IF;
  IF char_length(v_address) NOT BETWEEN 1 AND 300 THEN RAISE EXCEPTION 'Dirección inválida'; END IF;
  IF jsonb_typeof(p->'items') <> 'array' OR jsonb_array_length(p->'items') NOT BETWEEN 1 AND 10 THEN
    RAISE EXCEPTION 'Productos inválidos';
  END IF;

  FOR it IN SELECT * FROM jsonb_array_elements(p->'items') LOOP
    v_qty := (it->>'qty')::int;
    IF v_qty IS NULL OR v_qty NOT BETWEEN 1 AND 50 THEN RAISE EXCEPTION 'Cantidad inválida'; END IF;
    SELECT * INTO prod FROM public.products WHERE id = it->>'product_id';
    IF NOT FOUND THEN RAISE EXCEPTION 'Producto inexistente'; END IF;
    v_items := v_items || jsonb_build_object('productId', prod.id, 'name', prod.name, 'qty', v_qty, 'price', prod.price);
    v_subtotal := v_subtotal + prod.price * v_qty;
    IF prod.returnable THEN v_returnable := v_returnable + v_qty; END IF;
  END LOOP;

  IF NOT v_empties THEN v_bottle_cost := v_returnable * 6000; END IF;
  v_total := v_subtotal + v_bottle_cost;
  SELECT string_agg((e->>'qty') || 'x ' || (e->>'name'), ', ') INTO v_concept FROM jsonb_array_elements(v_items) e;

  SELECT id INTO v_client_id FROM public.clients
   WHERE regexp_replace(coalesce(phone, ''), '\D', '', 'g') = regexp_replace(v_phone, '\D', '', 'g')
   LIMIT 1;
  IF v_client_id IS NULL THEN
    v_client_id := 'CW' || v_suffix;
    INSERT INTO public.clients (id, name, phone, address, zone, maps_url, obs)
    VALUES (v_client_id, v_name, v_phone, v_address || ' (' || v_zone || ')', v_zone, v_maps, v_notes);
  END IF;

  INSERT INTO public.orders (id, date, client_id, client_name, phone, zone, address, maps_url, shift, urgent,
    note, items, has_empties, returned_bottles, new_bottle_cost, total, paid_amount, balance,
    payment_method, payment_status, due_date, status, payment_id, invoice_id)
  VALUES (v_order_id, v_date_ar, v_client_id, v_name, v_phone, v_zone, v_address || ' (' || v_zone || ')', v_maps,
    v_shift, v_urgent, v_notes || CASE WHEN v_urgent THEN ' [URGENTE]' ELSE '' END, v_items, v_empties,
    CASE WHEN v_empties THEN v_returnable ELSE 0 END, v_bottle_cost, v_total, 0, v_total,
    v_payment, 'Adeudado', v_date_iso, 'Pendiente', v_pay_id, v_inv_id);

  INSERT INTO public.payments (id, order_id, client_id, client_name, phone, concept, amount, method, status, due_date)
  VALUES (v_pay_id, v_order_id, v_client_id, v_name, v_phone, v_concept || ' (' || v_order_id || ')',
    v_total, v_payment, 'Adeudado', v_date_iso);

  INSERT INTO public.invoices (id, type, date, client_name, order_id, concept, total, status)
  VALUES (v_inv_id, 'Recibo X', v_date_ar, v_name, v_order_id, v_concept, v_total, 'Adeudado');

  RETURN v_order_id;
END;
$$;

REVOKE ALL ON FUNCTION public.submit_web_order(jsonb) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.submit_web_order(jsonb) FROM authenticated;
GRANT EXECUTE ON FUNCTION public.submit_web_order(jsonb) TO anon;
