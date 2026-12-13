# Implementación del Servidor MCP (`finance-app-mcp`)

Este documento detalla cómo se diseñó e implementó el servidor **MCP (Model Context Protocol)** remoto para `finance-app-2.0` dentro de la carpeta `mcp-server/`.

---

## 1. Decisiones técnicas clave

- **Cloudflare Workers (Plan Free):** Se eligió Workers en lugar de servidores tradicionales (Render/Koyeb) porque ofrece 100,000 peticiones/día gratuitas sin tarjeta de crédito y **sin *cold starts***, evitando *timeouts* cuando ChatGPT consulta el servidor.
- **Transporte sin estado (`WebStandardStreamableHTTPServerTransport`):** Se configuró `@modelcontextprotocol/sdk` con `sessionIdGenerator: undefined` en [index.ts](file:///c:/Info/JD/Proyectos/finance-app-2.0/mcp-server/src/index.ts). Esto permite ejecutar el MCP en Workers estándar sin necesidad de *Durable Objects*.
- **Firestore REST API + Web Crypto (`RS256`):** El SDK oficial `firebase-admin` depende de APIs de Node/gRPC no compatibles con el runtime ligero de Cloudflare Workers. En su lugar, [firestore.ts](file:///c:/Info/JD/Proyectos/finance-app-2.0/mcp-server/src/firestore.ts) firma un JWT `RS256` con `crypto.subtle`, lo intercambia por un token OAuth2 de Google (`https://oauth2.googleapis.com/token`) con caché en memoria por *isolate*, y consulta la **Firestore REST API v1**.

---

## 2. Estructura de archivos

```text
mcp-server/
├── package.json        # Dependencias (@modelcontextprotocol/sdk, zod, wrangler)
├── tsconfig.json       # Configuración TypeScript estricta (ES2022 / Bundler)
├── wrangler.jsonc      # Configuración del Worker y FIREBASE_PROJECT_ID
├── .dev.vars.example   # Plantilla de variables/secretos locales
├── README.md           # Guía rápida de comandos
└── src/
    ├── index.ts        # Punto de entrada HTTP, CORS, /health y auth Bearer en /mcp
    ├── firestore.ts    # Autenticación Google OAuth2 (JWT) y cliente Firestore REST
    └── server.ts       # Definición de McpServer y las 7 herramientas MCP
```

---

## 3. Seguridad

1. **Protección del endpoint `/mcp`:** [index.ts](file:///c:/Info/JD/Proyectos/finance-app-2.0/mcp-server/src/index.ts) valida la cabecera `Authorization: Bearer <MCP_AUTH_TOKEN>` cuando el secreto `MCP_AUTH_TOKEN` está configurado en Cloudflare. Si no coincide, responde `401 Unauthorized`.
2. **Credenciales fuera de Git:** `.dev.vars`, `node_modules/` y `.wrangler/` están excluidos en [.gitignore](file:///c:/Info/JD/Proyectos/finance-app-2.0/.gitignore). En producción los secretos viven cifrados en Cloudflare (`wrangler secret put`).
3. **Aislamiento de datos sensibles:** Ninguna herramienta expone `app_config/savings_pin` ni claves privadas.

---

## 4. Herramientas expuestas en `src/server.ts`

Todas las herramientas validan sus parámetros con `zod` y respetan las reglas de negocio de [firestore_schema.md](file:///c:/Info/JD/Proyectos/finance-app-2.0/docs/firestore_schema.md):

| Herramienta | Colecciones | Propósito |
| :--- | :--- | :--- |
| `resumen_mensual` | `transactions` | Calcula ingresos, egresos, balance neto y `gastadoDesdeAhorros` (`exp_retiro_ahorro` / `savingsMovementId`) de un mes `yyyy-MM`. |
| `listar_transacciones` | `transactions`, `categories` | Lista los últimos movimientos ordenados por fecha, resolviendo el nombre de cada categoría. |
| `registrar_transaccion` | `transactions` | Crea un documento `income` o `expense` (con soporte opcional para `fixedExpenseId` y `period`). |
| `listar_categorias` | `categories` | Devuelve las categorías disponibles filtrables por tipo. |
| `listar_prestamos` | `loans` | Lista préstamos otorgados (`granted`) o recibidos (`received`) y su saldo pendiente. |
| `listar_gastos_fijos` | `fixed_expenses`, `transactions` | Lista gastos fijos activos e indica si ya tienen un pago registrado en el mes consultado. |
| `resumen_ahorros` | `savings_movements` | Calcula el saldo total acumulado de ahorros y los movimientos recientes. |
