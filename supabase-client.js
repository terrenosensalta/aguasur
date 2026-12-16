/**
 * AGUASUR - Conector con Supabase
 * Supabase es la base de datos del panel interno: todo se lee y se guarda ahí.
 * La copia en localStorage es solo una caché para abrir el panel rápido.
 */

// Proyecto Supabase "aguasur". La clave publicable es pública por diseño:
// los datos están protegidos por RLS (solo usuarios en panel_admins).
const SUPABASE_URL = 'https://mpcdcsbgoormhvxahmgn.supabase.co';
const SUPABASE_KEY = 'sb_publishable__QAresRLW4swSxihZK9WXg_Ia5u6xI4';

const num = v => Number(v || 0);
const orNull = v => (v === undefined || v === null || v === '' ? null : v);

// Conversión panel (camelCase) <-> base de datos (snake_case), en un solo lugar.
const Mappers = {
  products: {
    toRow: p => ({
      id: p.id, sku: p.sku, name: p.name, category: p.category,
      stock: num(p.stock), empty: num(p.empty), min: num(p.min),
      price: num(p.price), returnable: Boolean(p.returnable),
      updated_at: new Date().toISOString()
    }),
    fromRow: r => ({
      id: r.id, sku: r.sku, name: r.name, category: r.category,
      stock: num(r.stock), empty: num(r.empty), min: num(r.min),
      price: num(r.price), returnable: Boolean(r.returnable)
    })
  },
  clients: {
    toRow: c => ({
      id: c.id, name: c.name, phone: c.phone || '', address: c.address || '',
      zone: c.zone || '', maps_url: c.mapsUrl || '', obs: c.obs || '',
      bottles_on_loan: num(c.bottlesOnLoan), credit_balance: num(c.creditBalance)
    }),
    fromRow: r => ({
      id: r.id, name: r.name, phone: r.phone || '', address: r.address || '',
      zone: r.zone || '', mapsUrl: r.maps_url || '', obs: r.obs || '',
      bottlesOnLoan: num(r.bottles_on_loan), creditBalance: num(r.credit_balance)
    })
  },
  orders: {
    toRow: o => ({
      id: o.id, date: o.date, client_id: o.clientId || null, client_name: o.clientName,
      phone: o.phone || '', zone: o.zone || '', address: o.address || '',
      maps_url: o.mapsUrl || '', shift: o.shift || '', urgent: Boolean(o.urgent),
      note: o.note || '', items: o.items || [], has_empties: o.hasEmpties !== false,
      returned_bottles: num(o.returnedBottles), new_bottle_cost: num(o.newBottleCost),
      total: num(o.total), paid_amount: num(o.paidAmount), balance: num(o.balance),
      credit_used: num(o.creditUsed), credit_added: num(o.creditAdded),
      payment_method: o.paymentMethod || 'Efectivo', payment_status: o.paymentStatus || 'Adeudado',
      due_date: orNull(o.dueDate), status: o.status || 'Pendiente',
      payment_id: orNull(o.paymentId), invoice_id: orNull(o.invoiceId)
    }),
    fromRow: r => ({
      id: r.id, date: r.date, clientId: r.client_id, clientName: r.client_name,
      phone: r.phone || '', zone: r.zone || '', address: r.address || '',
      mapsUrl: r.maps_url || '', shift: r.shift || '', urgent: Boolean(r.urgent),
      note: r.note || '', items: r.items || [], hasEmpties: r.has_empties,
      returnedBottles: num(r.returned_bottles), newBottleCost: num(r.new_bottle_cost),
      total: num(r.total), paidAmount: num(r.paid_amount), balance: num(r.balance),
      creditUsed: num(r.credit_used), creditAdded: num(r.credit_added),
      paymentMethod: r.payment_method, paymentStatus: r.payment_status,
      dueDate: r.due_date || '', status: r.status,
      paymentId: r.payment_id, invoiceId: r.invoice_id
    })
  },
  payments: {
    toRow: p => ({
      id: p.id, order_id: p.orderId || null, client_id: p.clientId || null,
      client_name: p.clientName, phone: p.phone || '', concept: p.concept,
      amount: num(p.amount), method: p.method || 'Efectivo', status: p.status || 'Adeudado',
      due_date: orNull(p.dueDate), paid_date: orNull(p.paidDate)
    }),
    fromRow: r => ({
      id: r.id, orderId: r.order_id, clientId: r.client_id, clientName: r.client_name,
      phone: r.phone || '', concept: r.concept, amount: num(r.amount), method: r.method,
      status: r.status, dueDate: r.due_date || '', paidDate: r.paid_date || ''
    })
  },
  invoices: {
    toRow: i => ({
      id: i.id, type: i.type || 'Recibo X', date: i.date, client_name: i.clientName,
      order_id: i.orderId || null, concept: i.concept, total: num(i.total),
      status: i.status || 'Adeudado'
    }),
    fromRow: r => ({
      id: r.id, type: r.type, date: r.date, clientName: r.client_name,
      orderId: r.order_id, concept: r.concept, total: num(r.total), status: r.status
    })
  },
  expenses: {
    toRow: x => ({
      id: x.id, date: x.date, category: x.category, concept: x.concept,
      method: x.method || 'Efectivo', amount: num(x.amount)
    }),
    fromRow: r => ({
      id: r.id, date: r.date, category: r.category, concept: r.concept,
      method: r.method, amount: num(r.amount)
    })
  }
};

// Orden de guardado: padres antes que hijos (claves foráneas).
const UPSERT_ORDER = ['products', 'clients', 'orders', 'payments', 'invoices', 'expenses'];
// Orden de borrado: hijos antes que padres.
const DELETE_ORDER = ['payments', 'invoices', 'expenses', 'orders', 'clients'];

const SupabaseService = {
  client: null,
  authed: false,
  // ids que el panel conoce de cada tabla (descargados o guardados por él).
  // Solo se borran en la nube ids conocidos que el panel eliminó: así nunca se
  // borra un pedido web que llegó después de la última descarga.
  knownIds: {},

  init() {
    if (this.client) return true;
    if (!window.supabase || typeof window.supabase.createClient !== 'function') return false;
    try {
      this.client = window.supabase.createClient(SUPABASE_URL, SUPABASE_KEY);
      return true;
    } catch (err) {
      console.error('Error al inicializar Supabase:', err);
      return false;
    }
  },

  // ---------------- AUTENTICACIÓN ----------------
  async getSession() {
    if (!this.init()) return null;
    const { data } = await this.client.auth.getSession();
    return data ? data.session : null;
  },

  async signIn(email, password) {
    if (!this.init()) return { error: { message: 'No se pudo cargar Supabase. Revisá tu conexión.' } };
    const { data, error } = await this.client.auth.signInWithPassword({ email, password });
    if (error) return { error };
    if (!(await this.isAdmin())) {
      await this.client.auth.signOut();
      return { error: { message: 'Este usuario no tiene permiso para el panel.' } };
    }
    return { session: data.session };
  },

  async signOut() {
    if (this.client) await this.client.auth.signOut();
  },

  async isAdmin() {
    if (!this.client) return false;
    const { data: u } = await this.client.auth.getUser();
    if (!u || !u.user) return false;
    const { data, error } = await this.client
      .from('panel_admins').select('user_id').eq('user_id', u.user.id).maybeSingle();
    return !error && Boolean(data);
  },

  // ---------------- DATOS ----------------
  async fetchFullState() {
    if (!this.init()) throw new Error('Supabase no está disponible');
    const results = await Promise.all(UPSERT_ORDER.map(tabla => {
      const q = this.client.from(tabla).select('*');
      return tabla === 'products' ? q.order('id') : q.order('created_at', { ascending: false });
    }));
    const state = {};
    UPSERT_ORDER.forEach((tabla, i) => {
      const { data, error } = results[i];
      if (error) throw error;
      state[tabla] = (data || []).map(Mappers[tabla].fromRow);
      this.knownIds[tabla] = new Set(state[tabla].map(f => f.id));
    });
    return state;
  },

  async uploadFullState(state) {
    if (!this.init()) throw new Error('Supabase no está disponible');
    for (const tabla of UPSERT_ORDER) {
      const filas = (state[tabla] || []).map(Mappers[tabla].toRow);
      if (!filas.length) continue;
      const { error } = await this.client.from(tabla).upsert(filas, { onConflict: 'id' });
      if (error) throw error;
    }
    // Lo que se eliminó en el panel se elimina también en la nube.
    for (const tabla of DELETE_ORDER) {
      const actuales = new Set((state[tabla] || []).map(f => f.id));
      const borrados = [...(this.knownIds[tabla] || [])].filter(id => !actuales.has(id));
      if (borrados.length) {
        const { error } = await this.client.from(tabla).delete().in('id', borrados);
        if (error) throw error;
      }
    }
    for (const tabla of UPSERT_ORDER) {
      this.knownIds[tabla] = new Set((state[tabla] || []).map(f => f.id));
    }
    return { success: true };
  }
};

if (typeof window !== 'undefined') {
  window.SupabaseService = SupabaseService;
}
