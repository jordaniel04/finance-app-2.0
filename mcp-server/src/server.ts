import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { z } from "zod";
import { Env, FirestoreClient } from "./firestore.js";

interface TransactionDoc {
  userId?: string;
  amount: number;
  description: string;
  date: string;
  categoryId: string;
  type: "income" | "expense";
  loanId?: string;
  fixedExpenseId?: string;
  period?: string;
  savingsMovementId?: string;
}

interface CategoryDoc {
  name: string;
  type: "income" | "expense";
}

interface LoanDoc {
  targetPerson: string;
  amount: number;
  balance: number;
  type: "granted" | "received";
  status: "active" | "completed";
}

interface FixedExpenseDoc {
  name: string;
  categoryId: string;
  expectedAmount: number;
  dayOfMonth: number;
  active: boolean;
}

interface SavingsMovementDoc {
  type: "deposit" | "withdrawal";
  amount: number;
  description: string;
  date: string;
}

interface CreditCardDoc {
  name: string;
  closingDay: number;
  dueDay: number;
  active?: boolean;
}

function round2(n: number): number {
  return Math.round(n * 100) / 100;
}

function suggestFirstBillingMonth(purchaseDate: Date, closingDay: number, dueDay: number): string {
  const afterClosing = purchaseDate.getUTCDate() > closingDay;
  const dueInNextMonth = dueDay <= closingDay;
  const monthsToAdd = (dueInNextMonth ? 1 : 0) + (afterClosing ? 1 : 0);
  const target = new Date(
    Date.UTC(purchaseDate.getUTCFullYear(), purchaseDate.getUTCMonth() + monthsToAdd, 1),
  );
  return `${target.getUTCFullYear()}-${String(target.getUTCMonth() + 1).padStart(2, "0")}`;
}

function currentMonth(): string {
  return new Date().toISOString().slice(0, 7);
}

function textResult(data: unknown) {
  return {
    content: [{ type: "text" as const, text: JSON.stringify(data, null, 2) }],
  };
}

export function createFinanceMcpServer(env: Env): McpServer {
  const server = new McpServer({
    name: "finance-app-mcp",
    version: "1.0.0",
  });

  const db = new FirestoreClient(env);

  async function createCardPurchase(params: {
    cardId: string;
    card: CreditCardDoc;
    montoTotal: number;
    descripcion: string;
    categoryId: string;
    cuotas: number;
    fecha: Date;
    firstBillingMonth?: string;
  }) {
    const now = new Date();
    const actor = env.DEFAULT_USER_ID || "mcp-assistant";
    const purchaseId = crypto.randomUUID();
    const total = round2(params.montoTotal);
    const installmentAmount = round2(total / params.cuotas);
    const billingMonth =
      params.firstBillingMonth ??
      suggestFirstBillingMonth(params.fecha, params.card.closingDay, params.card.dueDay);

    await Promise.all([
      db.setDocument("credit_card_purchases", purchaseId, {
        cardId: params.cardId,
        description: params.descripcion.trim(),
        categoryId: params.categoryId,
        totalAmount: total,
        installmentAmount,
        installmentsCount: params.cuotas,
        firstBillingMonth: billingMonth,
        paidPeriods: [],
        purchaseDate: params.fecha,
        userId: actor,
        createdBy: actor,
        createdAt: now,
      }),
      db.setDocument("transactions", `${purchaseId}_tx`, {
        amount: total,
        description: params.descripcion.trim(),
        date: params.fecha,
        categoryId: params.categoryId,
        type: "expense",
        userId: actor,
        createdAt: now,
        createdBy: actor,
        creditCardId: params.cardId,
        cardPurchaseId: purchaseId,
        installmentsCount: params.cuotas,
      }),
    ]);

    return { purchaseId, total, installmentAmount, billingMonth };
  }

  async function createSavingsExpense(params: {
    monto: number;
    descripcion: string;
    categoryId: string;
    fecha: Date;
  }) {
    const now = new Date();
    const actor = env.DEFAULT_USER_ID || "mcp-assistant";
    const movementId = crypto.randomUUID();
    const txId = crypto.randomUUID();
    const total = round2(params.monto);
    const desc = params.descripcion.trim();

    await Promise.all([
      db.setDocument("savings_movements", movementId, {
        type: "withdrawal",
        amount: total,
        description: desc,
        date: params.fecha,
        linkedTransactionId: txId,
        createdBy: actor,
      }),
      db.setDocument("transactions", txId, {
        amount: total,
        description: desc,
        date: params.fecha,
        categoryId: params.categoryId,
        type: "expense",
        userId: actor,
        createdAt: now,
        createdBy: actor,
        savingsMovementId: movementId,
      }),
    ]);

    return { movementId, txId, total };
  }

  server.tool(
    "resumen_mensual",
    "Obtiene ingresos, egresos, balance neto y gasto desde ahorros de un mes (formato yyyy-MM).",
    {
      mes: z
        .string()
        .regex(/^\d{4}-\d{2}$/, "Usa formato yyyy-MM, ej: 2026-12")
        .optional()
        .describe("Mes a consultar en formato yyyy-MM. Por defecto el mes actual."),
    },
    async ({ mes }) => {
      const targetMonth = mes ?? currentMonth();
      const txs = await db.listCollection<TransactionDoc>("transactions");
      const monthTxs = txs.filter((t) => (t.data.date ?? "").startsWith(targetMonth));

      let ingresos = 0;
      let egresos = 0;
      let gastadoDesdeAhorros = 0;

      for (const { data } of monthTxs) {
        const amt = Number(data.amount ?? 0);
        if (data.type === "income") {
          ingresos += amt;
        } else if (data.type === "expense") {
          if (data.categoryId === "exp_retiro_ahorro" || data.savingsMovementId) {
            gastadoDesdeAhorros += amt;
          } else {
            egresos += amt;
          }
        }
      }

      return textResult({
        mes: targetMonth,
        cantidadMovimientos: monthTxs.length,
        ingresos,
        egresos,
        balanceNeto: ingresos - egresos,
        gastadoDesdeAhorros,
        totalGastado: egresos + gastadoDesdeAhorros,
      });
    },
  );

  server.tool(
    "listar_transacciones",
    "Lista transacciones recientes, con filtro opcional por mes (yyyy-MM) y tipo (income | expense).",
    {
      mes: z.string().regex(/^\d{4}-\d{2}$/).optional(),
      tipo: z.enum(["income", "expense"]).optional(),
      limite: z.number().int().min(1).max(100).default(20),
    },
    async ({ mes, tipo, limite }) => {
      const [txs, cats] = await Promise.all([
        db.listCollection<TransactionDoc>("transactions"),
        db.listCollection<CategoryDoc>("categories"),
      ]);

      const catMap = new Map(cats.map((c) => [c.id, c.data.name]));

      const filtered = txs
        .filter((t) => (!mes || (t.data.date ?? "").startsWith(mes)))
        .filter((t) => (!tipo || t.data.type === tipo))
        .sort((a, b) => (b.data.date ?? "").localeCompare(a.data.date ?? ""))
        .slice(0, limite)
        .map((t) => ({
          id: t.id,
          fecha: t.data.date,
          tipo: t.data.type,
          monto: t.data.amount,
          descripcion: t.data.description,
          categoria: catMap.get(t.data.categoryId) ?? t.data.categoryId,
        }));

      return textResult({ total: filtered.length, transacciones: filtered });
    },
  );

  server.tool(
    "registrar_transaccion",
    "Registra un nuevo ingreso o gasto en Cloud Firestore.",
    {
      tipo: z.enum(["income", "expense"]),
      monto: z.number().positive(),
      descripcion: z.string().min(1).max(200),
      categoryId: z.string().min(1).describe("ID de categoría (usa listar_categorias para verlas)."),
      fechaIso: z
        .string()
        .optional()
        .describe("Fecha ISO-8601 opcional (ej: 2026-12-12T18:00:00Z). Por defecto ahora."),
      fixedExpenseId: z.string().optional(),
      period: z.string().regex(/^\d{4}-\d{2}$/).optional(),
      desdeAhorros: z
        .boolean()
        .default(false)
        .describe("Si es true y tipo='expense', descuenta de Ahorros manteniendo la categoría."),
    },
    async ({ tipo, monto, descripcion, categoryId, fechaIso, fixedExpenseId, period, desdeAhorros }) => {
      const fecha = fechaIso ? new Date(fechaIso) : new Date();
      if (desdeAhorros && tipo === "expense") {
        const created = await createSavingsExpense({
          monto,
          descripcion,
          categoryId,
          fecha,
        });
        return textResult({
          mensaje: "Gasto registrado desde Ahorros correctamente.",
          movementId: created.movementId,
          transactionId: created.txId,
          monto: created.total,
        });
      }

      const now = new Date();
      const actor = env.DEFAULT_USER_ID || "mcp-assistant";
      const payload: Record<string, unknown> = {
        userId: actor,
        amount: round2(monto),
        description: descripcion.trim(),
        date: fecha,
        categoryId,
        type: tipo,
        createdAt: now,
        createdBy: actor,
      };
      if (fixedExpenseId) payload.fixedExpenseId = fixedExpenseId;
      if (period) payload.period = period;

      const created = await db.createDocument<TransactionDoc>("transactions", payload);
      return textResult({
        mensaje: "Transacción registrada correctamente.",
        id: created.id,
        transaccion: created.data,
      });
    },
  );

  server.tool(
    "registrar_transacciones_lote",
    "Registra múltiples ítems de una boleta/recibo en una sola llamada. Si se indica creditCardId, los registra como compras con tarjeta de crédito.",
    {
      items: z
        .array(
          z.object({
            tipo: z.enum(["income", "expense"]).default("expense"),
            monto: z.number().positive(),
            descripcion: z.string().min(1).max(200),
            categoryId: z.string().min(1),
            fechaIso: z.string().optional(),
          }),
        )
        .min(1)
        .max(30),
      fechaPorDefectoIso: z
        .string()
        .optional()
        .describe("Fecha ISO-8601 compartida (ej: fecha de la boleta) si los ítems no traen fecha propia."),
      creditCardId: z
        .string()
        .optional()
        .describe("ID de tarjeta de crédito (usa listar_tarjetas) si toda la boleta se pagó con tarjeta."),
      cuotas: z.number().int().min(1).max(48).default(1),
      desdeAhorros: z
        .boolean()
        .default(false)
        .describe("Si es true (y sin creditCardId), registra los gastos descontando de Ahorros."),
    },
    async ({ items, fechaPorDefectoIso, creditCardId, cuotas, desdeAhorros }) => {
      if (creditCardId && desdeAhorros) {
        throw new Error("Elige creditCardId o desdeAhorros, no ambos a la vez.");
      }
      const actor = env.DEFAULT_USER_ID || "mcp-assistant";
      const now = new Date();
      const defaultDate = fechaPorDefectoIso ? new Date(fechaPorDefectoIso) : now;

      let card: CreditCardDoc | null = null;
      if (creditCardId) {
        const cardDoc = await db.getDocument<CreditCardDoc>("credit_cards", creditCardId);
        if (!cardDoc) {
          throw new Error(`No existe la tarjeta de crédito con id '${creditCardId}'.`);
        }
        card = cardDoc.data;
      }

      const registradas: Array<{ id: string; descripcion: string; monto: number }> = [];

      for (const item of items) {
        const fecha = item.fechaIso ? new Date(item.fechaIso) : defaultDate;
        const monto = round2(item.monto);

        if (creditCardId && card && item.tipo === "expense") {
          const created = await createCardPurchase({
            cardId: creditCardId,
            card,
            montoTotal: monto,
            descripcion: item.descripcion,
            categoryId: item.categoryId,
            cuotas,
            fecha,
          });
          registradas.push({ id: created.purchaseId, descripcion: item.descripcion.trim(), monto });
        } else if (desdeAhorros && item.tipo === "expense") {
          const created = await createSavingsExpense({
            monto,
            descripcion: item.descripcion,
            categoryId: item.categoryId,
            fecha,
          });
          registradas.push({ id: created.txId, descripcion: item.descripcion.trim(), monto });
        } else {
          const created = await db.createDocument<TransactionDoc>("transactions", {
            userId: actor,
            amount: monto,
            description: item.descripcion.trim(),
            date: fecha,
            categoryId: item.categoryId,
            type: item.tipo,
            createdAt: now,
            createdBy: actor,
          });
          registradas.push({ id: created.id, descripcion: item.descripcion.trim(), monto });
        }
      }

      return textResult({
        mensaje: `Se registraron ${registradas.length} transacciones.`,
        conTarjeta: Boolean(creditCardId),
        desdeAhorros,
        registradas,
      });
    },
  );

  server.tool(
    "listar_tarjetas",
    "Lista las tarjetas de crédito registradas en credit_cards con su día de cierre y vencimiento.",
    {},
    async () => {
      const cards = await db.listCollection<CreditCardDoc>("credit_cards");
      return textResult({
        tarjetas: cards
          .filter((c) => c.data.active !== false)
          .map((c) => ({
            id: c.id,
            nombre: c.data.name,
            diaCierre: c.data.closingDay,
            diaPago: c.data.dueDay,
          })),
      });
    },
  );

  server.tool(
    "registrar_compra_tarjeta",
    "Registra una compra con tarjeta de crédito (crea el registro en credit_card_purchases y su transacción vinculada en transactions).",
    {
      creditCardId: z.string().min(1).describe("ID de la tarjeta (usa listar_tarjetas)."),
      montoTotal: z.number().positive(),
      descripcion: z.string().min(1).max(200),
      categoryId: z.string().min(1).describe("ID de categoría (usa listar_categorias)."),
      cuotas: z.number().int().min(1).max(48).default(1),
      fechaIso: z.string().optional(),
      firstBillingMonth: z
        .string()
        .regex(/^\d{4}-\d{2}$/)
        .optional()
        .describe("Mes de primera cuota (yyyy-MM). Si se omite, se calcula según el día de cierre."),
    },
    async ({ creditCardId, montoTotal, descripcion, categoryId, cuotas, fechaIso, firstBillingMonth }) => {
      const cardDoc = await db.getDocument<CreditCardDoc>("credit_cards", creditCardId);
      if (!cardDoc) {
        throw new Error(`No existe la tarjeta de crédito con id '${creditCardId}'.`);
      }

      const fecha = fechaIso ? new Date(fechaIso) : new Date();
      const created = await createCardPurchase({
        cardId: creditCardId,
        card: cardDoc.data,
        montoTotal,
        descripcion,
        categoryId,
        cuotas,
        fecha,
        firstBillingMonth,
      });

      return textResult({
        mensaje: "Compra con tarjeta registrada correctamente.",
        purchaseId: created.purchaseId,
        transactionId: `${created.purchaseId}_tx`,
        tarjeta: cardDoc.data.name,
        montoTotal: created.total,
        cuotas,
        montoCuota: created.installmentAmount,
        primeraCuotaMes: created.billingMonth,
      });
    },
  );

  server.tool(
    "listar_categorias",
    "Lista las categorías disponibles para clasificar ingresos o gastos.",
    {
      tipo: z.enum(["income", "expense"]).optional(),
    },
    async ({ tipo }) => {
      const cats = await db.listCollection<CategoryDoc>("categories");
      const filtered = cats
        .filter((c) => !tipo || c.data.type === tipo)
        .map((c) => ({ id: c.id, nombre: c.data.name, tipo: c.data.type }));
      return textResult({ categorias: filtered });
    },
  );

  server.tool(
    "listar_prestamos",
    "Lista préstamos otorgados (granted) o recibidos (received), filtrables por estado.",
    {
      estado: z.enum(["active", "completed"]).optional(),
    },
    async ({ estado }) => {
      const loans = await db.listCollection<LoanDoc>("loans");
      const filtered = loans
        .filter((l) => !estado || l.data.status === estado)
        .map((l) => ({
          id: l.id,
          persona: l.data.targetPerson,
          tipo: l.data.type,
          estado: l.data.status,
          montoInicial: l.data.amount,
          saldoPendiente: l.data.balance,
        }));
      return textResult({ prestamos: filtered });
    },
  );

  server.tool(
    "listar_gastos_fijos",
    "Lista los gastos fijos activos y muestra cuáles ya fueron pagados en el mes (yyyy-MM).",
    {
      mes: z.string().regex(/^\d{4}-\d{2}$/).optional(),
    },
    async ({ mes }) => {
      const targetMonth = mes ?? currentMonth();
      const [fixed, txs] = await Promise.all([
        db.listCollection<FixedExpenseDoc>("fixed_expenses"),
        db.listCollection<TransactionDoc>("transactions"),
      ]);

      const paidIds = new Set(
        txs
          .filter((t) => t.data.fixedExpenseId && t.data.period === targetMonth)
          .map((t) => t.data.fixedExpenseId as string),
      );

      const items = fixed
        .filter((f) => f.data.active !== false)
        .map((f) => ({
          id: f.id,
          nombre: f.data.name,
          montoEsperado: f.data.expectedAmount,
          diaVencimiento: f.data.dayOfMonth,
          pagadoEnMes: paidIds.has(f.id),
        }));

      return textResult({ mes: targetMonth, gastosFijos: items });
    },
  );

  server.tool(
    "resumen_ahorros",
    "Calcula el saldo actual de la bolsa de ahorros y muestra los últimos movimientos.",
    {
      limite: z.number().int().min(1).max(50).default(10),
    },
    async ({ limite }) => {
      const movements = await db.listCollection<SavingsMovementDoc>("savings_movements");
      let saldo = 0;
      for (const { data } of movements) {
        const amt = Number(data.amount ?? 0);
        saldo += data.type === "deposit" ? amt : -amt;
      }

      const recientes = [...movements]
        .sort((a, b) => (b.data.date ?? "").localeCompare(a.data.date ?? ""))
        .slice(0, limite)
        .map((m) => ({
          id: m.id,
          fecha: m.data.date,
          tipo: m.data.type,
          monto: m.data.amount,
          descripcion: m.data.description,
        }));

      return textResult({ saldoActual: saldo, movimientosRecientes: recientes });
    },
  );

  return server;
}
