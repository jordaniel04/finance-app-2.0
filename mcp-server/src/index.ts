import { WebStandardStreamableHTTPServerTransport } from "@modelcontextprotocol/sdk/server/webStandardStreamableHttp.js";
import { Env } from "./firestore.js";
import { createFinanceMcpServer } from "./server.js";

const CORS_HEADERS: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization, mcp-session-id, mcp-protocol-version",
  "Access-Control-Expose-Headers": "mcp-session-id",
};

function withCors(response: Response): Response {
  const headers = new Headers(response.headers);
  for (const [k, v] of Object.entries(CORS_HEADERS)) {
    headers.set(k, v);
  }
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  });
}

function isAuthorized(request: Request, env: Env): boolean {
  const expected = env.MCP_AUTH_TOKEN?.trim();
  if (!expected) return true;
  const auth = request.headers.get("Authorization") ?? "";
  return auth === `Bearer ${expected}`;
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    const url = new URL(request.url);

    if (url.pathname === "/health" || url.pathname === "/") {
      return withCors(
        Response.json({
          ok: true,
          service: "finance-app-mcp",
          mcpEndpoint: "/mcp",
        }),
      );
    }

    const expected = env.MCP_AUTH_TOKEN?.trim();
    const isStandardPath = url.pathname === "/mcp";
    const isTokenPath = Boolean(expected && url.pathname === `/mcp/${expected}`);

    if (!isStandardPath && !isTokenPath) {
      return withCors(new Response("Not Found", { status: 404 }));
    }

    if (isStandardPath && !isAuthorized(request, env)) {
      return withCors(
        Response.json(
          { error: "No autorizado. Envía Authorization: Bearer <MCP_AUTH_TOKEN>." },
          { status: 401 },
        ),
      );
    }

    try {
      const transport = new WebStandardStreamableHTTPServerTransport({
        sessionIdGenerator: undefined,
      });
      const server = createFinanceMcpServer(env);
      await server.connect(transport);
      const response = await transport.handleRequest(request);
      return withCors(response);
    } catch (err) {
      const message = err instanceof Error ? err.message : "Error interno";
      return withCors(Response.json({ error: message }, { status: 500 }));
    }
  },
};
