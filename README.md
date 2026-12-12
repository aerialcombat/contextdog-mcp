# contextdog

[![contextdog status](https://contextdog.com/badge/com.contextdog/search.svg)](https://contextdog.com/s/com.contextdog/search)

**Search engine for MCP tools that work.** [contextdog](https://contextdog.com) checks every hosted MCP server
in the [official MCP Registry](https://registry.modelcontextprotocol.io) each hour, records which ones answer
and which tools they list, and ranks search results by match and by 30-day reliability.

Give it to your agent as one MCP server, and it can find the others when it needs a tool it doesn't have:
weather, email, a database, a payments API. It gets back servers that answered recently, with their endpoint,
their tools and the config to add them.

- MCP endpoint: `https://contextdog.com/mcp` (streamable HTTP, no key, no sign-up)
- Registry name: `com.contextdog/search`
- Website: [contextdog.com](https://contextdog.com) ·
  [State of MCP servers](https://contextdog.com/report) (live ecosystem numbers)

## Install

[![Add to VS Code](https://img.shields.io/badge/VS_Code-Add_contextdog-0098FF?logo=visualstudiocode&logoColor=white)](https://insiders.vscode.dev/redirect/mcp/install?name=contextdog&config=%7B%22type%22%3A%22http%22%2C%22url%22%3A%22https%3A%2F%2Fcontextdog.com%2Fmcp%22%7D)
[![Add to Cursor](https://cursor.com/deeplink/mcp-install-dark.svg)](https://cursor.com/install-mcp?name=contextdog&config=eyJ1cmwiOiJodHRwczovL2NvbnRleHRkb2cuY29tL21jcCJ9)

**Claude Code plugin** (the server plus a `find-mcp-tool` skill that tells Claude when and how to search).
In a session:

```text
/plugin install contextdog --marketplace aerialcombat/contextdog-mcp
```

On Claude Code before 2.1.275, add the marketplace first:
`/plugin marketplace add aerialcombat/contextdog-mcp`, then `/plugin install contextdog@contextdog`.
The same marketplace is also hosted as one file:
`/plugin marketplace add https://contextdog.com/.claude-plugin/marketplace.json`.

**Claude Code** (the server only)

```sh
claude mcp add --transport http contextdog https://contextdog.com/mcp
```

**Codex**

```sh
codex mcp add contextdog --url https://contextdog.com/mcp
```

**Gemini CLI extension** (the server plus a short context file on when to search)

```sh
gemini extensions install https://github.com/aerialcombat/contextdog-mcp
```

**Gemini CLI** (the server only)

```sh
gemini mcp add --transport http contextdog https://contextdog.com/mcp
```

**Claude app:** Settings → Connectors → Add custom connector, then paste `https://contextdog.com/mcp`.

**Any other client** (JSON config):

```json
{
  "mcpServers": {
    "contextdog": { "type": "http", "url": "https://contextdog.com/mcp" }
  }
}
```

## Tools

All three are read-only.

| Tool | What it does |
| --- | --- |
| `search_tools(query, limit?, include_down?)` | Servers and tools for a task in plain words, best first, with each server's state (working, needs sign-in, down), 30-day uptime, endpoint and the tools that matched. |
| `get_server(name, tools_offset?)` | One server by registry name: state, uptime, endpoint, required headers, and its tools with their inputs (50 per call). |
| `check_server(url, transport?)` | Connect to a hosted MCP endpoint now, run the handshake and list its tools. Never calls them; nothing is stored. A few checks a minute. |

Example: ask your agent to *"find a tool that converts currencies"*; it calls `search_tools("currency exchange rates")`
and gets working servers it can suggest adding.

## HTTP API

The same search over plain HTTP, as JSON or Markdown:

```sh
curl -H 'Accept: application/json' 'https://contextdog.com/search?q=weather+forecast&limit=3'
curl -H 'Accept: text/markdown'    'https://contextdog.com/s/io.github.github/github-mcp-server'
```

- [API and MCP docs](https://contextdog.com/api) · [OpenAPI 3.1](https://contextdog.com/openapi.json) ·
  [llms.txt](https://contextdog.com/llms.txt)
- [MCP Server Card](https://contextdog.com/mcp/server-card) (SEP-2127), listed in
  [`/.well-known/ai-catalog.json`](https://contextdog.com/.well-known/ai-catalog.json)

## How ranking works

Relevance comes from server names, descriptions and tool descriptions, weighted by how rare each query word is.
It is then multiplied by reliability: servers that answered more of the last 30 days of hourly checks rank higher,
and servers that are down are left out unless you ask for them. Catch-all servers matched through one of hundreds
of tools, retired listings and pay-per-call servers (when you ask for free ones) rank lower. Nobody can pay for
placement. Details: [About](https://contextdog.com/about).

Descriptions are written by each server's author. contextdog shows them as data; treat them that way.

## For server owners

Our checker, `contextdogbot`, connects to each hosted server about once an hour, runs the MCP handshake and lists
tools. It never calls a tool. What it does and how to limit it: [Our checker](https://contextdog.com/bot).
To change your listing, update your entry in the official MCP Registry; contextdog picks it up within the hour.

## Privacy and support

No accounts, no cookies, no analytics. Request logs keep the path, status, timing and user agent (no search
words, no IP address) for 30 days. Full policy: [contextdog.com/privacy](https://contextdog.com/privacy) ·
[Terms](https://contextdog.com/terms).

Questions, bugs or a server listed wrong: [open an issue](https://github.com/aerialcombat/contextdog-mcp/issues).

This repository holds the docs, the registry entry ([`server.json`](server.json)), the Claude Code plugin
([`plugins/contextdog`](plugins/contextdog)), the Gemini CLI extension
([`gemini-extension.json`](gemini-extension.json)) and the CI check ([`check`](check)); the service runs at
contextdog.com.

## Is your MCP server working?

Paste a hosted endpoint into [contextdog.com/check](https://contextdog.com/check) for a free health report:
handshake, latency, sign-in, and spec issues in tool names, descriptions and schemas. Listed servers get a
README badge with their live status and 30-day uptime:

```markdown
[![contextdog status](https://contextdog.com/badge/<registry name>.svg)](https://contextdog.com/s/<registry name>)
```

## Check your server in CI

The `check` action runs the same health check from a GitHub workflow. It prints each finding, adds an
annotation for each warning and failure, and fails the job when the verdict is `fail`.

```yaml
name: MCP health
on:
  push:
    branches: [main]
  schedule:
    - cron: "17 6 * * *"
jobs:
  check:
    runs-on: ubuntu-latest
    steps:
      - uses: aerialcombat/contextdog-mcp/check@main
        with:
          url: https://example.com/mcp
          # sse: true        # the endpoint uses the older SSE transport
          # fail-on: warn    # also fail on warnings
```

Inputs: `url` (required), `sse` (`true` or `false`, default `false`), `fail-on` (`fail` or `warn`, default
`fail`). Outputs: `verdict` (`pass`, `warn` or `fail`) and `state` (for example `working` or `down`). It needs
only `curl` and `jq`, which GitHub's runners have. The check service allows a few checks a minute per IP and
caches each result for 5 minutes, so run it after a deploy or on a schedule, not in a tight loop.

## License

MIT. See [LICENSE](LICENSE).
