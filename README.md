# Cripoto-Live-

## CoinMarketCap data

The app reads cached USD quotes for BTC, ETH, and PAXG from `market_data.json`.
The scheduled GitHub Actions workflow refreshes this file hourly; the API key
is used only by the workflow and is not included in the APK.

Copy `.env.example` to `.env` and add your newly rotated key:

```sh
cp .env.example .env
# Edit .env and set CMC_PRO_API_KEY=your_key
set -a
. ./.env
set +a
python fetch_market_data.py
```

`.env` is ignored by Git. Never commit it or put the key in source code.
For GitHub Actions, add a repository secret named `CMC_PRO_API_KEY` under
**Settings → Secrets and variables → Actions**. Then run the
**Build Crypto Pro and refresh market data** workflow once from the Actions tab.
The market quotes appear in the Crypto section and can be reloaded with the
refresh button.