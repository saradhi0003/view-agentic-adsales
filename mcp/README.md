# View MCP server

Python MCP server for the fictional View ad-sales repo. See the repository README for the architecture, the guardrails, and how to run the buyer-agent demo.

```bash
uv sync --extra dev
uv run view-mcp          # stdio server
uv run view-buyer        # negotiates against the local CSV backend
uv run pytest
```

`VIEW_BACKEND=local` reads `data/csv` and needs no Salesforce org. `VIEW_BACKEND=salesforce` uses the variables in the repo `.env.example`.

The `ask_view` tool answers buyer-safe free-form questions (public list CPM, flight pacing, Net 30). It never returns floor CPM or internal playbooks.
