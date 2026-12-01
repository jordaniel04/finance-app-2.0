# Esquema de Base de Datos (Cloud Firestore)

Diseño escalable y tipado para la gestión de finanzas bipersonales bajo Clean Architecture.

## Colecciones y Atributos

### 1. `users` (Colección de Perfiles)
- `uid` (String): ID único de Firebase Auth.
- `email` (String): Correo electrónico (validado contra whitelist).
- `displayName` (String): Nombre legible.
- `photoUrl` (String): URL de imagen de perfil.
- `metadata` (Map): 
  - `lastLogin` (Timestamp)
  - `role` (String: 'owner' | 'contributor')

### 2. `transactions` (Flujo de Caja)
- `userId` (String): Dueño del movimiento.
- `amount` (Double): Valor absoluto del movimiento.
- `description` (String): Concepto del gasto/ingreso.
- `date` (Timestamp): Fecha del registro.
- `categoryId` (String): Referencia a la categoría.
- `type` (String): `income` | `expense`.
- `loanId` (String, Opcional): Referencia si el movimiento pertenece al pago de un préstamo.
- `fixedExpenseId` (String, Opcional): gasto fijo al que pertenece el pago (ver "Gastos fijos").
- `period` (String, Opcional): mes que cubre un pago de gasto fijo, `yyyy-MM`.

### 3. `categories` (Categorización)
- `userId` (String | null): Propietario o `null` para globales.
- `name` (String): Nombre visual.
- `iconCode` (Int): Punto de código de MaterialIcons.
- `colorValue` (Int): Valor entero del color ARGB.
- `type` (String): `income` | `expense`.

### 4. `loans` (Balance de Activos/Pasivos)
- `userId` (String): Usuario que registra la deuda.
- `targetPerson` (String): Nombre del deudor/acreedor.
- `amount` (Double): Monto total inicial.
- `balance` (Double): Saldo pendiente actual.
- `type` (String): `granted` (Activo) | `received` (Pasivo).
- `status` (String): `active` | `completed`.

### 5. `savings_movements` (Ahorros — bolsa separada del flujo mensual)
- `type` (String): `deposit` | `withdrawal`.
- `amount` (Double): Monto del movimiento.
- `description` (String): Origen (depósito) o motivo (retiro, obligatorio en UI).
- `date` (Timestamp).
- `linkedTransactionId` (String, opcional): en un `withdrawal` o en un
  depósito creado por "Dividir ingreso", apunta a la `TransactionEntity`
  vinculada (ver más abajo).
- `createdBy` (String, opcional).
- `splitTotalAmount` (Double, opcional): monto total del ingreso original
  antes de dividir entre mes y ahorros. Presente solo si el depósito nació de
  "Dividir ingreso" — permite recalcular la transacción vinculada
  (`splitTotalAmount - amount`) cada vez que se edita este monto, sin que el
  usuario tenga que tocar los dos lados a mano.

### 6. `app_config/savings_pin` (documento único)
- `hash` (String): SHA-256 del PIN de acceso al módulo de Ahorros. Compartido
  entre ambos usuarios (mismo PIN para los 2).

## Índices Compuestos Requeridos
- `date` (DESC) -> Para el feed del Dashboard (query por año, sin filtro de `userId`).
- `status` (ASC) -> Para el listado de deudas activas.

## Dashboard y préstamos compartidos (sin filtro por `userId`)

Desde `36f9ef8` (fix: remove userId filter to show all transactions on shared dashboard),
las queries de `transactions` (`firebase_transaction_repository_impl.dart`) y `loans`
(`firebase_loan_repository_impl.dart`) **ya no filtran por `userId`** — devuelven todos
los documentos de la colección para cualquier usuario autenticado. El campo `userId` se
conserva solo como dato informativo/auditoría (`createdBy`), no como control de acceso.

El control de acceso real es la **whitelist de correos en tiempo de compilación**
(`auth_constants.dart` + `AuthCubit`), no las security rules por `userId`. Ver
[auth_logic.md](auth_logic.md).

## Ahorros: bolsa separada, oculta y sin filtrar el cálculo mensual

`transactions` ganó un campo opcional `savingsMovementId` (mismo patrón que
`loanId`). El flujo es intencionalmente asimétrico entre depósito y retiro:

- **Depósito** (`SavingsMovementType.deposit`): crea únicamente un
  `savings_movement`. **No toca `transactions` ni el Dashboard/Reportes** —
  el dinero jamás aparece como ingreso mensual. Se puede crear de dos formas:
  depósito directo desde `SavingsPage`, o "Mover a Ahorros" desde una
  transacción de ingreso ya existente en `AddTransactionDialog` (botón
  `Icons.savings_outlined` junto a Editar/Eliminar, visible solo si la
  transacción es un ingreso normal editable) — esto elimina la transacción
  original y crea el `savings_movement` en su lugar.
- **Retiro** (`SavingsMovementType.withdrawal`): crea **dos documentos a la
  vez** — un `savings_movement` de tipo `withdrawal` (resta del saldo de
  Ahorros) y una `TransactionEntity` de gasto normal con
  `categoryId: 'exp_retiro_ahorro'` y `savingsMovementId` seteado. Aparece en el
  listado del mes, pero **no** resta al saldo general ni suma a Egresos: se muestra aparte
  como "Gastado desde Ahorros" (Dashboard y Reportes), con un "Total gastado" que suma ambos.
  La lógica está en `lib/domain/services/month_summary.dart`. **Nunca se crea un
  ingreso** — evita el desbalance de ver un "ingreso fantasma" que no
  corresponde a dinero nuevo ganado ese mes.
- **Dividir ingreso**: tercera forma de crear un depósito, junto a directo y
  "Mover a Ahorros". Un solo formulario (`_SplitIncomeDialog`) pide el monto
  total y cuánto va a Ahorros; crea a la vez la transacción de ingreso por
  `total - montoAhorros` (visible en Dashboard) y el depósito por
  `montoAhorros` con `splitTotalAmount: total` (invisible en Dashboard).
  Editar después el monto del depósito recalcula sola la transacción
  vinculada para que la suma nunca se descuadre del total original.
- El módulo vive **dentro de Configuración** (no como tab propio del
  `MainShell`, para no ser visible/accesible de forma casual):
  `SettingsPage` → "Ahorros" → `SavingsPinGate` → `SavingsPage`, protegido
  por un **PIN de exactamente 4 dígitos** (hash SHA-256 en
  `app_config/savings_pin`), independiente del login de Google.
- La transacción de retiro es de solo lectura en `AddTransactionDialog`
  (mismo trato que las transacciones generadas por préstamos).
- Cada movimiento se puede **editar** (monto/descripción) o **eliminar**
  desde `SavingsPage` — eliminar un retiro también elimina su transacción
  vinculada, para no dejar gastos huérfanos en el Dashboard.
- Todos los montos (saldo total e historial) están **ocultos por defecto**
  (`••••••`) detrás de un único botón de ojo en el `AppBar` de la pantalla.

## Gastos fijos (`fixed_expenses`)

Lista de gastos que se repiten cada mes (luz, agua, celular, alquiler...). El monto es una
**referencia**: cada pago real puede ser distinto.

- `name` (String), `categoryId` (String, `exp_*`), `expectedAmount` (Double, monto aproximado).
- `dayOfMonth` (Int, 1–31): día de vencimiento; en meses cortos se usa el último día.
- `startMonth` (String, `yyyy-MM`), `endMonth` (String, opcional; null = vigente).
- `active` (Bool): inactivo no aparece en "Compromisos del mes", pero conserva su historial.
- `createdBy`, `createdAt`.

Un pago es una `transactions` normal de gasto con `fixedExpenseId` y `period`. Así entra al saldo
general y a los reportes, sin duplicarse. El estado del mes se calcula en memoria
(`lib/domain/services/fixed_expense_status.dart`):

- **Pagado**: existe un pago con ese `fixedExpenseId` y `period`.
- **Vencido**: no pagado y ya pasó el día de vencimiento.
- **Pendiente**: en cualquier otro caso.

Referencia efectiva para "lo que falta": promedio de los 3 pagos anteriores más recientes;
con menos de 2 pagos anteriores, se usa `expectedAmount`. Un pago más de 20 % arriba de esa
referencia se marca "Más alto de lo usual" (solo informativo).

Eliminar un gasto fijo borra solo la referencia: sus pagos se conservan como gastos normales.

## Políticas de Seguridad (Security Rules)
```javascript
match /transactions/{id} {
  allow read, write: if request.auth != null;
}
match /loans/{id} {
  allow read, write: if request.auth != null;
}
match /savings_movements/{id} {
  allow read, write: if request.auth != null;
}
match /app_config/{id} {
  allow read, write: if request.auth != null;
}
```

## Préstamos financiados desde Ahorros (`loans.fundedFromSavings`)

- `loans/{id}.fundedFromSavings` (Bool, default `false`): el préstamo sale de Ahorros y sus
  devoluciones vuelven a Ahorros. Los préstamos con `false` siguen el flujo del saldo general.
- Los movimientos de un préstamo financiado se derivan del documento del préstamo, con IDs
  determinísticos (escritos y borrados en un solo `WriteBatch`):
  - `savings_movements/{loanId}_out`: retiro por el monto prestado (sin transacción).
  - `savings_movements/{loanId}_pay_{paymentId}`: depósito con la parte de **capital** del pago.
  - `transactions/{loanId}_int_{paymentId}`: ingreso `inc_devolucion` con la parte de **interés**.
- Reparto capital/interés: capital primero, en el orden de `payments`
  (`lib/domain/services/loan_savings_allocator.dart`).
- `savings_movements.loanId` (String, opcional): movimientos de préstamo, de solo lectura en Ahorros.
- `transactions.loanId` y `transactions.savingsMovementId` ahora se guardan al crear (antes se
  descartaban; los préstamos anteriores no los tienen).
