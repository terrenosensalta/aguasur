-- ============================================================================
-- AGUASUR - ESQUEMA DE BASE DE DATOS SUPABASE (PostgreSQL)
-- ============================================================================
-- Proyecto: aguasur (ref mpcdcsbgoormhvxahmgn, región sa-east-1)
-- Ya está aplicado en Supabase. Para reinstalar en otro proyecto: SQL Editor > pegar > Run.
-- Acceso: SOLO usuarios autenticados que figuren en panel_admins.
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
    bottles_on_loan INTEGER DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT TIMEZONE('utc'::text, NOW())
);

-- 3. TABLA: PEDIDOS Y DESPACHOS
CREATE TABLE IF NOT EXISTS orders (
    id TEXT PRIMARY KEY,
    date TEXT NOT NULL,
    client_id TEXT REFERENCES clients(id) ON DELETE SET NULL,
    client_name TEXT NOT NULL,
    phone TEXT,
    address TEXT,
    note TEXT,
    items JSONB NOT NULL DEFAULT '[]'::jsonb,
    has_empties BOOLEAN NOT NULL DEFAULT true,
    returned_bottles INTEGER NOT NULL DEFAULT 0,
    new_bottle_cost NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    total NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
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
