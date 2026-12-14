import 'dart:convert';

import 'package:http/http.dart' as http;

import '../connections/tron_local_signer.dart';
import '../crypto/wallet_crypto.dart';
import '../portfolio/models.dart';
import '../release/auvora_qa_local_trc20.dart';
import '../release/network_env.dart';
import '../release/release_config.dart';
import 'asset_amount.dart';
import 'blockchain_adapter.dart';
import 'evm_json_rpc.dart';
import 'models.dart';
import 'rpc_endpoints.dart';
import 'token_balance.dart';
import 'tron_node_transaction.dart';
import 'tron_testnet_broadcast.dart';
import 'verified_token_catalog.dart';

/// Public Tron mainnet HTTP API. Isolated QA must not use this for account state.
const String tronPublicMainnetHttp = 'https://api.trongrid.io';

/// Testnet and QA builds refuse public Tron account-state reads.
bool tronPublicAccountReadAllowed({required bool testnet}) => !testnet;

class TronRpcBlockchainAdapter implements BlockchainAdapter {
  TronRpcBlockchainAdapter({
    required this.providerCode,
    required this.explorerBaseUrl,
    this.baseUrl,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  @override
  ChainId get chain => ChainId.tron;

  @override
  final String providerCode;

  final String explorerBaseUrl;
  final String? baseUrl;
  final http.Client _http;

  String get _baseUrl {
    final override = baseUrl?.trim();
    if (override != null && override.isNotEmpty) return override;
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
    final local = AuvoraQaLocalTrc20.lookup(symbol);
    if (local != null) {
      return _localDisposableTokenBalance(owner, local.contract, local.decimals);
    }
    final token = VerifiedTokenCatalog.tokens.where(
      (item) => item.network == 'tron' && item.symbol.toUpperCase() == symbol.toUpperCase() && item.standard == 'TRC20',
    );
    if (token.length != 1) {
      throw RpcBalanceException('Token balance is not available for $symbol on Tron.');
    }
    final parameter = tronBalanceOfParameter(owner);
    // Official TRC20 contracts are mainnet contracts. An isolated testnet wallet
    // must not read public account balances from api.trongrid.io.
    if (!tronPublicAccountReadAllowed(testnet: AuvoraNetworkEnv.isTestnet)) {
      throw RpcBalanceException(
        'Isolated Tron does not read public mainnet token balances.',
        endpoint: tronPublicMainnetHttp,
      );
    }
    final tokenBase = _baseUrl;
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

  Future<double> _localDisposableTokenBalance(
    String owner,
    String contract,
    int decimals,
  ) async {
    final endpoint = _baseUrl;
    final host = Uri.tryParse(endpoint)?.host;
    if (host != '127.0.0.1' && host != 'localhost') {
      throw RpcBalanceException(
        'Isolated TRC20 reads only the local node.',
        endpoint: endpoint,
      );
    }
    if (contract == AuvoraQaLocalTrc20.officialTronUsdt) {
      throw RpcBalanceException(
        'Isolated Tron does not read the official USDT contract.',
        endpoint: endpoint,
      );
    }
    final response = await _http
        .post(
          Uri.parse('$endpoint/wallet/triggerconstantcontract'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'owner_address': owner,
            'contract_address': contract,
            'function_selector': 'balanceOf(address)',
            'parameter': tronBalanceOfParameter(owner),
            'visible': true,
          }),
        )
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw RpcBalanceException('Local TRC20 balance is unavailable.', endpoint: endpoint);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      throw RpcBalanceException('Local TRC20 balance response was invalid.', endpoint: endpoint);
    }
    final constant = decoded['constant_result'];
    if (constant is! List || constant.isEmpty || constant.first is! String) {
      throw RpcBalanceException('Local TRC20 balance response was invalid.', endpoint: endpoint);
    }
    final minor = decodeUint256(constant.first as String);
    return double.parse(formatTokenUnits(minor, decimals));
  }

  @override
  Future<List<PortfolioTx>> getHistory({
    required WalletAddressRecord address,
  }) async {
    final uri = Uri.parse('$_baseUrl/v1/accounts/${address.address}/transactions').replace(
      queryParameters: const {
        'only_confirmed': 'true',
        'limit': '20',
        'order_by': 'block_timestamp,desc',
      },
    );
    final response = await _http.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw RpcBalanceException('Tron history is unavailable.', endpoint: _baseUrl);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      throw RpcBalanceException('Tron history response was invalid.', endpoint: _baseUrl);
    }
    return parseTronNativeHistory(
      ownerBase58: address.address,
      payload: Map<String, dynamic>.from(decoded),
    );
  }

  @override
  Future<TransactionFeeEstimate> estimateFee({
    required WalletAddressRecord from,
    required String assetSymbol,
    required double amount,
    String? toAddress,
  }) async {
    if (assetSymbol.toUpperCase() != 'TRX' || toAddress == null || toAddress.trim().isEmpty) {
      return _staticFee();
    }
    try {
      final resources = await _post('/wallet/getaccountresource', {
        'address': from.address,
        'visible': true,
      });
      final recipient = await _post('/wallet/getaccount', {
        'address': toAddress.trim(),
        'visible': true,
      });
      final parameters = await _post('/wallet/getchainparameters', {});
      final chain = parameters['chainParameter'];
      final feeSun = quoteTronNativeFeeSun(
        freeNetLimit: _intField(resources, 'freeNetLimit'),
        freeNetUsed: _intField(resources, 'freeNetUsed'),
        netLimit: _intField(resources, 'NetLimit'),
        netUsed: _intField(resources, 'NetUsed'),
        sunPerBandwidth: _chainParameter(chain, 'getTransactionFee', 1000),
        bandwidthPoints: tronNativeTransferBandwidth,
        recipientActivated: tronAccountActivated(recipient),
        createAccountFeeSun: tronCreateAccountFeeSun(
          systemContractFeeSun: _chainParameter(chain, 'getCreateNewAccountFeeInSystemContract', 0),
          legacyCreateFeeSun: _chainParameter(chain, 'getCreateAccountFee', 1000000),
        ),
      );
      return TransactionFeeEstimate(
        networkFee: feeSun / TronLocalSigner.sunPerTrx,
        networkFeeAsset: 'TRX',
        networkFeeUsd: 0,
        arrivalLabel: 'Usually under a minute',
        explorerBaseUrl: explorerBaseUrl,
        feeMinorUnits: '$feeSun',
        isLive: true,
      );
    } catch (_) {
      return _staticFee();
    }
  }

  TransactionFeeEstimate _staticFee() {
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

    final fee = await estimateFee(
      from: from,
      assetSymbol: assetSymbol,
      amount: amount,
      toAddress: toAddress,
    );
    if (TronTestnetBroadcast.enabledNow && !fee.isLive) {
      throw ArgumentError('A live Tron fee is not available. Nothing was signed.');
    }
    if (TronTestnetBroadcast.enabledNow && assetSymbol.toUpperCase() != 'TRX') {
      throw ArgumentError('Transfers for this asset are not available yet. Nothing was signed.');
    }

    final String payload;
    if (TronTestnetBroadcast.enabledNow) {
      TronTestnetBroadcast.assertAllowed(
        canBroadcastTestnet: ReleaseConfig.canBroadcastTestnet,
        liveBroadcastEnabled: ReleaseConfig.liveBroadcastEnabled,
        isTestnetEnv: AuvoraNetworkEnv.isTestnet,
        rpcUrl: _baseUrl,
      );
      final created = await _post('/wallet/createtransaction', {
        'owner_address': from.address,
        'to_address': toAddress,
        'amount': amountSun,
        'visible': true,
      });
      final txId = created['txID'];
      final rawDataHex = created['raw_data_hex'];
      if (txId is! String || txId.length != 64 || rawDataHex is! String || rawDataHex.isEmpty) {
        throw ArgumentError('The Tron network did not build this transfer. Nothing was signed.');
      }
      payload = jsonEncode({
        'type': 'tron-node-transfer',
        'genesisBlockId': await _genesisBlockId(),
        'maxFeeLimitSun': 0,
        'transaction': created,
      });
    } else {
      final header = await _latestBlockHeader();
      final now = DateTime.now().millisecondsSinceEpoch;
      payload = jsonEncode({
        'type': 'tron-trx-transfer',
        'ownerHex': ownerHex,
        'toHex': toHex,
        'amountSun': amountSun,
        'refBlockBytes': header.refBlockBytes,
        'refBlockHash': header.refBlockHash,
        'expirationMs': now + 60000,
        'timestampMs': now,
      });
    }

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
    if (parsed['type'] == 'tron-node-transfer') {
      final transaction = Map<String, dynamic>.from(parsed['transaction'] as Map);
      final rawDataHex = transaction['raw_data_hex'];
      if (rawDataHex is! String || rawDataHex.isEmpty) {
        throw ArgumentError('The Tron network did not build this transfer. Nothing was signed.');
      }
      final amountSun = draft.amountMinor;
      if (amountSun == null) {
        throw ArgumentError('The Tron amount was incomplete. Nothing was signed.');
      }
      requireApprovedTronNodeTransaction(
        transaction: transaction,
        ownerBase58: draft.fromAddress,
        recipientBase58: draft.toAddress,
        amount: amountSun,
        connectedGenesisBlockId: await _genesisBlockId(),
        approvedGenesisBlockId: parsed['genesisBlockId'] as String?,
        tokenContractBase58: parsed['tokenContract'] as String?,
        maxFeeLimitSun: (parsed['maxFeeLimitSun'] as num?)?.toInt() ?? 0,
        nowMs: DateTime.now().millisecondsSinceEpoch,
      );
      final signature = const TronLocalSigner().signatureForRawData(
        mnemonic: mnemonic,
        rawDataHex: rawDataHex,
        derivation: secpDerivation,
        expectedAddress: draft.fromAddress,
      );
      transaction['signature'] = [signature];
      return jsonEncode(transaction);
    }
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

  Future<String> _genesisBlockId() async {
    final block = await _post('/wallet/getblockbynum', {'num': 0});
    final id = block['blockID'];
    if (id is! String || id.length != 64) {
      throw ArgumentError('The Tron chain identity was incomplete. Nothing was signed.');
    }
    final normalized = id.toLowerCase();
    if (TronTestnetBroadcast.refusedGenesisBlockIds.contains(normalized)) {
      throw ArgumentError('Refusing a public Tron chain. Nothing was signed.');
    }
    return normalized;
  }

  Future<Map<String, dynamic>> _post(String path, Object body) async {
    final response = await _http
        .post(
          Uri.parse('$_baseUrl$path'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw RpcBalanceException('Tron network data is unavailable.', endpoint: _baseUrl);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      throw RpcBalanceException('Tron network data was invalid.', endpoint: _baseUrl);
    }
    final data = Map<String, dynamic>.from(decoded);
    if (data['Error'] != null) {
      throw RpcBalanceException('Tron network data was invalid.', endpoint: _baseUrl);
    }
    return data;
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

/// Bandwidth a native TRX transfer consumes. Quoted only when free bandwidth is short.
const int tronNativeTransferBandwidth = 270;

/// Newer chains publish the system-contract fee. Older private chains publish only the legacy fee.
int tronCreateAccountFeeSun({
  required int systemContractFeeSun,
  required int legacyCreateFeeSun,
}) {
  return systemContractFeeSun > 0 ? systemContractFeeSun : legacyCreateFeeSun;
}

int quoteTronNativeFeeSun({
  required int freeNetLimit,
  required int freeNetUsed,
  required int netLimit,
  required int netUsed,
  required int sunPerBandwidth,
  required int bandwidthPoints,
  required bool recipientActivated,
  required int createAccountFeeSun,
}) {
  final available = (freeNetLimit - freeNetUsed) + (netLimit - netUsed);
  var fee = available >= bandwidthPoints ? 0 : bandwidthPoints * sunPerBandwidth;
  if (!recipientActivated) fee += createAccountFeeSun;
  return fee;
}

bool tronAccountActivated(Map<String, dynamic> account) {
  if (account.isEmpty || account['Error'] != null) return false;
  return account['address'] != null || account['create_time'] != null || account['balance'] != null;
}

int _intField(Map<String, dynamic> data, String key) {
  final value = data[key];
  return value is num ? value.toInt() : 0;
}

int _chainParameter(Object? parameters, String key, int fallback) {
  if (parameters is! List) return fallback;
  for (final item in parameters) {
    if (item is Map && item['key'] == key && item['value'] is num) {
      return (item['value'] as num).toInt();
    }
  }
  return fallback;
}

List<PortfolioTx> parseTronNativeHistory({
  required String ownerBase58,
  required Map<String, dynamic> payload,
}) {
  final rows = payload['data'];
  if (rows is! List) {
    throw const FormatException('Tron history response was invalid.');
  }
  final txs = <PortfolioTx>[];
  for (final row in rows) {
    if (row is! Map) continue;
    final tx = _nativeTransferRow(ownerBase58, Map<String, dynamic>.from(row));
    if (tx != null) txs.add(tx);
  }
  return txs;
}

PortfolioTx? _nativeTransferRow(String ownerBase58, Map<String, dynamic> row) {
  final hash = row['txID'];
  if (hash is! String || hash.length != 64) return null;
  final raw = row['raw_data'];
  if (raw is! Map) return null;
  final contracts = raw['contract'];
  if (contracts is! List || contracts.isEmpty || contracts.first is! Map) return null;
  final contract = Map<String, dynamic>.from(contracts.first as Map);
  if (contract['type'] != 'TransferContract') return null;
  final parameter = contract['parameter'];
  if (parameter is! Map) return null;
  final value = parameter['value'];
  if (value is! Map) return null;
  final amount = value['amount'];
  if (amount is! num) return null;
  String party(Object? rawAddress) {
    if (rawAddress is! String || rawAddress.isEmpty) {
      throw const FormatException('Tron history response was invalid.');
    }
    if (rawAddress.startsWith('T') && rawAddress.length == 34) return rawAddress;
    final body = rawAddress.startsWith('0x') ? rawAddress.substring(2) : rawAddress;
    final hex21 = body.length == 40 ? '41$body' : body;
    return TronLocalSigner.hexToAddress(hex21);
  }

  final from = party(value['owner_address']);
  final to = party(value['to_address']);
  if (from != ownerBase58 && to != ownerBase58) return null;
  final ret = row['ret'];
  final contractRet = ret is List && ret.isNotEmpty && ret.first is Map
      ? (ret.first as Map)['contractRet']
      : null;
  final success = contractRet == null || contractRet == 'SUCCESS';
  final timestampMs = row['block_timestamp'];
  final timestamp = timestampMs is num
      ? DateTime.fromMillisecondsSinceEpoch(timestampMs.toInt(), isUtc: true)
      : DateTime.now().toUtc();
  final block = row['blockNumber'];
  return PortfolioTx(
    id: hash,
    type: from == ownerBase58 ? TxType.send : TxType.receive,
    status: success ? TxStatus.completed : TxStatus.failed,
    network: AssetNetwork.tron,
    assetTicker: 'TRX',
    amount: amount.toInt() / TronLocalSigner.sunPerTrx,
    amountUsd: 0,
    timestamp: timestamp,
    from: from,
    to: to,
    hash: hash,
    blockNumber: block is num ? block.toInt() : null,
    confirmedAt: success ? timestamp : null,
  );
}
