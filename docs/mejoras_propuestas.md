# Propuestas de mejora — gestión de finanzas

> Fecha: 2026-11-30 · Revisión sobre el commit `657cf9b`
> Objetivo: que la app ayude a **manejar mejor las finanzas**, no solo a registrar movimientos.

---

## 0. Decisiones tomadas

| Tema | Decisión |
|------|----------|
| Consejo diario | **No.** Se reemplaza por un **análisis mensual** (al cerrar el mes) más uno **bajo demanda**. |
| Fondo de emergencia | **6 meses** de gasto de supervivencia (gastos fijos + básicos). |
| Orden de trabajo | **Primero gastos fijos**, después presupuesto por rubro, después ahorros, al final el consejo IA. |
| Datos disponibles | **Solo los datos que existen** desde que empezaron a registrar en la app. No hay historial de años anteriores, así que el análisis tiene que funcionar con pocos meses de datos. |

Pendientes de decisión: el enfoque de Cloud Function (requiere plan Blaze) y si se permite
leer Firestore para calibrar con datos reales.

---

## 1. Diagnóstico del consejo IA actual

Hoy el consejo se genera en `lib/data/repositories/ai_tip_repository.dart` a partir de
totales agregados. Produce consejos genéricos porque el modelo **no sabe qué ya está
comprometido ni qué se viene**. Con el nuevo enfoque (análisis mensual) varios de estos
puntos se reemplazan, pero conviene tenerlos claros:

| # | Problema | Dónde | Efecto |
|---|----------|-------|--------|
| 1 | **Falta contexto de compromisos.** El prompt no sabe qué gastos son fijos, cuánto vence ni qué queda por pagar. | `ai_tip_repository.dart` (`_buildPrompt`) | Consejos genéricos del tipo "reduce comida". |
| 2 | **Se genera a los 2 s del login**, aunque Firestore quizá no haya respondido. | `lib/main.dart:145` | Si los datos llegan tarde, el consejo sale vacío o parcial y queda **cacheado 2 días**. |
| 3 | **Enero–marzo pierden historial.** `allTransactions` solo tiene el año actual en memoria. | `transaction_cubit.dart:155` | **No urgente hoy**, porque no hay datos de años anteriores. Se resuelve cuando existan. |
| 4 | **Período de 2 días, no diario.** `_currentPeriodId` agrupa de a 2 días. | `ai_tip_repository.dart:39`, `ai_tip_banner.dart:6` | Ya no aplica con el análisis mensual. |
| 5 | **Los retiros de Ahorros cuentan como gasto** en el prompt. | `ai_tip_repository.dart:181` y `:304` | El análisis puede decir que gastaron más de lo real. |
| 6 | **Los errores se ocultan.** Si Gemini falla, el banner no muestra nada. | `ai_tip_banner.dart` | El usuario no sabe si hubo error o no hay consejo. |
| 7 | **El consejo no tiene acción ni seguimiento.** | `ai_tip_state.dart`, `ai_tip_banner.dart` | Nada se mide ni mejora con el tiempo. |
| 8 | **La API key de Gemini queda en el bundle web.** | `ai_tip_repository.dart` (`_apiKey`), `deploy.ps1` | Cualquiera puede leerla en el JS. Mitigación inmediata: restringirla por referrer. Solución: Cloud Function. |
| 9 | **Lógica de negocio en la capa de datos.** `_buildPrompt` calcula totales y porcentajes dentro de `data/`. | `ai_tip_repository.dart` | Difícil de probar y de reutilizar. |

---

## 2. Gastos fijos: primer paso

### 2.1 Situación actual

Ya existen categorías como `exp_alquiler`, `exp_luz`, `exp_agua`, `exp_internet`,
`exp_celular`, `exp_gas` y `exp_programas_ia`, pero **una categoría no dice cuánto se espera
pagar, cuándo vence ni si ya se pagó este mes**.

Como no hay historial, la lista de fijos **se carga a mano una sola vez**: la pareja anota sus
cuentas actuales (luz, agua, alquiler, celular, internet, suscripciones). Esa lista es la
base de todo lo que sigue.

### 2.2 Modelo: colección `fixed_expenses`

```
fixed_expenses/{id}
  name            String   "Luz", "Alquiler", "Celular"
  categoryId      String   "exp_luz"
  expectedAmount  Double   monto estimado mensual (puede variar, ej. luz)
  dayOfMonth      Int      día de vencimiento (1–31)
  frequency       String   "monthly" | "bimonthly" | "yearly"
  startMonth      String   "2026-01"
  endMonth        String?  null = sigue activo
  active          Bool
  createdBy, createdAt
```

### 2.3 Cómo se marca como pagado (sin duplicar datos)

Al pagar un fijo se crea una `TransactionEntity` de gasto con dos campos nuevos:

- `fixedExpenseId`: a qué fijo pertenece (mismo patrón que `loanId` y `savingsMovementId`).
- `period`: mes que cubre, ej. `"2026-11"`.

El estado se **calcula en memoria**: un fijo está *pagado* si existe una transacción con ese
`fixedExpenseId` y `period`. No hacen falta lecturas extra.

Si el monto real difiere del estimado (ej. luz de S/ 85 en vez de S/ 60), la transacción
guarda el monto real y la vista muestra "estimado vs. real".

### 2.4 Cuánto debería destinarse a gastos fijos

Este es el primer análisis que hace la app. Se calcula a partir de la lista de fijos y del
ingreso mensual de la pareja.

**Métricas:**

- `% fijos totales` = suma de fijos del mes / ingreso base.
- `% por rubro` = cada fijo agrupado (vivienda, servicios, comunicación, suscripciones).
- `fijos pendientes` = lo que falta pagar este mes.

**Ingreso base:**
- Con 3 o más meses de datos: promedio de esos meses.
- Con menos: el ingreso que la pareja declare como "ingreso esperado mensual". Así no hace
  falta esperar meses para empezar a analizar.
- Si el ingreso varía mucho (ventas, agendas, terapias), se muestra un aviso de
  "ingreso variable" y el análisis usa el promedio, no el mes puntual.

**Rangos orientativos** (referencias comunes de finanzas personales, no reglas fijas;
deben ser editables porque el costo de vida en Lima o provincia cambia mucho):

| Rubro | Rango orientativo (% del ingreso) | Nota |
|-------|-----------------------------------|------|
| Vivienda (alquiler o cuota) | hasta ~30 % | La referencia más conocida. Si supera 35 %, es la primera alerta. |
| Servicios básicos (luz, agua, gas) | ~5–10 % | Varía con el clima y el tamaño de la casa. |
| Comunicación (celular, internet) | ~3–6 % | Incluye planes de datos. |
| Suscripciones (programas, IA, streaming) | ~1–3 % | Suele crecer sin que se note. Buen candidato a revisar. |
| **Total fijos** | **~40–50 %** | Por encima de ~60 % el margen para alimentación, deudas y ahorro queda muy estrecho. |

**Qué muestra la app:**
- Cada rubro con su porcentaje y su rango, en verde, amarillo o rojo.
- El total de fijos y cuánto del ingreso queda libre después de pagarlos.
- Qué pasaría si baja un rubro específico: *"Si el celular baja de S/ 120 a S/ 60, liberan
  S/ 60 al mes, S/ 720 al año."*

**Regla de datos insuficientes:** con menos de 3 meses de registros, la app no compara con
el historial. Compara solo contra la lista de fijos y los rangos, y lo indica en pantalla.

### 2.5 Pantalla "Compromisos del mes"

- Lista de fijos con estado **Pagado / Pendiente / Vencido** y fecha de vencimiento.
- Total comprometido del mes frente al ingreso del mes.
- Resumen: "Te quedan S/ X por pagar este mes, vencen N el día D".
- Acceso desde Configuración (junto a Categorías) o como sección en Reportes.

### 2.6 Próximos vencimientos en el Dashboard

Tarjeta con lo que vence en los próximos 7 días: fijos pendientes **y** cuotas de préstamos
(`LoanEntity.dueDate` ya existe y hoy no alerta nada).

### 2.7 Más adelante

- **Detección de recurrentes:** si un gasto aparece en 3 meses seguidos con monto parecido,
  sugerir convertirlo en fijo. Requiere datos acumulados, así que va después.
- **Tarjetas de crédito:** `exp_tarjeta` no tiene saldo, fecha de corte, pago ni cuotas. Un
  modelo `credit_cards` permitiría mostrar esos compromisos junto a los fijos.

---

## 3. Presupuesto por rubro (segundo paso)

Una vez que los fijos están cargados, se define cuánto puede gastar la pareja en cada rubro
variable, usando los mismos rangos orientativos.

- Colección `budgets/{categoryId}` con `monthlyLimit`. El límite inicial sale de un porcentaje
  del ingreso base, que la pareja puede editar.
- Rubros variables a presupuestar: alimentación (~15–20 %), transporte (~5–10 %),
  entretenimiento y otros (~5–10 %).
- Barra de progreso por rubro en el Dashboard o en Reportes. Alerta al 80 % y al 100 %.
- Todo se calcula en memoria, sin lecturas extra.

**Proyección de fin de mes:**

```
saldo proyectado = saldo actual
                   − fijos pendientes del mes
                   − presupuesto restante de rubros variables (opcional)
```

Y un ritmo de gasto: *"Llevas S/ X en alimentación; a este ritmo cierras en S/ Y (límite S/ Z)."*

---

## 4. Ahorros (tercer paso)

Son tres preguntas distintas y se responden en este orden.

### 4.1 ¿Estoy ahorrando bien?

- **Tasa de ahorro mensual** = (ingreso − gasto operativo) / ingreso, promediada.
  Los retiros de Ahorros **no** cuentan como gasto operativo.
- **Consistencia:** cuántos meses seguidos hubo aporte.
- **Saldo neto de ahorros:** depósitos − retiros en el período. Si retiraron más de lo que
  depositaron, el análisis lo dice.

### 4.2 ¿Tengo cubierta la emergencia?

Esta es la primera meta a cumplir y se define con una fórmula clara:

```
gasto de supervivencia = gastos fijos del mes
                         + promedio mensual de alimentación y transporte (últimos 3 meses)

meta de emergencia = 6 × gasto de supervivencia
meses cubiertos    = saldo de emergencia / gasto de supervivencia
```

- Se necesita que el saldo destinado a emergencia esté identificado. Propuesta: una meta
  llamada "Emergencia" dentro del módulo de Ahorros (ver 4.4).
- Si los meses cubiertos son menores a 6, la recomendación es **seguir aportando a
  emergencia**, no invertir ni comprometer ese dinero.
- Mientras la emergencia esté incompleta, el análisis no sugiere ningún uso del excedente.

### 4.3 ¿Puedo usar o invertir el excedente?

Solo se analiza cuando la emergencia está completa (6 meses cubiertos):

- **Metas con fecha:** cuánto aportar al mes para llegar a un objetivo. Ej. *"Para
  S/ 6 000 en 12 meses necesitan S/ 500 al mes, sin contar rendimientos."*
- **Excedente disponible:** monto que ya no se necesita para emergencia ni para metas a
  corto plazo.
- **Inversión:** la app explica conceptos (plazo, liquidez, riesgo, inflación). **No recomienda
  productos específicos.** Si quieren invertir, lo sensato es consultar a un asesor registrado
  ante la SBS o la SMV. Los rendimientos nunca están garantizados.

### 4.4 Cambios en el módulo de Ahorros

**Prioridad alta: implementada y compilando (`flutter analyze` sin errores nuevos):**
- Selector de fecha en depósito, retiro, dividir ingreso y edición (no permite fechas
  futuras; conserva la hora original).
- Al cambiar la fecha de un retiro o de un ingreso dividido, se actualiza también la
  transacción vinculada.
- El retiro no puede superar el saldo disponible, y la edición no puede dejar el saldo
  en negativo.
- Alta (depósito/retiro/dividir), edición y borrado escriben movimiento y transacción en un
  solo `WriteBatch`.
- La edición ya no depende de tener la transacción en memoria: actualiza solo los campos
  que cambian (monto, descripción, fecha).

**Pendiente (prioridad media y baja):**
- Metas con **nombre, monto objetivo y fecha**, incluida la meta fija "Emergencia".
- Progreso de cada meta en `SavingsPage`.
- El análisis de ahorros se muestra **solo dentro de `SavingsPage`**, detrás del PIN. Así
  respeta la decisión de no mostrar el saldo sin querer.

---

## 5. Análisis mensual con IA (cuarto paso)

El consejo IA se convierte en un **análisis mensual** que se genera al cerrar cada mes, más un
botón "Analizar ahora" para hacerlo cuando quieran. Trabaja en tres capas:

**Capa 1: datos desde Firestore.** Lee `transactions`, `fixed_expenses`, `budgets`,
`savings_movements` y `loans`, solo lo que existe.

**Capa 2: cálculos en código.** Una clase pura en `domain/`, por ejemplo `FinanceAnalyzer`,
produce un resumen con las métricas de las secciones 2 a 4 (% por rubro, tasa de ahorro,
meses de emergencia, cuotas de deuda, progreso de metas). Es testeable sin Firebase. La IA
no hace ninguna cuenta.

**Capa 3: redacción con Gemini.** Recibe el resumen en JSON y lo redacta. El prompt le exige
citar solo cifras que estén en el JSON. El resultado se guarda en `financial_analysis/{yyyy-MM}`
para que los dos vean el mismo análisis sin volver a llamar a la API.

Formato de salida:

```json
{
  "resumen": "Este mes destinaron 52 % del ingreso a fijos, 7 pp arriba del rango.",
  "hallazgos": [
    { "rubro": "vivienda", "valor": "38 %", "referencia": "hasta 30 %", "estado": "alto" }
  ],
  "recomendaciones": [
    { "accion": "Revisar suscripciones", "impacto_mensual": "S/ 45", "prioridad": "alta" }
  ],
  "emergencia": { "meses_cubiertos": 2.5, "meta": 6 },
  "aviso": "Orientativo. No es asesoría financiera personalizada."
}
```

**Llamada a Gemini desde una Cloud Function.** Así la API key sale del bundle web (problema 8).
Requiere plan Blaze en Firebase. Pendiente de confirmar.

**Privacidad:** el resumen que sale hacia Gemini contiene solo porcentajes y totales. Nunca
descripciones de transacciones ni nombres de personas.

---

## 6. Alertas y recordatorios

| Opción | Qué da | Costo |
|--------|--------|-------|
| **A. Tarjeta "Próximos vencimientos" en el Dashboard** | Ver lo que vence sin salir de la app. | Bajo. Primero. |
| **B. Badge en Configuración / Préstamos** | Aviso visual si hay algo vencido. | Muy bajo. |
| **C. Notificaciones push (PWA)** | Aviso en el celular antes del vencimiento. | Alto: requiere FCM, service worker y permiso del navegador. |

---

## 7. Registro más rápido (UX)

- **Plantillas o atajos**: "Pagar luz" con el último monto y la categoría ya llenos.
- **Repetir última transacción** de una categoría.
- **Etiquetas o notas** además de la descripción.
- **Filtros avanzados** (ya en roadmap): categoría, tipo y rango de fechas.
- **Conciliación**: registrar el saldo real de la cuenta y mostrar la diferencia con el calculado.

---

## 8. Deuda técnica y seguridad

1. **Lista blanca de correos expuesta en el bundle.** `lib/core/utils/auth_constants.dart:11`
   tiene un fallback `hardcodedWhitelist` con los correos en texto plano. Contradice la
   decisión del roadmap. Las reglas de Firestore sí validan en servidor, así que el riesgo real
   es menor, pero conviene quitar el fallback.
2. **API key de Gemini en el cliente.** Ver problema 8 de la sección 1.
3. **Test de ejemplo que no prueba la app.** `test/widget_test.dart` es el contador por defecto
   de Flutter y busca un `0` que la app no muestra. No lo ejecuté; probablemente falla.
4. **Duplicación de categorías de préstamo** (`exp_prestamo`, `inc_prestamo`, `inc_devolucion`)
   en `ai_tip_repository.dart` (dos veces), `add_transaction_dialog.dart` y `loans_page.dart`.
   Conviene una constante única.
5. **Extraer `FinanceAnalyzer` en `domain/`.** Lo usan el análisis, los reportes, los
   presupuestos y los fijos. Sin Firebase, se puede probar.
6. **Escritura con `set` sin transacción** en `_saveTip`. Dos usuarios que generen el consejo a
   la vez pueden pisar `seenBy`. `SetOptions(merge: true)` lo evita.
7. **Sin pruebas de la lógica financiera.** Prioridad: `FinanceAnalyzer` (totales, % por rubro,
   meses de emergencia, regla de datos insuficientes).

---

## 9. Orden de trabajo

**Paso 1: gastos fijos** (implementado; falta prueba visual en la app)
- Análisis de fijos frente al ingreso (sección 2.4): ingreso base = promedio de los últimos 3 meses
  con ingreso de trabajo (sin devoluciones ni préstamos), % total y por rubro contra los rangos,
  y aviso de ingreso variable si el mayor y el menor difieren más de 30 %. Lógica en
  `lib/domain/services/fixed_budget_analysis.dart`; se muestra en Configuración → "Análisis de fijos"
  (pantalla `fixed_budget_page.dart`), no en "Compromisos del mes".
  Los rangos están en código (no editables todavía).
- Modelo `fixed_expenses`, carga inicial manual y CRUD en Configuración.
- Montos variables: el monto es referencia; la referencia efectiva es el promedio de los últimos 3 pagos.
- Campos `fixedExpenseId` y `period` en transacciones.
- Pantalla "Compromisos del mes" y tarjeta de próximos vencimientos en el Dashboard.
- Análisis de % de fijos frente a los rangos (sección 2.4).

**Paso 2: presupuesto por rubro**
- `budgets/{categoryId}` con barras de progreso y alertas al 80 % y 100 %.
- Proyección de saldo a fin de mes.

**Paso 3: ahorros**
- Metas con nombre, monto y fecha, incluida "Emergencia".
- Tasa de ahorro, meses de emergencia y metas con fecha (sección 4).

**Paso 4: análisis mensual con IA**
- `FinanceAnalyzer` con pruebas unitarias.
- Cloud Function para llamar a Gemini (sustituye el consejo diario).
- Guardado en `financial_analysis/{yyyy-MM}` y botón "Analizar ahora".

**Arreglos rápidos que se pueden hacer en cualquier momento:**
- Quitar el fallback de correos en `auth_constants.dart`.
- Restringir la API key de Gemini por referrer, mientras no esté la Cloud Function.
- Corregir el test de ejemplo.

**Más adelante:**
- Detección de recurrentes, tarjetas de crédito con cuotas, notificaciones push.

---

## 10. Pendientes para continuar

1. **Plan Blaze** en Firebase, para la Cloud Function.
2. **Acceso de lectura a Firestore** a través del plugin de Firebase, si quieren que calibre
   con datos reales. Es información financiera privada, así que necesito que lo autoricen
   explícitamente.
3. **Lista inicial de fijos.** Cuando empiecen el Paso 1, la pareja anota sus cuentas actuales.
