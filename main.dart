import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:webview_flutter/webview_flutter.dart';

void main() => runApp(const CryptoSignalApp());

class CryptoSignalApp extends StatelessWidget {
  const CryptoSignalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Crypto Rules Scanner',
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
  static const Set<String> _timeframes = {'1h', '4h'};
  static const Set<String> _signalFields = {
    'symbol',
    'timeframe',
    'price',
    'ema50',
    'sma200',
    'rsi',
    'atr',
    'volumeMa20',
    'high',
    'low',
    'pattern',
    'signal',
    'reason',
    'stopLoss',
    'targets',
    'winRate',
    'totalTrades',
  };
  static const List<String> _exchanges = [
    'Delta Exchange India',
    'CoinSwitch PRO',
    'Binance',
  ];

  String _selectedExchange = _exchanges.first;
  String _selectedTimeframe = '4h';
  Map<String, dynamic>? _signals;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _fetchSignals();
  }

  Future<void> _fetchSignals() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final response = await http.get(_dataUrl);
      if (response.statusCode != 200) {
        throw Exception('Signal service returned HTTP ${response.statusCode}');
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> ||
          !decoded.keys.toSet().containsAll(_timeframes) ||
          decoded.keys.toSet().difference(_timeframes).isNotEmpty) {
        throw const FormatException(
          'Signal response has an invalid timeframe map',
        );
      }
      for (final timeframe in _timeframes) {
        final records = decoded[timeframe];
        if (records is! List ||
            records.any(
              (record) =>
                  record is! Map<String, dynamic> ||
                  !record.keys.toSet().containsAll(_signalFields) ||
                  record['timeframe'] != timeframe,
            )) {
          throw FormatException(
            'Signal response has invalid $timeframe records',
          );
        }
      }
      if (!mounted) return;
      setState(() {
        _signals = decoded;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'सिग्नल लोड झाले नाहीत. इंटरनेट किंवा डेटा URL तपासा.';
        _isLoading = false;
      });
    }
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

  @override
  Widget build(BuildContext context) {
    final dynamic timeframeData = _signals?[_selectedTimeframe];
    final List<dynamic> signals =
        timeframeData is List ? timeframeData : const <dynamic>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Crypto Rules Scanner'),
        actions: [
          IconButton(
            tooltip: 'Refresh signals',
            icon: const Icon(Icons.refresh, color: Colors.cyanAccent),
            onPressed: _isLoading ? null : _fetchSignals,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _selectedExchange,
                    decoration: const InputDecoration(
                      labelText: 'Exchange',
                      border: OutlineInputBorder(),
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    dropdownColor: const Color(0xFF151A23),
                    items: _exchanges
                        .map((exchange) => DropdownMenuItem(
                              value: exchange,
                              child: Text(exchange,
                                  overflow: TextOverflow.ellipsis),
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
                            style:
                                const TextStyle(color: Colors.redAccent),
                          ),
                        ),
                      )
                    : signals.isEmpty
                        ? const Center(child: Text('सिग्नल उपलब्ध नाहीत.'))
                        : RefreshIndicator(
                            onRefresh: _fetchSignals,
                            child: ListView.builder(
                              padding:
                                  const EdgeInsets.fromLTRB(14, 4, 14, 16),
                              itemCount: signals.length,
                              itemBuilder: (context, index) {
                                final item =
                                    signals[index] as Map<String, dynamic>;
                                final symbol = item['symbol'].toString();
                                final signal = item['signal'].toString();
                                final color = _signalColor(signal);
                                final targets = item['targets'] is List
                                    ? item['targets'] as List<dynamic>
                                    : const <dynamic>[];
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
                                                      'Price: \$${item['price']}  •  RSI: ${item['rsi']}',
                                                      style: const TextStyle(
                                                          color:
                                                              Colors.white70),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              _SignalBadge(
                                                  signal: signal, color: color),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          Wrap(
                                            spacing: 16,
                                            runSpacing: 4,
                                            children: [
                                              _Detail('High', item['high']),
                                              _Detail('Low', item['low']),
                                              _Detail(
                                                  'Pattern', item['pattern']),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            'कारण: ${item['reason'] ?? ''}',
                                            style: const TextStyle(
                                                color: Colors.white70),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            'Stop Loss: \$${item['stopLoss']}  •  Win rate: ${item['winRate']}% (${item['totalTrades']} trades)',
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
                                                'TP${targetIndex + 1}: \$${targetIndex < targets.length ? targets[targetIndex] : '—'}',
                                                style: const TextStyle(
                                                    color: Colors.cyanAccent),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          const Text(
                                            'चार्ट पाहण्यासाठी टॅप करा',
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
    );
  }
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

class TradingViewChartScreen extends StatefulWidget {
  const TradingViewChartScreen({
    required this.symbol,
    required this.timeframe,
    super.key,
  });

  final String symbol;
  final String timeframe;

  @override
  State<TradingViewChartScreen> createState() =>
      _TradingViewChartScreenState();
}

class _TradingViewChartScreenState extends State<TradingViewChartScreen> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    final tradingViewSymbol =
        'BINANCE:${widget.symbol.replaceAll('/', '')}';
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
        "hide_top_toolbar": false,
        "allow_symbol_change": false,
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
        appBar: AppBar(title: Text(widget.symbol)),
        body: WebViewWidget(controller: _controller),
      );
}
