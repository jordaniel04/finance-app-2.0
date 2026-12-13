# Cómo funciona el MCP e Integración con ChatGPT

Esta guía explica el flujo completo entre **ChatGPT**, **Cloudflare Workers** y **Cloud Firestore**, junto con los pasos exactos para desplegarlo y conectarlo.

---

## 1. ¿Cómo funciona por dentro?

```text
ChatGPT (Nube)
   │  HTTPS POST /mcp  (Header: Authorization: Bearer <MCP_AUTH_TOKEN>)
   ▼
Cloudflare Worker (finance-app-mcp)
   │  1. Valida el Bearer token
   │  2. Lee el tool call MCP (ej: resumen_mensual)
   │  3. Firma JWT RS256 con la Service Account (Web Crypto)
   │  4. Obtiene access_token de Google OAuth2 (cacheado ~1h)
   ▼
Cloud Firestore REST API (proyecto: financeapp2-3fecd)
   │  Lee o escribe en transactions / loans / fixed_expenses / savings_movements
   ▼
Respuesta JSON-RPC MCP ──▶ ChatGPT interpreta los datos y te responde
```

- **Protocolo:** MCP sobre **Streamable HTTP** (`/mcp`), sin sesiones persistentes en memoria.
- **Autenticación doble:**
  1. ChatGPT → Cloudflare Worker: protegida con `MCP_AUTH_TOKEN`.
  2. Cloudflare Worker → Google Cloud Firestore: autenticada con la *Service Account* de Firebase.

---

## 2. Pasos para ponerlo en marcha

### Paso 1: Descargar la Service Account de Firebase
1. Entra a [Firebase Console](https://console.firebase.google.com/) y abre el proyecto **`financeapp2-3fecd`**.
2. Ve a **Configuración del proyecto** (ícono de engranaje) → pestaña **Cuentas de servicio**.
3. Haz clic en **Generar nueva clave privada** y guarda el archivo `.json` descargado (no lo subas a Git).
4. Convierte el contenido del JSON a **una sola línea** (puedes usar PowerShell):
   ```powershell
   (Get-Content .\ruta-al-archivo.json -Raw | ConvertFrom-Json | ConvertTo-Json -Compress)
   ```
   Copia esa línea resultante.

### Paso 2: Generar un token secreto para tu MCP
Genera una clave larga aleatoria (en PowerShell):
```powershell
-join ((1..32) | ForEach-Object { '{0:x2}' -f (Get-Random -Maximum 256) })
```
Guarda ese valor; será tu `MCP_AUTH_TOKEN`.

### Paso 3 (Opcional): Probar en tu PC antes de subir
1. En `mcp-server/`, copia `.dev.vars.example` como `.dev.vars`.
2. Pega tu JSON en `FIREBASE_SERVICE_ACCOUNT_JSON` y tu token en `MCP_AUTH_TOKEN`.
3. Ejecuta:
   ```powershell
   cd mcp-server
   npm run dev
   ```
4. Verifica en el navegador o con `curl`: `http://localhost:8787/health` debe responder `{"ok":true,...}`.

### Paso 4: Desplegar gratis en Cloudflare Workers
1. Inicia sesión en Cloudflare (cuenta gratuita, sin tarjeta):
   ```powershell
   cd mcp-server
   npx wrangler login
   ```
2. Sube los dos secretos cifrados a Cloudflare:
   ```powershell
   npx wrangler secret put FIREBASE_SERVICE_ACCOUNT_JSON
   npx wrangler secret put MCP_AUTH_TOKEN
   ```
   *(Pega cada valor cuando la terminal te lo pida).*
3. Despliega el Worker:
   ```powershell
   npm run deploy
   ```
4. Al terminar, Wrangler imprimirá tu URL pública, por ejemplo:
   `https://finance-app-mcp.<tu-subdominio>.workers.dev`
   Tu endpoint MCP será:
   `https://finance-app-mcp.<tu-subdominio>.workers.dev/mcp`

---

## 3. Cómo integrarlo en ChatGPT

1. Abre **ChatGPT** → **Configuración** → **Aplicaciones y conectores** (o **Conectores / Modo desarrollador** según tu plan).
2. Selecciona **Crear / Agregar conector MCP**.
3. Completa los campos:
   - **Nombre:** `Finance App`
   - **URL del servidor MCP:** `https://finance-app-mcp.<tu-subdominio>.workers.dev/mcp`
   - **Autenticación:** `Bearer Token` (o cabecera `Authorization: Bearer <MCP_AUTH_TOKEN>`) e ingresa el token que generaste en el Paso 2.
4. Guarda y habilita el conector en un chat nuevo.

### Ejemplos de prompts que ya puedes usar en ChatGPT
- *"¿Cuánto llevo gastado este mes y cómo va mi balance?"* (`resumen_mensual`)
- *"Muéstrame mis últimos 10 gastos de diciembre"* (`listar_transacciones`)
- *"¿Qué gastos fijos me faltan por pagar este mes?"* (`listar_gastos_fijos`)
- *"Registra un gasto de 45.50 en comida por almuerzo"* (`listar_categorias` + `registrar_transaccion`)
- *"¿Cuánto tengo acumulado en ahorros?"* (`resumen_ahorros`)
