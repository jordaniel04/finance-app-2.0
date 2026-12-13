# Finance App 2.0 — Remote MCP Server (Cloudflare Workers Free)

Servidor **MCP (Model Context Protocol)** remoto y gratuito sobre **Cloudflare Workers** conectado directamente a Cloud Firestore (`financeapp2-3fecd`) mediante la **Firestore REST API**.

## Herramientas disponibles

- `resumen_mensual` — Ingresos, egresos, balance neto y gasto desde ahorros (`yyyy-MM`).
- `listar_transacciones` — Movimientos recientes filtrables por mes y tipo.
- `registrar_transaccion` — Crea ingresos o gastos en `transactions`.
- `listar_categorias` — Lista las categorías disponibles en `categories`.
- `listar_prestamos` — Lista préstamos activos o completados (`loans`).
- `listar_gastos_fijos` — Lista gastos fijos activos y si ya están pagados en el mes.
- `resumen_ahorros` — Saldo actual y últimos movimientos de `savings_movements`.

---

## 1. Instalación

```bash
cd mcp-server
npm install
```

## 2. Obtener credenciales de Firebase (gratis)

1. Ve a **Firebase Console** → proyecto `financeapp2-3fecd` → **Configuración del proyecto** → **Cuentas de servicio**.
2. Haz clic en **Generar nueva clave privada** y descarga el archivo `.json`.
3. Convierte ese JSON a una sola línea (sin saltos de línea extra) para guardarlo como secreto.

## 3. Probar en local

Copia `.dev.vars.example` como `.dev.vars`, pega el JSON de tu Service Account y define un `MCP_AUTH_TOKEN`:

```bash
npm run dev
```

Tu servidor quedará disponible en `http://localhost:8787/mcp` (y `/health`).

## 4. Desplegar gratis en Cloudflare Workers

1. Inicia sesión en Cloudflare (plan Free, sin tarjeta):
   ```bash
   npx wrangler login
   ```
2. Sube los secretos de forma segura:
   ```bash
   npx wrangler secret put FIREBASE_SERVICE_ACCOUNT_JSON
   npx wrangler secret put MCP_AUTH_TOKEN
   ```
3. Despliega:
   ```bash
   npm run deploy
   ```

Cloudflare te dará una URL pública como:
`https://finance-app-mcp.<tu-subdominio>.workers.dev/mcp`

## 5. Conectar en ChatGPT

En **ChatGPT** (Configuración → Conectores / Modo desarrollador → Agregar servidor MCP):
- **URL del servidor:** `https://finance-app-mcp.<tu-subdominio>.workers.dev/mcp`
- **Autenticación:** Bearer Token (`MCP_AUTH_TOKEN`).
