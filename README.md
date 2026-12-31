# Cripoto-Live-

## CoinMarketCap data

The app reads cached USD quotes for BTC, ETH, and PAXG from `market_data.json`.
The scheduled GitHub Actions workflow refreshes this file hourly; the API key
is used only by the workflow and is not included in the APK.

## Local development

The repository does not include Flutter or generated JSON cache files. Install
the Python dependencies used by both data scripts, then run them from the
repository root:

```sh
python3 -m venv .venv
. .venv/bin/activate
python -m pip install -r requirements.txt
python signal_engine.py
cp .env.example .env
# Edit .env and set CMC_PRO_API_KEY=your_key
set -a
. ./.env
set +a
python fetch_market_data.py
```

`signal_engine.py` writes `signals.json` using Kraken for crypto and yfinance
for US-market candles. `fetch_market_data.py` writes `market_data.json` using
CoinMarketCap. Both JSON files are generated data and should be refreshed by
running the scripts or the GitHub Actions workflow rather than edited manually.

`.env` is ignored by Git. Never commit it or put the key in source code.
For GitHub Actions, add a repository secret named `CMC_PRO_API_KEY` under
**Settings → Secrets and variables → Actions**. Then run the
**Build Crypto Pro and refresh market data** workflow once from the Actions tab.
The market quotes appear in the Crypto section and can be reloaded with the
refresh button.

## CoinMarketCap MCP in VS Code

`.vscode/mcp.json` defines a remote HTTP MCP server and reads its URL from
`CMC_MCP_URL`. Set that variable to the official MCP endpoint from the
CoinMarketCap AI Agent Hub documentation. To load it from `.env` when starting
VS Code:

```sh
set -a
. ./.env
set +a
code .
```

The MCP authentication method is not configured because it could not be
verified from the documentation endpoint in this environment. Add credentials
only in the format required by CoinMarketCap; do not commit them to this
repository. The connection will not work until a valid endpoint and any required
authentication are configured.