import json
import os
from datetime import datetime, timezone
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import Request, urlopen


API_URL = "https://pro-api.coinmarketcap.com/v1/cryptocurrency/quotes/latest"
SYMBOLS = ("BTC", "ETH", "PAXG")
OUTPUT_PATH = Path("market_data.json")


def fetch_market_data(api_key: str) -> dict:
    if not api_key:
        raise ValueError("CMC_PRO_API_KEY is required")

    url = f"{API_URL}?{urlencode({'symbol': ','.join(SYMBOLS), 'convert': 'USD'})}"
    request = Request(url, headers={"X-CMC_PRO_API_KEY": api_key})
    try:
        with urlopen(request, timeout=30) as response:
            payload = json.load(response)
    except (HTTPError, URLError, TimeoutError) as error:
        raise RuntimeError(f"CoinMarketCap request failed: {error}") from error

    status = payload.get("status", {})
    if status.get("error_code", 0) != 0:
        raise RuntimeError(
            f"CoinMarketCap API error {status['error_code']}: "
            f"{status.get('error_message', 'unknown error')}"
        )

    source_data = payload.get("data")
    if not isinstance(source_data, dict):
        raise ValueError("CoinMarketCap response has no data object")

    coins = []
    for symbol in SYMBOLS:
        coin = source_data.get(symbol)
        if not isinstance(coin, dict):
            raise ValueError(f"CoinMarketCap response is missing {symbol}")
        quote = coin.get("quote", {}).get("USD", {})
        if not isinstance(quote.get("price"), (int, float)):
            raise ValueError(f"CoinMarketCap response has no USD price for {symbol}")
        coins.append(
            {
                "symbol": symbol,
                "name": coin.get("name", symbol),
                "price_usd": quote["price"],
                "percent_change_24h": quote.get("percent_change_24h"),
                "market_cap_usd": quote.get("market_cap"),
                "volume_24h_usd": quote.get("volume_24h"),
                "last_updated": quote.get("last_updated"),
            }
        )

    return {
        "provider": "CoinMarketCap",
        "updated_at": datetime.now(timezone.utc).isoformat(),
        "coins": coins,
    }


def main() -> None:
    market_data = fetch_market_data(os.environ.get("CMC_PRO_API_KEY", ""))
    OUTPUT_PATH.write_text(
        json.dumps(market_data, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"Updated {OUTPUT_PATH} with {len(market_data['coins'])} CoinMarketCap quotes")


if __name__ == "__main__":
    main()
