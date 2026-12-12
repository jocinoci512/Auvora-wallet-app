import 'dart:convert';

import 'package:http/http.dart' as http;

import '../connections/tron_local_signer.dart';
import '../crypto/wallet_crypto.dart';
import '../portfolio/models.dart';
import '../release/network_env.dart';
import '../release/release_config.dart';
import 'asset_amount.dart';
import 'blockchain_adapter.dart';
import 'evm_json_rpc.dart';
import 'models.dart';
import 'rpc_endpoints.dart';
import 'token_balance.dart';
import 'tron_testnet_broadcast.dart';
import 'verified_token_catalog.dart';

class TronRpcBlockchainAdapter implements BlockchainAdapter {
  TronRpcBlockchainAdapter({
    required this.providerCode,
    required this.explorerBaseUrl,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  @override
  ChainId get chain => ChainId.tron;

  @override
  final String providerCode;

  final String explorerBaseUrl;
  final http.Client _http;

  String get _baseUrl {
    final urls = RpcEndpoints.urlsFor(ChainId.tron);
    if (urls.isNotEmpty) return urls.first;
    return AuvoraNetworkEnv.isTestnet
        ? 'https://nile.trongrid.io'
        : 'https://api.trongrid.io';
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
        AssetNetwork.tron,
        index: accountIndex,
        derivation: secpDerivation,
      ),
      derivationPath: WalletCrypto.derivationPathFor(
        AssetNetwork.tron,
        accountIndex: accountIndex,
      ),
      label: AuvoraNetworkEnv.displayName(AssetNetwork.tron),
    );
  }

  @override
  Future<double> getBalance({
    required WalletAddressRecord address,
    required String assetSymbol,
  }) async {
    if (assetSymbol.toUpperCase() != 'TRX') {
      return _tokenBalance(address.address, assetSymbol);
    }

    try {
      final uri = Uri.parse('$_baseUrl/wallet/getaccount');
      final response = await _http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'address': address.address}),
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        throw RpcBalanceException('Tron balance is unavailable.', endpoint: _baseUrl);
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        throw RpcBalanceException('Tron balance response was invalid.', endpoint: _baseUrl);
      }
      final data = Map<String, dynamic>.from(decoded);
      final balance = data['balance'];
      final sun = balance == null ? 0 : (balance is num ? balance.toInt() : null);
      if (sun == null) {
        throw RpcBalanceException('Tron balance response was invalid.', endpoint: _baseUrl);
      }
      return sun / TronLocalSigner.sunPerTrx;
    } on RpcBalanceException {
      rethrow;
    } catch (_) {
      throw RpcBalanceException('Tron balance is unavailable.', endpoint: _baseUrl);
    }
  }

  Future<double> _tokenBalance(String owner, String symbol) async {
    final token = VerifiedTokenCatalog.tokens.where(
      (item) => item.network == 'tron' && item.symbol.toUpperCase() == symbol.toUpperCase() && item.standard == 'TRC20',
    );
    if (token.length != 1) {
      throw RpcBalanceException('Token balance is not available for $symbol on Tron.');
    }
    final parameter = tronBalanceOfParameter(owner);
    // The verified USDT contract is a mainnet contract. Nile would not answer it.
    final tokenBase = AuvoraNetworkEnv.isTestnet ? 'https://api.trongrid.io' : _baseUrl;
    final response = await _http.post(
      Uri.parse('$tokenBase/wallet/triggerconstantcontract'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'owner_address': owner,
        'contract_address': token.single.contractOrMint,
        'function_selector': 'balanceOf(address)',
        'parameter': parameter,
        'visible': true,
      }),
    ).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw RpcBalanceException('Tron token balance is unavailable.');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      throw RpcBalanceException('Tron token balance response was invalid.');
    }
    final result = decoded['result'];
    if (result is Map && result['result'] == false) {
      throw RpcBalanceException('Tron token balance response was invalid.');
    }
    final constant = decoded['constant_result'];
    if (constant is! List || constant.isEmpty || constant.first is! String) {
      throw RpcBalanceException('Tron token balance response was invalid.');
    }
    final minor = decodeUint256(constant.first as String);
    return double.parse(formatTokenUnits(minor, token.single.decimals));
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
    final feeTrx = TronLocalSigner.estimateTrxFee(hasBandwidth: false);
    return TransactionFeeEstimate(
      networkFee: feeTrx,
      networkFeeAsset: 'TRX',
      networkFeeUsd: 0,
      arrivalLabel: 'Usually under a minute',
      explorerBaseUrl: explorerBaseUrl,
      isLive: false,
    );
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
    final amountMinor = AssetAmount.parseDecimal(
      amountText ?? amount.toString(),
      decimals: AssetAmount.trxDecimals,
      maxMinor: AssetAmount.maxInt64,
    );
    final amountSun = AssetAmount.toInt64(amountMinor);

    final ownerHex = TronLocalSigner.addressToHex(from.address);
    final toHex = TronLocalSigner.addressToHex(toAddress);

    final header = await _latestBlockHeader();
    final refBlockBytes = header.refBlockBytes;
    final refBlockHash = header.refBlockHash;

    final now = DateTime.now().millisecondsSinceEpoch;
    final expiration = now + 60000; // 60s expiration

    final fee = await estimateFee(from: from, assetSymbol: assetSymbol, amount: amount);
    if (TronTestnetBroadcast.enabledNow && !fee.isLive) {
      throw ArgumentError('A live Tron fee is not available. Nothing was signed.');
    }

    final payload = jsonEncode({
      'type': 'tron-trx-transfer',
      'ownerHex': ownerHex,
      'toHex': toHex,
      'amountSun': amountSun,
      'refBlockBytes': refBlockBytes,
      'refBlockHash': refBlockHash,
      'expirationMs': expiration,
      'timestampMs': now,
    });

    return TransactionDraft(
      chain: chain,
      fromAddress: from.address,
      toAddress: toAddress,
      assetSymbol: assetSymbol,
      amount: amount,
      memo: memo,
      estimatedFee: fee,
      unsignedPayload: payload,
      amountMinor: amountMinor,
    );
  }

  Future<({String refBlockBytes, String refBlockHash})> _latestBlockHeader() async {
    try {
      final uri = Uri.parse('$_baseUrl/wallet/getnowblock');
      final response = await _http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: '{}',
      ).timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) {
        throw RpcBalanceException('Tron block data is unavailable. Nothing was signed.');
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        throw ArgumentError('Tron block data was unusable. Nothing was signed.');
      }
      final data = Map<String, dynamic>.from(decoded);
      final blockId = data['blockID'];
      final header = data['block_header'];
      if (blockId is! String || blockId.length < 32 || header is! Map) {
        throw ArgumentError('Tron block data was unusable. Nothing was signed.');
      }
      final rawData = header['raw_data'];
      if (rawData is! Map) {
        throw ArgumentError('Tron block data was unusable. Nothing was signed.');
      }
      final number = rawData['number'];
      if (number is! num || number <= 0) {
        throw ArgumentError('Tron block data was unusable. Nothing was signed.');
      }
      return (
        refBlockBytes: (number.toInt() & 0xffff).toRadixString(16).padLeft(4, '0'),
        refBlockHash: blockId.substring(16, 32),
      );
    } on RpcBalanceException {
      rethrow;
    } on ArgumentError {
      rethrow;
    } catch (_) {
      throw RpcBalanceException('Tron block data is unavailable. Nothing was signed.');
    }
  }

  @override
  Future<String> signTransaction({
    required TransactionDraft draft,
    required String mnemonic,
    SecpDerivation secpDerivation = SecpDerivation.bip32,
  }) async {
    if (!TronTestnetBroadcast.enabledNow) {
      return 'signed:${WalletCrypto.shortHash('${draft.fromAddress}:${draft.unsignedPayload}')}:local';
    }

    TronTestnetBroadcast.assertAllowed(
      canBroadcastTestnet: ReleaseConfig.canBroadcastTestnet,
      liveBroadcastEnabled: ReleaseConfig.liveBroadcastEnabled,
      isTestnetEnv: AuvoraNetworkEnv.isTestnet,
      rpcUrl: _baseUrl,
    );

    final parsed = jsonDecode(draft.unsignedPayload) as Map<String, dynamic>;
    final txData = TronTransactionData(
      refBlockBytes: parsed['refBlockBytes'] as String,
      refBlockHash: parsed['refBlockHash'] as String,
      expirationMs: (parsed['expirationMs'] as num).toInt(),
      timestampMs: (parsed['timestampMs'] as num).toInt(),
      ownerAddressHex: parsed['ownerHex'] as String,
      toAddressHex: parsed['toHex'] as String,
      amountSun: (parsed['amountSun'] as num).toInt(),
    );

    const signer = TronLocalSigner();
    final signedMap = signer.signTransaction(
      mnemonic: mnemonic,
      txData: txData,
      derivation: secpDerivation,
      expectedAddress: draft.fromAddress,
    );

    return jsonEncode(signedMap);
  }

  @override
  Future<TransactionSubmissionResult> broadcast({
    required TransactionDraft draft,
    required String signedPayload,
  }) async {
    if (!TronTestnetBroadcast.enabledNow) {
      return TransactionSubmissionResult(
        id: 'preview-${chain.key}-${DateTime.now().millisecondsSinceEpoch}',
        hash: previewReference('${draft.unsignedPayload}:$signedPayload'),
        status: TxStatus.preview,
        explorerUrl: '',
        submittedAt: DateTime.now(),
        preview: true,
      );
    }

    TronTestnetBroadcast.assertAllowed(
      canBroadcastTestnet: ReleaseConfig.canBroadcastTestnet,
      liveBroadcastEnabled: ReleaseConfig.liveBroadcastEnabled,
      isTestnetEnv: AuvoraNetworkEnv.isTestnet,
      rpcUrl: _baseUrl,
    );

    final signedMap = jsonDecode(signedPayload) as Map<String, dynamic>;
    final txId = signedMap['txID'] as String;

    try {
      final uri = Uri.parse('$_baseUrl/wallet/broadcasttransaction');
      final response = await _http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: signedPayload,
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        return TransactionSubmissionResult(
          id: 'unknown-${chain.key}-${DateTime.now().millisecondsSinceEpoch}',
          hash: 'unknown:${WalletCrypto.shortHash(txId)}',
          status: TxStatus.unknown,
          explorerUrl: '',
          submittedAt: DateTime.now(),
          preview: false,
        );
      }
      final resData = jsonDecode(response.body);
      if (resData is! Map || resData['result'] != true) {
        return TransactionSubmissionResult(
          id: '${chain.key}-${DateTime.now().millisecondsSinceEpoch}',
          hash: txId,
          status: TxStatus.failed,
          explorerUrl: '',
          submittedAt: DateTime.now(),
          preview: false,
        );
      }

      return TransactionSubmissionResult(
        id: '${chain.key}-${DateTime.now().millisecondsSinceEpoch}',
        hash: txId,
        status: TxStatus.pending,
        explorerUrl: '$explorerBaseUrl$txId',
        submittedAt: DateTime.now(),
        preview: false,
      );
    } catch (_) {
      // The request may have reached the network. Do not submit a replacement.
      return TransactionSubmissionResult(
        id: 'unknown-${chain.key}-${DateTime.now().millisecondsSinceEpoch}',
        hash: 'unknown:${WalletCrypto.shortHash(txId)}',
        status: TxStatus.unknown,
        explorerUrl: '',
        submittedAt: DateTime.now(),
        preview: false,
      );
    }
  }

  @override
  Future<EndpointHealth> ping() async {
    return EndpointHealth(
      chain: chain,
      endpoint: _baseUrl,
      latencyMs: 80,
      state: EndpointState.healthy,
      lastCheckedAt: DateTime.now(),
      failoverCount: 0,
    );
  }
}
