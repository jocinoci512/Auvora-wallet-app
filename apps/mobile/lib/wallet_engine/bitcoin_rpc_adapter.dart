import 'dart:convert';

import 'package:http/http.dart' as http;

import '../connections/bitcoin_local_signer.dart';
import '../crypto/wallet_crypto.dart';
import '../portfolio/models.dart';
import '../release/auvora_qa_bitcoin_regtest.dart';
import '../release/network_env.dart';
import '../release/release_config.dart';
import 'asset_amount.dart';
import 'bitcoin_testnet_broadcast.dart';
import 'blockchain_adapter.dart';
import 'evm_json_rpc.dart';
import 'models.dart';
import 'rpc_endpoints.dart';

/// The outpoint previously invented when a UTXO lookup returned nothing.
const String kPlaceholderBitcoinTxid =
    '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

bool isPlaceholderBitcoinTxid(String txid) =>
    txid.trim().toLowerCase() == kPlaceholderBitcoinTxid;

class BitcoinRpcBlockchainAdapter implements BlockchainAdapter {
  BitcoinRpcBlockchainAdapter({
    required this.providerCode,
    required this.explorerBaseUrl,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  @override
  ChainId get chain => ChainId.bitcoin;

  @override
  final String providerCode;

  final String explorerBaseUrl;
  final http.Client _http;

  String get _baseUrl {
    final urls = RpcEndpoints.urlsFor(ChainId.bitcoin);
    if (urls.isNotEmpty) {
      return urls.first.replaceAll('/api/blocks/tip/height', '');
    }
    return AuvoraNetworkEnv.isTestnet
        ? 'https://mempool.space/testnet'
        : 'https://mempool.space';
  }

  @override
  WalletAddressRecord deriveAddress({
    required String mnemonic,
    required int accountIndex,
    SecpDerivation secpDerivation = SecpDerivation.bip32,
  }) {
    return WalletAddressRecord(
      chain: chain,
      address: WalletCrypto.deriveAddressForNetwork(
        mnemonic,
        AssetNetwork.bitcoin,
        index: accountIndex,
        derivation: secpDerivation,
      ),
      derivationPath: WalletCrypto.derivationPathFor(
        AssetNetwork.bitcoin,
        accountIndex: accountIndex,
      ),
      label: AuvoraNetworkEnv.displayName(AssetNetwork.bitcoin),
    );
  }

  @override
  Future<double> getBalance({
    required WalletAddressRecord address,
    required String assetSymbol,
  }) async {
    if (assetSymbol.toUpperCase() != 'BTC') {
      throw ArgumentError('Bitcoin adapter does not support $assetSymbol');
    }

    if (AuvoraQaBitcoinRegtest.isActive) {
      return _regtestBalance(address.address);
    }

    try {
      final uri = Uri.parse('$_baseUrl/api/address/${address.address}');
      final response = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        throw RpcBalanceException('Bitcoin balance is unavailable.', endpoint: _baseUrl);
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        throw RpcBalanceException('Bitcoin balance response was invalid.', endpoint: _baseUrl);
      }
      final data = Map<String, dynamic>.from(decoded);
      final chainStats = data['chain_stats'];
      final mempoolStats = data['mempool_stats'];
      if (chainStats is! Map) {
        throw RpcBalanceException('Bitcoin balance response was invalid.', endpoint: _baseUrl);
      }
      final chainMap = Map<String, dynamic>.from(chainStats);
      final mempoolMap = mempoolStats is Map ? Map<String, dynamic>.from(mempoolStats) : const <String, dynamic>{};
      final funded = chainMap['funded_txo_sum'];
      final spent = chainMap['spent_txo_sum'];
      if (funded is! num || spent is! num) {
        throw RpcBalanceException('Bitcoin balance response was invalid.', endpoint: _baseUrl);
      }
      final mempoolFunded = (mempoolMap['funded_txo_sum'] as num?)?.toInt() ?? 0;
      final mempoolSpent = (mempoolMap['spent_txo_sum'] as num?)?.toInt() ?? 0;
      final balanceSat = (funded.toInt() - spent.toInt()) + (mempoolFunded - mempoolSpent);
      return balanceSat / 100000000;
    } on RpcBalanceException {
      rethrow;
    } catch (_) {
      throw RpcBalanceException('Bitcoin balance is unavailable.', endpoint: _baseUrl);
    }
  }

  Future<double> _regtestBalance(String address) async {
    final user = AuvoraQaBitcoinRegtest.rpcUser;
    final password = AuvoraQaBitcoinRegtest.rpcPassword;
    if (user.isEmpty || password.isEmpty) {
      throw RpcBalanceException(
        'Bitcoin regtest is not configured.',
        endpoint: AuvoraQaBitcoinRegtest.rpcUrl,
      );
    }
    final response = await _http
        .post(
          Uri.parse(AuvoraQaBitcoinRegtest.rpcUrl),
          headers: {
            'content-type': 'application/json',
            'authorization': 'Basic ${base64Encode(utf8.encode('$user:$password'))}',
          },
          body: jsonEncode({
            'jsonrpc': '1.0',
            'id': 'auvora',
            'method': 'scantxoutset',
            'params': [
              'start',
              ['addr($address)'],
            ],
          }),
        )
        .timeout(const Duration(seconds: 20));
    final decoded = jsonDecode(response.body);
    if (decoded is! Map || decoded['error'] != null || decoded['result'] is! Map) {
      throw RpcBalanceException(
        'Bitcoin regtest balance is unavailable.',
        endpoint: AuvoraQaBitcoinRegtest.rpcUrl,
      );
    }
    final total = (decoded['result'] as Map)['total_amount'];
    if (total is! num) {
      throw RpcBalanceException(
        'Bitcoin regtest balance is unavailable.',
        endpoint: AuvoraQaBitcoinRegtest.rpcUrl,
      );
    }
    return total.toDouble();
  }

  @override
  Future<List<PortfolioTx>> getHistory({
    required WalletAddressRecord address,
  }) async {
    return const [];
  }

  @override
  Future<TransactionFeeEstimate> estimateFee({
    required WalletAddressRecord from,
    required String assetSymbol,
    required double amount,
    String? toAddress,
  }) async {
    final vsize = BitcoinLocalSigner.estimateVsize(
      numInputs: 1,
      numOutputs: 2,
    );
    final quoted = await _quotedFeeRate();
    final satPerVb = quoted ?? BitcoinLocalSigner.defaultFeeRateSatPerVb;
    if (BitcoinTestnetBroadcast.enabledNow && quoted == null) {
      throw ArgumentError('A live Bitcoin fee is not available. Nothing was signed.');
    }

    final feeSat = vsize * satPerVb;
    final feeBtc = feeSat / 100000000;

    return TransactionFeeEstimate(
      networkFee: feeBtc,
      networkFeeAsset: AuvoraNetworkEnv.isTestnet ? 'tBTC' : 'BTC',
      networkFeeUsd: 0,
      arrivalLabel: 'About 10–40 minutes',
      explorerBaseUrl: explorerBaseUrl,
      isLive: quoted != null,
    );
  }

  Future<int?> _quotedFeeRate() async {
    try {
      final uri = Uri.parse('$_baseUrl/api/v1/fees/recommended');
      final response = await _http.get(uri).timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return null;
      final rate = decoded['halfHourFee'];
      if (rate is! num || rate <= 0) return null;
      return rate.toInt();
    } catch (_) {
      return null;
    }
  }

  /// Discover UTXOs for an address. Errors are not reported as an empty wallet.
  Future<BitcoinUtxoLookup> lookupUtxos(String address) async {
    try {
      final uri = Uri.parse('$_baseUrl/api/address/$address/utxo');
      final response = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        return const BitcoinUtxoLookup.unavailable();
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! List) {
        return const BitcoinUtxoLookup.invalid();
      }
      final utxos = <BitcoinUtxo>[];
      for (final item in decoded) {
        if (item is! Map) return const BitcoinUtxoLookup.invalid();
        final map = Map<String, dynamic>.from(item);
        final txid = map['txid'];
        final value = map['value'] ?? map['valueSatoshis'];
        if (txid is! String || value is! num || value <= 0) {
          return const BitcoinUtxoLookup.invalid();
        }
        if (!RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(txid) || isPlaceholderBitcoinTxid(txid)) {
          return const BitcoinUtxoLookup.invalid();
        }
        utxos.add(BitcoinUtxo.fromJson(map));
      }
      if (utxos.isEmpty) return const BitcoinUtxoLookup.empty();
      return BitcoinUtxoLookup.ready(utxos);
    } on FormatException {
      return const BitcoinUtxoLookup.invalid();
    } catch (_) {
      return const BitcoinUtxoLookup.unavailable();
    }
  }

  @override
  Future<TransactionDraft> buildTransaction({
    required WalletAddressRecord from,
    required String toAddress,
    required String assetSymbol,
    required double amount,
    String? memo,
    String? amountText,
  }) async {
    final targetMinor = AssetAmount.parseDecimal(
      amountText ?? amount.toString(),
      decimals: AssetAmount.btcDecimals,
      maxMinor: AssetAmount.maxBitcoinSats,
    );
    final targetSat = AssetAmount.toInt64(targetMinor);
    if (targetSat < BitcoinLocalSigner.dustThresholdSatoshis) {
      throw ArgumentError(
        'Transfer amount is below the Bitcoin dust threshold (546 satoshis / 0.00000546 BTC).',
      );
    }

    final quoted = await _quotedFeeRate();
    if (BitcoinTestnetBroadcast.enabledNow && quoted == null) {
      throw ArgumentError('A live Bitcoin fee is not available. Nothing was signed.');
    }
    final satPerVb = quoted ?? BitcoinLocalSigner.defaultFeeRateSatPerVb;

    final lookup = await lookupUtxos(from.address);
    switch (lookup.kind) {
      case BitcoinUtxoLookupKind.empty:
        throw ArgumentError('No spendable Bitcoin inputs were found.');
      case BitcoinUtxoLookupKind.unavailable:
        throw RpcBalanceException('Bitcoin inputs are unavailable. Nothing was signed.');
      case BitcoinUtxoLookupKind.invalid:
        throw ArgumentError('The Bitcoin network returned an unusable input list. Nothing was signed.');
      case BitcoinUtxoLookupKind.ready:
        break;
    }

    final BitcoinCoinSelection selection;
    try {
      selection = BitcoinLocalSigner.selectCoins(
        utxos: lookup.utxos,
        targetSatoshis: targetSat,
        satPerVb: satPerVb,
      );
    } on InsufficientBitcoinBalanceException {
      throw ArgumentError('This amount plus the network fee exceeds the spendable Bitcoin balance.');
    }
    if (selection.inputs.any((input) => isPlaceholderBitcoinTxid(input.txid))) {
      throw ArgumentError('Bitcoin refused an unusable input. Nothing was signed.');
    }

    final feeEstimate = TransactionFeeEstimate(
      networkFee: selection.feeSatoshis / 100000000,
      networkFeeAsset: AuvoraNetworkEnv.isTestnet ? 'tBTC' : 'BTC',
      networkFeeUsd: 0,
      arrivalLabel: 'About 10–40 minutes',
      explorerBaseUrl: explorerBaseUrl,
      isLive: quoted != null,
    );

    final payload = jsonEncode({
      'type': 'bitcoin-segwit-transfer',
      'from': from.address,
      'to': toAddress,
      'amountSatoshis': targetSat,
      'feeSatoshis': selection.feeSatoshis,
      'changeSatoshis': selection.changeSatoshis,
      'inputs': selection.inputs.map((u) => u.toJson()).toList(),
    });

    return TransactionDraft(
      chain: chain,
      fromAddress: from.address,
      toAddress: toAddress,
      assetSymbol: assetSymbol,
      amount: amount,
      memo: memo,
      estimatedFee: feeEstimate,
      unsignedPayload: payload,
      amountMinor: targetMinor,
    );
  }

  @override
  Future<String> signTransaction({
    required TransactionDraft draft,
    required String mnemonic,
    SecpDerivation secpDerivation = SecpDerivation.bip32,
  }) async {
    _rejectUnsignedInputs(draft.unsignedPayload);
    if (!BitcoinTestnetBroadcast.enabledNow) {
      return 'signed:${WalletCrypto.shortHash('${draft.fromAddress}:${draft.unsignedPayload}')}:local';
    }

    BitcoinTestnetBroadcast.assertAllowed(
      canBroadcastTestnet: ReleaseConfig.canBroadcastTestnet,
      liveBroadcastEnabled: ReleaseConfig.liveBroadcastEnabled,
      isTestnetEnv: AuvoraNetworkEnv.isTestnet,
      rpcUrl: _baseUrl,
    );

    final parsed = jsonDecode(draft.unsignedPayload) as Map<String, dynamic>;
    final targetSat = (parsed['amountSatoshis'] as num).toInt();
    final feeSat = (parsed['feeSatoshis'] as num).toInt();
    final changeSat = (parsed['changeSatoshis'] as num).toInt();
    final inputsJson = (parsed['inputs'] as List<dynamic>)
        .map((e) => BitcoinUtxo.fromJson(e as Map<String, dynamic>))
        .toList();

    final selection = BitcoinCoinSelection(
      inputs: inputsJson,
      amountSatoshis: targetSat,
      feeSatoshis: feeSat,
      changeSatoshis: changeSat,
      estimatedVsize: BitcoinLocalSigner.estimateVsize(
        numInputs: inputsJson.length,
        numOutputs: changeSat > 0 ? 2 : 1,
      ),
    );

    const signer = BitcoinLocalSigner();
    final result = signer.signP2wpkhTransaction(
      mnemonic: mnemonic,
      derivation: secpDerivation,
      expectedAddress: draft.fromAddress,
      selection: selection,
      recipientAddress: draft.toAddress,
      changeAddress: draft.fromAddress,
    );

    return jsonEncode({
      'rawTxHex': result.rawTxHex,
      'txid': result.txid,
    });
  }

  @override
  Future<TransactionSubmissionResult> broadcast({
    required TransactionDraft draft,
    required String signedPayload,
  }) async {
    if (!BitcoinTestnetBroadcast.enabledNow) {
      return TransactionSubmissionResult(
        id: 'preview-${chain.key}-${DateTime.now().millisecondsSinceEpoch}',
        hash: previewReference('${draft.unsignedPayload}:$signedPayload'),
        status: TxStatus.preview,
        explorerUrl: '',
        submittedAt: DateTime.now(),
        preview: true,
      );
    }

    BitcoinTestnetBroadcast.assertAllowed(
      canBroadcastTestnet: ReleaseConfig.canBroadcastTestnet,
      liveBroadcastEnabled: ReleaseConfig.liveBroadcastEnabled,
      isTestnetEnv: AuvoraNetworkEnv.isTestnet,
      rpcUrl: _baseUrl,
    );

    final parsed = jsonDecode(signedPayload) as Map<String, dynamic>;
    final rawTxHex = parsed['rawTxHex'] as String;
    final expectedTxid = parsed['txid'] as String;

    try {
      final uri = Uri.parse('$_baseUrl/api/tx');
      final response = await _http.post(
        uri,
        headers: {'Content-Type': 'text/plain'},
        body: rawTxHex,
      ).timeout(const Duration(seconds: 15));

      final body = response.body.trim();
      if (response.statusCode != 200 || !RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(body)) {
        return TransactionSubmissionResult(
          id: 'unknown-${chain.key}-${DateTime.now().millisecondsSinceEpoch}',
          hash: 'unknown:${WalletCrypto.shortHash(expectedTxid)}',
          status: TxStatus.unknown,
          explorerUrl: '',
          submittedAt: DateTime.now(),
          preview: false,
        );
      }

      return TransactionSubmissionResult(
        id: '${chain.key}-${DateTime.now().millisecondsSinceEpoch}',
        hash: body,
        status: TxStatus.pending,
        explorerUrl: '$explorerBaseUrl$body',
        submittedAt: DateTime.now(),
        preview: false,
      );
    } catch (_) {
      // The request may have reached the network. Do not submit a replacement.
      return TransactionSubmissionResult(
        id: 'unknown-${chain.key}-${DateTime.now().millisecondsSinceEpoch}',
        hash: 'unknown:${WalletCrypto.shortHash(expectedTxid)}',
        status: TxStatus.unknown,
        explorerUrl: '',
        submittedAt: DateTime.now(),
        preview: false,
      );
    }
  }

  void _rejectUnsignedInputs(String payload) {
    final decoded = jsonDecode(payload);
    if (decoded is! Map) {
      throw ArgumentError('Bitcoin transaction data is unusable. Nothing was signed.');
    }
    final inputs = decoded['inputs'];
    if (inputs is! List || inputs.isEmpty) {
      throw ArgumentError('Bitcoin transaction has no spendable inputs. Nothing was signed.');
    }
    for (final item in inputs) {
      if (item is! Map) {
        throw ArgumentError('Bitcoin transaction data is unusable. Nothing was signed.');
      }
      final txid = item['txid'];
      if (txid is! String ||
          !RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(txid) ||
          isPlaceholderBitcoinTxid(txid)) {
        throw ArgumentError('Bitcoin refused an unusable input. Nothing was signed.');
      }
    }
  }

  @override
  Future<EndpointHealth> ping() async {
    return EndpointHealth(
      chain: chain,
      endpoint: _baseUrl,
      latencyMs: 75,
      state: EndpointState.healthy,
      lastCheckedAt: DateTime.now(),
      failoverCount: 0,
    );
  }
}

enum BitcoinUtxoLookupKind { ready, empty, unavailable, invalid }

class BitcoinUtxoLookup {
  const BitcoinUtxoLookup._(this.kind, this.utxos);

  const BitcoinUtxoLookup.ready(List<BitcoinUtxo> utxos) : this._(BitcoinUtxoLookupKind.ready, utxos);
  const BitcoinUtxoLookup.empty() : this._(BitcoinUtxoLookupKind.empty, const <BitcoinUtxo>[]);
  const BitcoinUtxoLookup.unavailable() : this._(BitcoinUtxoLookupKind.unavailable, const <BitcoinUtxo>[]);
  const BitcoinUtxoLookup.invalid() : this._(BitcoinUtxoLookupKind.invalid, const <BitcoinUtxo>[]);

  final BitcoinUtxoLookupKind kind;
  final List<BitcoinUtxo> utxos;
}
