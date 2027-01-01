import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:webview_flutter/webview_flutter.dart';

void main() => runApp(const CryptoSignalApp());

class CryptoSignalApp extends StatelessWidget {
  const CryptoSignalApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Crypto Pro',
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark().copyWith(
          scaffoldBackgroundColor: const Color(0xFF0B0E14),
          cardColor: const Color(0xFF151A23),
          colorScheme: const ColorScheme.dark(
            primary: Colors.cyanAccent,
            surface: Color(0xFF151A23),
          ),
        ),
        home: const SignalDashboardScreen(),
      );
}

class SignalDashboardScreen extends StatefulWidget {
  const SignalDashboardScreen({super.key});

  @override
  State<SignalDashboardScreen> createState() => _SignalDashboardScreenState();
}

class _SignalDashboardScreenState extends State<SignalDashboardScreen> {
  static final Uri _dataUrl = Uri.parse(
    'https://raw.githubusercontent.com/dnyandev1999gmailcom/Cripoto-Live-/main/signals.json',
  );
  static final Uri _marketDataUrl = Uri.parse(
    'https://raw.githubusercontent.com/dnyandev1999gmailcom/Cripoto-Live-/main/market_data.json',
  );
  static const List<String> _timeframes = ['1h', '4h'];
  static const List<String> _cryptoDataSources = ['CoinMarketCap'];
  static const List<String> _usExchanges = ['NASDAQ', 'NYSE'];
  static const Map<String, String> _tickerExchanges = {
    'AAPL': 'NASDAQ',
    'NVDA': 'NASDAQ',
    'TSLA': 'NASDAQ',
    'SPY': 'NYSE',
  };

  String _market = 'crypto';
  String _selectedExchange = _cryptoDataSources.first;
  String _selectedTimeframe = '4h';
  String _mode = 'Spot';
  Map<String, dynamic>? _signals;
  List<Map<String, dynamic>> _marketCoins = const [];
  String? _marketDataError;
  String? _marketDataUpdatedAt;
  bool _isLoading = true;
  String? _errorMessage;
  bool _proPreviewUnlocked = false;

  @override
  void initState() {
    super.initState();
    _fetchSignals();
  }

  List<dynamic> get _currentSignals {
    final marketData = _signals?[_market];
    final timeframeData = marketData is Map
        ? marketData[_selectedTimeframe]
        : null;
    if (timeframeData is! List) return const [];
    if (_market != 'us_market') return timeframeData;
    return timeframeData.where((record) {
      if (record is! Map) return false;
      final venue = record['exchange'] ?? _tickerExchanges[record['symbol']];
      return venue == _selectedExchange;
    }).toList();
  }

  Future<void> _fetchSignals() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    await _fetchMarketData();
    try {
      final response = await http
          .get(
            _dataUrl,
            headers: const {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw Exception('Signal service returned HTTP ${response.statusCode}');
      }
      await _setSignalsJson(response.body);
    } catch (error) {
      try {
        final bundled = await rootBundle.loadString('assets/signals.json');
        await _setSignalsJson(bundled);
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _errorMessage =
              'Signals could not be loaded. Check your internet connection or data URL.';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _setSignalsJson(String body) async {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic> ||
        !decoded.keys.toSet().containsAll({'crypto', 'us_market'})) {
      throw const FormatException('Signal response has no market sections');
    }
    for (final market in ['crypto', 'us_market']) {
      final marketData = decoded[market];
      if (marketData is! Map<String, dynamic> ||
          !marketData.keys.toSet().containsAll(_timeframes)) {
        throw FormatException('Signal response has invalid $market data');
      }
      for (final timeframe in _timeframes) {
        final records = marketData[timeframe];
        if (records is! List ||
            records.any(
              (record) =>
                  record is! Map<String, dynamic> ||
                  record['timeframe'] != timeframe ||
                  record['symbol'] == null ||
                  record['price'] == null ||
                  record['stopLoss'] == null ||
                  record['targets'] is! List ||
                  (record['targets'] as List).length != 5,
            )) {
          throw FormatException(
            'Signal response has invalid $market $timeframe records',
          );
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _signals = decoded;
      _isLoading = false;
    });
  }

  Future<void> _fetchMarketData() async {
    try {
      final response = await http
          .get(
            _marketDataUrl,
            headers: const {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw Exception(
          'Market data service returned HTTP ${response.statusCode}',
        );
      }
      await _setMarketDataJson(response.body);
    } catch (_) {
      try {
        final bundled =
            await rootBundle.loadString('assets/market_data.json');
        await _setMarketDataJson(bundled);
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _marketDataError = 'CoinMarketCap prices could not be loaded.';
        });
      }
    }
  }

  Future<void> _setMarketDataJson(String body) async {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic> ||
        decoded['provider'] != 'CoinMarketCap' ||
        decoded['coins'] is! List) {
      throw const FormatException('Market data response is invalid');
    }
    final rawCoins = decoded['coins'] as List;
    if (rawCoins.any((coin) => coin is! Map<String, dynamic>)) {
      throw const FormatException(
        'Market data contains invalid coin records',
      );
    }
    final coins = rawCoins.cast<Map<String, dynamic>>();
    if (coins.isEmpty ||
        coins.any(
          (coin) =>
              coin['symbol'] == null ||
              coin['name'] == null ||
              coin['price_usd'] is! num,
        )) {
      throw const FormatException('Market data has invalid coin quotes');
    }
    if (!mounted) return;
    setState(() {
      _marketCoins = coins;
      _marketDataUpdatedAt = decoded['updated_at']?.toString();
      _marketDataError = null;
    });
  }

  Color _signalColor(String signal) {
    switch (signal) {
      case 'BUY':
        return const Color(0xFF00E676);
      case 'SELL':
        return const Color(0xFFFF5252);
      default:
        return const Color(0xFFFFD740);
    }
  }

  void _selectMarket(String market) {
    setState(() {
      _market = market;
      _selectedExchange =
          market == 'crypto' ? _cryptoDataSources.first : _usExchanges.first;
    });
  }

  @override
  Widget build(BuildContext context) {
    final signals = _currentSignals;
    final quickPanelSignal = signals.isNotEmpty
        ? signals.first as Map<String, dynamic>
        : null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Crypto Pro'),
        actions: [
          TextButton(
            onPressed: () => _showProPlan(context),
            child: const Text('Pro Plan (Monthly)'),
          ),
          IconButton(
            tooltip: 'Refresh market data and signals',
            icon: const Icon(Icons.refresh, color: Colors.cyanAccent),
            onPressed: _isLoading ? null : _fetchSignals,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            child: Column(
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'crypto', label: Text('Crypto')),
                    ButtonSegment(value: 'us_market', label: Text('US Market')),
                  ],
                  selected: {_market},
                  onSelectionChanged: (value) => _selectMarket(value.first),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _selectedExchange,
                        decoration: InputDecoration(
                          labelText:
                              _market == 'crypto' ? 'Crypto data source' : 'Venue',
                          border: const OutlineInputBorder(),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                        ),
                        dropdownColor: const Color(0xFF151A23),
                        items: (_market == 'crypto'
                                ? _cryptoDataSources
                                : _usExchanges)
                            .map((exchange) => DropdownMenuItem(
                                  value: exchange,
                                  child: Text(
                                    exchange,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ))
                            .toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _selectedExchange = value);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: '1h', label: Text('1H')),
                        ButtonSegment(value: '4h', label: Text('4H')),
                      ],
                      selected: {_selectedTimeframe},
                      onSelectionChanged: (selection) =>
                          setState(() => _selectedTimeframe = selection.first),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Text('Mode'),
                    const SizedBox(width: 12),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'Spot', label: Text('Spot')),
                        ButtonSegment(
                          value: 'F&O',
                          label: Text('Futures & Options'),
                        ),
                      ],
                      selected: {_mode},
                      onSelectionChanged: (selection) =>
                          setState(() => _mode = selection.first),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Crypto quotes: CoinMarketCap • signals: Kraken • US data: yfinance. No orders are routed.',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.redAccent),
                          ),
                        ),
                      )
                    : signals.isEmpty
                        ? _market == 'crypto'
                            ? RefreshIndicator(
                                onRefresh: _fetchSignals,
                                child: ListView(
                                  padding:
                                      const EdgeInsets.fromLTRB(14, 4, 14, 16),
                                  children: [_buildMarketDataCard()],
                                ),
                              )
                            : const Center(
                                child: Text(
                                    'No market data available for this venue.'),
                              )
                        : RefreshIndicator(
                            onRefresh: _fetchSignals,
                            child: ListView.builder(
                              padding:
                                  const EdgeInsets.fromLTRB(14, 4, 14, 16),
                              itemCount: signals.length +
                                  (_market == 'crypto' ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (_market == 'crypto' && index == 0) {
                                  return _buildMarketDataCard();
                                }
                                if (_market == 'crypto') index--;
                                final item =
                                    signals[index] as Map<String, dynamic>;
                                final symbol = item['symbol'].toString();
                                final signal = item['signal'].toString();
                                final bias =
                                    (item['bias'] ?? 'NO TRADE').toString();
                                final targets = item['targets'] as List;
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    side:
                                        const BorderSide(color: Colors.white10),
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                        builder: (_) => TradingViewChartScreen(
                                          symbol: symbol,
                                          timeframe: _selectedTimeframe,
                                          market: _market,
                                          signal: item,
                                          onOpenPro: () => _showProPlan(context),
                                        ),
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      symbol,
                                                      style: const TextStyle(
                                                        fontSize: 17,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                    ),
                                                    Text(
                                                      'Price: ${item['price']}  •  RSI: ${item['rsi']}',
                                                      style: const TextStyle(
                                                          color:
                                                              Colors.white70),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              _SignalBadge(
                                                signal: signal,
                                                color: _signalColor(signal),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          Wrap(
                                            spacing: 14,
                                            runSpacing: 4,
                                            children: [
                                              _Detail('Structure',
                                                  item['structureTag']),
                                              _Detail('Trend cloud',
                                                  item['trendCloud']),
                                              _Detail('Pattern', item['pattern']),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            'Rule bias: $bias',
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: bias.contains('SHORT')
                                                  ? Colors.redAccent
                                                  : bias.contains('LONG')
                                                      ? Colors.greenAccent
                                                      : Colors.amberAccent,
                                            ),
                                          ),
                                          if (_mode == 'F&O') ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              'Indicative reference levels — not an options chain or recommendation.',
                                              style: TextStyle(
                                                color: Colors.amber.shade200,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 6),
                                          Text(
                                            item['reason']?.toString() ?? '',
                                            style: const TextStyle(
                                                color: Colors.white70),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            '${item['atrStopLossTag'] ?? 'ATR Stop-Loss'}: ${item['stopLoss']}  •  ATR: ${item['atr']}',
                                            style: const TextStyle(
                                                color: Colors.white70),
                                          ),
                                          const SizedBox(height: 8),
                                          Wrap(
                                            spacing: 12,
                                            runSpacing: 4,
                                            children: List<Widget>.generate(
                                              5,
                                              (targetIndex) => Text(
                                                'TP${targetIndex + 1}: ${targets[targetIndex]}',
                                                style: const TextStyle(
                                                    color: Colors.cyanAccent),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            'Historical sample: ${item['winRate']}% (${item['totalTrades']} completed trades; not predictive)',
                                            style: const TextStyle(
                                              color: Colors.white54,
                                              fontSize: 11,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          const Text(
                                            'Tap to open the full chart',
                                            style: TextStyle(
                                                color: Colors.cyanAccent,
                                                fontSize: 12),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
      bottomNavigationBar: _FoQuickPanel(
        signal: quickPanelSignal,
        mode: _mode,
      ),
    );
  }

  Widget _buildMarketDataCard() {
    final coins = _marketCoins;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Colors.white10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'CoinMarketCap • Market quotes',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            if (_marketDataUpdatedAt != null) ...[
              const SizedBox(height: 4),
              Text(
                'Cache updated: $_marketDataUpdatedAt',
                style: const TextStyle(color: Colors.white54, fontSize: 11),
              ),
            ],
            if (_marketDataError != null) ...[
              const SizedBox(height: 8),
              Text(_marketDataError!,
                  style: const TextStyle(color: Colors.redAccent)),
            ] else if (coins.isEmpty) ...[
              const SizedBox(height: 8),
              const Text('Market quotes are not available yet.',
                  style: TextStyle(color: Colors.white70)),
            ] else ...[
              const SizedBox(height: 8),
              for (final coin in coins)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${coin['name']} (${coin['symbol']})'),
                  subtitle: Text(
                    '24h: ${coin['percent_change_24h'] ?? 'N/A'}%  •  '
                    'Market cap: \$${coin['market_cap_usd'] ?? 'N/A'}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  trailing: Text(
                    '\$${(coin['price_usd'] as num).toStringAsFixed(2)}',
                    style: const TextStyle(
                      color: Colors.cyanAccent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showProPlan(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF151A23),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Pro Plan (Monthly)',
                    style:
                        TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                const Text(
                  'Preview LuxAlgo-style Smart Money structure and F&O rule alerts. Informational alerts only; no order execution or profit guarantees.',
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 16),
                _PlanTier(
                  name: 'Pro Signals',
                  price: '\$9.99 / month',
                  detail: 'Structure tags, trend cloud and alert previews',
                ),
                _PlanTier(
                  name: 'Pro F&O',
                  price: '\$19.99 / month',
                  detail: 'F&O bias, level alerts and risk tools',
                ),
                const Divider(height: 22),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Unlock local preview'),
                  subtitle: const Text(
                      'Preview-only toggle; no payment is processed.'),
                  value: _proPreviewUnlocked,
                  onChanged: (value) {
                    setState(() => _proPreviewUnlocked = value);
                    setModalState(() {});
                  },
                ),
                const Text(
                  'Payment gateway integration is not connected.',
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlanTier extends StatelessWidget {
  const _PlanTier({
    required this.name,
    required this.price,
    required this.detail,
  });

  final String name;
  final String price;
  final String detail;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          title: Text(name),
          subtitle: Text(detail),
          trailing: Text(
            price,
            style: const TextStyle(
                color: Colors.cyanAccent, fontWeight: FontWeight.bold),
          ),
        ),
      );
}

class _SignalBadge extends StatelessWidget {
  const _SignalBadge({required this.signal, required this.color});

  final String signal;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: color.withOpacity(0.15),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color),
        ),
        child: Text(signal,
            style: TextStyle(color: color, fontWeight: FontWeight.bold)),
      );
}

class _Detail extends StatelessWidget {
  const _Detail(this.label, this.value);

  final String label;
  final dynamic value;

  @override
  Widget build(BuildContext context) => Text(
        '$label: $value',
        style: const TextStyle(color: Colors.white70, fontSize: 12),
      );
}

class _FoQuickPanel extends StatefulWidget {
  const _FoQuickPanel({required this.signal, required this.mode});

  final Map<String, dynamic>? signal;
  final String mode;

  @override
  State<_FoQuickPanel> createState() => _FoQuickPanelState();
}

class _FoQuickPanelState extends State<_FoQuickPanel> {
  final TextEditingController _capitalController =
      TextEditingController(text: '1000');
  final TextEditingController _riskController =
      TextEditingController(text: '1');
  bool _expanded = true;

  @override
  void dispose() {
    _capitalController.dispose();
    _riskController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.signal;
    final price = _number(item?['price']);
    final stop = _number(item?['stopLoss']);
    final atr = _number(item?['atr']);
    final unitRisk = (price - stop).abs();
    final longTarget = price + 1.5 * atr;
    final shortTarget = price - 1.5 * atr;
    final capital = double.tryParse(_capitalController.text) ?? 0;
    final riskPercent = double.tryParse(_riskController.text) ?? 0;
    final riskAmount = capital * riskPercent / 100;
    final positionSize = unitRisk > 0 ? riskAmount / unitRisk : 0.0;
    final longStop = price > 0 && atr > 0 ? price - 1.5 * atr : stop;
    final shortStop = price > 0 && atr > 0 ? price + 1.5 * atr : stop;

    return Material(
      color: const Color(0xFF151A23),
      elevation: 16,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              dense: true,
              title: const Text(
                'F&O Quick Panel · educational levels only',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              trailing: IconButton(
                tooltip: _expanded ? 'Collapse panel' : 'Expand panel',
                icon: Icon(_expanded ? Icons.expand_more : Icons.expand_less),
                onPressed: () => setState(() => _expanded = !_expanded),
              ),
            ),
            if (_expanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (item == null)
                      const Text('Select a market with available data.')
                    else ...[
                      Row(
                        children: [
                          Expanded(
                            child: _QuickLevel(
                              title: 'Long / Call reference',
                              entry: price,
                              stop: longStop,
                              target: longTarget,
                              color: Colors.greenAccent,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _QuickLevel(
                              title: 'Short / Put reference',
                              entry: price,
                              stop: shortStop,
                              target: shortTarget,
                              color: Colors.redAccent,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _RiskInput(
                              label: 'Capital',
                              controller: _capitalController,
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _RiskInput(
                              label: 'Risk %',
                              controller: _riskController,
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Risk: ${riskAmount.toStringAsFixed(2)}\nSize: ${positionSize.toStringAsFixed(4)} units',
                              style: const TextStyle(
                                  color: Colors.cyanAccent, fontSize: 11),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      widget.mode == 'F&O'
                          ? 'Leverage magnifies losses; position size is a rough underlying-unit estimate and excludes fees, contract multipliers and slippage.'
                          : 'Illustrative setup levels only. No trades are placed. Leverage can magnify losses.',
                      style: const TextStyle(
                          color: Colors.amberAccent, fontSize: 10),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  double _number(dynamic value) =>
      value is num ? value.toDouble() : double.tryParse('$value') ?? 0;
}

class _QuickLevel extends StatelessWidget {
  const _QuickLevel({
    required this.title,
    required this.entry,
    required this.stop,
    required this.target,
    required this.color,
  });

  final String title;
  final double entry;
  final double stop;
  final double target;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          border: Border.all(color: color.withOpacity(0.6)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: TextStyle(color: color, fontWeight: FontWeight.bold)),
            Text('Level: ${entry.toStringAsFixed(2)}  •  ATR stop: ${stop.toStringAsFixed(2)}',
                style: const TextStyle(fontSize: 10, color: Colors.white70)),
            Text('Reference target: ${target.toStringAsFixed(2)}',
                style: const TextStyle(fontSize: 10, color: Colors.white70)),
          ],
        ),
      );
}

class _RiskInput extends StatelessWidget {
  const _RiskInput({
    required this.label,
    required this.controller,
    required this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: onChanged,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          border: const OutlineInputBorder(),
        ),
      );
}

class TradingViewChartScreen extends StatefulWidget {
  const TradingViewChartScreen({
    required this.symbol,
    required this.timeframe,
    required this.market,
    required this.signal,
    required this.onOpenPro,
    super.key,
  });

  final String symbol;
  final String timeframe;
  final String market;
  final Map<String, dynamic> signal;
  final VoidCallback onOpenPro;

  @override
  State<TradingViewChartScreen> createState() =>
      _TradingViewChartScreenState();
}

class _TradingViewChartScreenState extends State<TradingViewChartScreen> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    final tradingViewSymbol = widget.market == 'crypto'
        ? 'BINANCE:${widget.symbol.replaceAll('/', '')}'
        : '${widget.signal['exchange'] ?? 'NASDAQ'}:${widget.symbol}';
    final interval = widget.timeframe == '1h' ? '60' : '240';
    final html = '''
<!DOCTYPE html>
<html>
  <head>
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <style>html, body, #chart { margin: 0; width: 100%; height: 100%; background: #0B0E14; }</style>
  </head>
  <body>
    <div id="chart"></div>
    <script src="https://s3.tradingview.com/tv.js"></script>
    <script>
      new TradingView.widget({
        "autosize": true,
        "symbol": ${jsonEncode(tradingViewSymbol)},
        "interval": ${jsonEncode(interval)},
        "timezone": "Etc/UTC",
        "theme": "dark",
        "style": "1",
        "locale": "en",
        "container_id": "chart",
        "hide_side_toolbar": false,
        "hide_top_toolbar": false,
        "allow_symbol_change": true,
        "studies": ["MASimple@tv-basicstudies", "MAExp@tv-basicstudies", "RSI@tv-basicstudies"]
      });
    </script>
  </body>
</html>
''';
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0B0E14))
      ..loadHtmlString(html);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(widget.symbol),
          actions: [
            TextButton(
              onPressed: widget.onOpenPro,
              child: const Text('Pro Plan (Monthly)'),
            ),
          ],
        ),
        body: WebViewWidget(controller: _controller),
        bottomNavigationBar: _FoQuickPanel(
          signal: widget.signal,
          mode: 'F&O',
        ),
      );
}
