import json
import sys
from pathlib import Path
from typing import Any

import ccxt
import numpy as np
import pandas as pd


SYMBOLS = ("BTC/USDT", "ETH/USDT", "PAXG/USDT")
TIMEFRAMES = ("1h", "4h")
OUTPUT_PATH = Path(__file__).with_name("signals.json")


def detect_pattern(row: pd.Series, previous: pd.Series) -> str:
    body = abs(row["close"] - row["open"])
    lower_wick = min(row["open"], row["close"]) - row["low"]
    upper_wick = row["high"] - max(row["open"], row["close"])

    if (
        previous["close"] < previous["open"]
        and row["close"] > row["open"]
        and row["close"] >= previous["open"]
        and row["open"] <= previous["close"]
    ):
        return "Bullish Engulfing"
    if body > 0 and lower_wick >= 2 * body and upper_wick <= body:
        return "Hammer"
    if body > 0 and upper_wick >= 2 * body and lower_wick <= body:
        return "Shooting Star"
    return "None"


def add_indicators(candles: pd.DataFrame) -> pd.DataFrame:
    frame = candles.copy()
    frame["ema_50"] = frame["close"].ewm(span=50, adjust=False).mean()
    frame["sma_200"] = frame["close"].rolling(window=200).mean()

    change = frame["close"].diff()
    average_gain = change.clip(lower=0).rolling(window=14).mean()
    average_loss = -change.clip(upper=0).rolling(window=14).mean()
    relative_strength = average_gain / average_loss.replace(0, np.nan)
    frame["rsi"] = 100 - (100 / (1 + relative_strength))
    frame.loc[(average_loss == 0) & (average_gain > 0), "rsi"] = 100
    frame.loc[(average_loss == 0) & (average_gain == 0), "rsi"] = 50

    previous_close = frame["close"].shift(1)
    true_range = pd.concat(
        [
            frame["high"] - frame["low"],
            (frame["high"] - previous_close).abs(),
            (frame["low"] - previous_close).abs(),
        ],
        axis=1,
    ).max(axis=1)
    frame["atr"] = true_range.rolling(window=14).mean()
    frame["volume_ma20"] = frame["volume"].rolling(window=20).mean()
    frame["high_24"] = frame["high"].rolling(window=24).max()
    frame["low_24"] = frame["low"].rolling(window=24).min()
    return frame


def _signal_for(row: pd.Series) -> tuple[str, str]:
    uptrend = row["close"] > row["ema_50"] > row["sma_200"]
    momentum_buy = 42 <= row["rsi"] <= 62
    volume_confirmed = (
        row["volume_ma20"] > 0
        and row["volume"] / row["volume_ma20"] >= 1.1
    )

    if uptrend and momentum_buy and volume_confirmed:
        return "BUY", "किंमत 50 EMA आणि 200 SMA च्या वर आहे; RSI व व्हॉल्यूम खरेदीला साथ देत आहेत."
    if row["close"] < row["ema_50"] or row["rsi"] > 75:
        return "SELL", "किंमत 50 EMA खाली आहे किंवा RSI 75 पेक्षा जास्त आहे."
    return "WAIT", "स्पष्ट ट्रेंड आणि व्हॉल्यूमची पुष्टी मिळेपर्यंत प्रतीक्षा करा."


def backtest(frame: pd.DataFrame) -> tuple[float, int]:
    wins = 0
    completed_trades = 0
    position: tuple[float, float] | None = None

    for index in range(200, len(frame)):
        row = frame.iloc[index]
        if position is not None:
            stop_loss, take_profit = position
            stopped = row["low"] <= stop_loss
            reached_target = row["high"] >= take_profit
            if stopped or reached_target:
                # When both levels trade within one candle, count the conservative stop-first outcome.
                wins += int(reached_target and not stopped)
                completed_trades += 1
                position = None
            continue

        signal, _ = _signal_for(row)
        if signal == "BUY" and np.isfinite(row["atr"]) and row["atr"] > 0:
            entry = row["close"]
            atr = row["atr"]
            position = (entry - 1.5 * atr, entry + 2.25 * atr)

    win_rate = 100 * wins / completed_trades if completed_trades else 0.0
    return round(win_rate, 1), completed_trades


def analyze_asset(exchange: Any, symbol: str, timeframe: str) -> dict[str, Any]:
    bars = exchange.fetch_ohlcv(symbol, timeframe=timeframe, limit=500)
    if len(bars) < 201:
        raise ValueError(f"Not enough OHLCV candles for {symbol} ({timeframe})")

    candles = pd.DataFrame(
        bars, columns=("timestamp", "open", "high", "low", "close", "volume")
    )
    frame = add_indicators(candles)
    row = frame.iloc[-1]
    previous = frame.iloc[-2]
    if not np.isfinite(row[["rsi", "atr", "volume_ma20", "high_24", "low_24"]]).all():
        raise ValueError(f"Indicators are incomplete for {symbol} ({timeframe})")

    signal, reason = _signal_for(row)
    entry = float(row["close"])
    atr = float(row["atr"])
    stop_loss = entry - (1.5 * atr)
    risk = entry - stop_loss
    targets = [round(entry + risk * multiple, 8) for multiple in (1, 1.5, 2, 2.5, 3)]
    win_rate, total_trades = backtest(frame)

    return {
        "symbol": symbol,
        "timeframe": timeframe,
        "price": round(entry, 8),
        "ema50": round(float(row["ema_50"]), 8),
        "sma200": round(float(row["sma_200"]), 8),
        "rsi": round(float(row["rsi"]), 2),
        "atr": round(atr, 8),
        "volumeMa20": round(float(row["volume_ma20"]), 8),
        "high": round(float(row["high_24"]), 8),
        "low": round(float(row["low_24"]), 8),
        "pattern": detect_pattern(row, previous),
        "signal": signal,
        "reason": reason,
        "stopLoss": round(stop_loss, 8),
        "targets": targets,
        "winRate": win_rate,
        "totalTrades": total_trades,
    }


def _analyze_with_fallback(
    exchange: Any, symbol: str, timeframe: str
) -> dict[str, Any]:
    candidates = (symbol, "PAXG/USD") if symbol == "PAXG/USDT" else (symbol,)
    failures: list[str] = []
    for candidate in candidates:
        try:
            return analyze_asset(exchange, candidate, timeframe)
        except Exception as error:
            failures.append(f"{candidate}: {error}")
    raise RuntimeError("; ".join(failures))


def generate_signals() -> dict[str, list[dict[str, Any]]]:
    exchange = ccxt.kraken({"enableRateLimit": True})
    result: dict[str, list[dict[str, Any]]] = {
        timeframe: [] for timeframe in TIMEFRAMES
    }
    try:
        exchange.load_markets()
    except Exception as error:
        print(f"Unable to load Kraken markets: {error}", file=sys.stderr)
        return result

    for timeframe in TIMEFRAMES:
        for symbol in SYMBOLS:
            try:
                result[timeframe].append(
                    _analyze_with_fallback(exchange, symbol, timeframe)
                )
            except Exception as error:
                print(
                    f"Skipping {symbol} ({timeframe}) after fetch failure: {error}",
                    file=sys.stderr,
                )
    return result


def main() -> None:
    signals = generate_signals()
    OUTPUT_PATH.write_text(json.dumps(signals, indent=2), encoding="utf-8")
    print(f"Wrote {sum(map(len, signals.values()))} signals to {OUTPUT_PATH}")


if __name__ == "__main__":
    main()
