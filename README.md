# Cripoto-Live-

## CoinMarketCap data

The app reads cached USD quotes for BTC, ETH, and PAXG from `market_data.json`.
The scheduled GitHub Actions workflow refreshes this file hourly; the API key
is used only by the workflow and is not included in the APK.

Add a repository Actions secret named `CMC_API_KEY` with a CoinMarketCap API
key under **Settings → Secrets and variables → Actions**. Then run the
**Build Crypto Pro and refresh market data** workflow once from the Actions tab.
The market quotes appear in the Crypto section and can be reloaded with the
refresh button.