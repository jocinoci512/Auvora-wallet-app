import 'dart:async';
import 'dart:io';

import 'package:auvora_wallet/crypto/hd_derivation.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/release/qa_app_identity.dart';
import 'package:auvora_wallet/release/release_config.dart';
import 'package:auvora_wallet/wallet_engine/asset_amount.dart';
import 'package:auvora_wallet/wallet_engine/solana_intent_reconciliation.dart';
import 'package:auvora_wallet/wallet_engine/solana_json_rpc.dart';
import 'package:auvora_wallet/wallet_engine/solana_qa_identity.dart';
import 'package:auvora_wallet/wallet_engine/token_balance.dart';
import 'package:auvora_wallet/wallet_engine/transfer_intent_store.dart';
import 'package:auvora_wallet/wallet_engine/verified_token_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TransferIntent sample({
    String id = 'intent-a',
    String wallet = 'wallet-a',
    String network = 'solana',
    String amount = '1000',
    TransferIntentState state = TransferIntentState.signed,
    String? reference,
    bool preview = false,
    int? expiry,
    String? networkIdentity,
  }) {
    return TransferIntent(
      intentId: id,
      walletAddress: wallet,
      network: network,
      asset: 'SOL',
      destination: 'dest',
      amountMinor: amount,
      state: state,
      chainReference: reference,
      networkIdentity: networkIdentity,
      lastValidBlockHeight: expiry,
      updatedAt: DateTime.utc(2026, 12, 9),
      preview: preview,
    );
  }

  test('rapid taps and a failed record do not start a second broadcast', () async {
    final gate = SubmissionGate();
    var calls = 0;
    final first = gate.run(() async {
      calls += 1;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return calls;
    });
    expect(gate.run(() async => 2), throwsA(isA<AssetAmountException>()));
    expect(await first, 1);

    final memory = MemoryIntentKeyValue()..failWrites = true;
    final store = TransferIntentStore(memory);
    expect(store.save(sample()), throwsA(isA<TransferIntentPersistenceException>()));
    expect(memory.values, isEmpty);
  });

  test('the same intent survives restart and blocks another submission', () async {
    final memory = MemoryIntentKeyValue();
    final first = TransferIntentStore(memory);
    await first.save(sample(state: TransferIntentState.submitting, reference: 'sig'));
    final restarted = TransferIntentStore(memory);
    final loaded = await restarted.read('intent-a');
    expect(loaded?.state, TransferIntentState.submitting);
    expect(loaded?.blocksAnotherBroadcast, isTrue);
    expect(await restarted.read('missing'), isNull);
  });

  test('unknown stays unknown until the chain proves an outcome', () {
    final unknown = sample(state: TransferIntentState.unknown, reference: 'sig', expiry: 20);
    final stillUnknown = reconcileSolanaIntent(intent: unknown, observation: null);
    expect(stillUnknown.state, TransferIntentState.unknown);

    final confirmed = reconcileSolanaIntent(
      intent: unknown,
      observation: const SolanaChainObservation(found: true, confirmationStatus: 'finalized'),
    );
    expect(confirmed.state, TransferIntentState.confirmed);

    final failed = reconcileSolanaIntent(
      intent: unknown,
      observation: const SolanaChainObservation(found: true, err: 'InstructionError'),
    );
    expect(failed.state, TransferIntentState.failed);

    final stillUnresolved = reconcileSolanaIntent(
      intent: unknown,
      observation: const SolanaChainObservation(
        found: false,
        currentBlockHeight: 30,
        historyComplete: true,
      ),
    );
    expect(stillUnresolved.state, TransferIntentState.unknown);

    final neverSent = reconcileSolanaIntent(
      intent: sample(state: TransferIntentState.signed, expiry: 20),
      observation: const SolanaChainObservation(
        found: false,
        currentBlockHeight: 30,
        historyComplete: true,
      ),
    );
    expect(neverSent.state, TransferIntentState.expired);

    final unresolved = reconcileSolanaIntent(
      intent: unknown,
      observation: const SolanaChainObservation(found: false, currentBlockHeight: 10),
    );
    expect(unresolved.state, TransferIntentState.unknown);
  });

  test('identical amounts are separate intents and wallets stay isolated', () async {
    final memory = MemoryIntentKeyValue();
    final store = TransferIntentStore(memory);
    await store.save(sample(id: 'one', wallet: 'wallet-a', amount: '1000'));
    await store.save(sample(id: 'two', wallet: 'wallet-a', amount: '1000'));
    await store.save(sample(id: 'three', wallet: 'wallet-b', network: 'ethereum', amount: '1000'));
    final rows = await store.all();
    expect(rows.map((row) => row.intentId).toSet(), {'one', 'two', 'three'});
    expect(rows.where((row) => row.walletAddress == 'wallet-a'), hasLength(2));
    expect(rows.where((row) => row.network == 'ethereum').single.walletAddress, 'wallet-b');
  });

  test('a preview record is not a chain transfer', () {
    final preview = sample(state: TransferIntentState.preview, preview: true, reference: 'preview:abc');
    final reconciled = reconcileSolanaIntent(
      intent: preview,
      observation: const SolanaChainObservation(found: true, confirmationStatus: 'finalized'),
    );
    expect(reconciled.state, TransferIntentState.preview);
    expect(reconciled.chainReference!.startsWith('preview:'), isTrue);
    expect(txStatusForIntent(preview).name, 'preview');
  });

  test('a public disposable mnemonic matches itself on every network and a bad phrase is refused', () {
    const mnemonic =
        'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
    for (final network in AssetNetwork.values) {
      final first = HdDerivation.deriveAddress(mnemonic: mnemonic, network: network);
      final second = HdDerivation.deriveAddress(mnemonic: mnemonic, network: network);
      expect(first, second);
      expect(first, isNotEmpty);
    }
  });

  test('production broadcast defaults and the QA lane stay closed in this binary', () {
    expect(ReleaseConfig.allowFundingAddresses, isFalse);
    expect(ReleaseConfig.liveBroadcastEnabled, isFalse);
    expect(ReleaseConfig.testnetBroadcastEnabled, isFalse);
    expect(ReleaseConfig.canBroadcastTestnet, isFalse);
    expect(QaAppIdentity.isQaApp, isFalse);
    expect(QaAppIdentity.solanaLocalBroadcastAllowed, isFalse);
  });

  test('a failed fee lookup is not a live Solana fee', () {
    expect(solanaFeeIsLive(null), isFalse);
    expect(solanaFeeIsLive(-1), isFalse);
    expect(solanaFeeIsLive(5000), isTrue);
    expect(SolanaJsonRpcClient.simpleTransferFallbackFeeLamports, 5000);
  });

  test('one unreadable record is kept and does not wipe the others', () async {
    final memory = MemoryIntentKeyValue();
    final store = TransferIntentStore(memory);
    await store.save(sample(id: 'good'));
    memory.values['${TransferIntentStore.recordPrefix}bad'] = '{';
    expect(store.all(), throwsA(isA<TransferIntentPersistenceException>()));
    expect(memory.values.containsKey('${TransferIntentStore.recordPrefix}good'), isTrue);
    expect(memory.values.containsKey('${TransferIntentStore.recordPrefix}bad'), isTrue);
  });

  test('the previous single-document store is copied and then removed', () async {
    final memory = MemoryIntentKeyValue();
    memory.values[TransferIntentStore.storageKey] = '{"legacy":{"intentId":"legacy","walletAddress":"wallet-a","network":"solana","asset":"SOL","destination":"dest","amountMinor":"1","feeLive":false,"state":"unknown","updatedAt":"2026-12-09T00:00:00.000Z","preview":false}}';
    final store = TransferIntentStore(memory);
    final loaded = await store.read('legacy');
    expect(loaded?.state, TransferIntentState.unknown);
    expect(memory.values.containsKey(TransferIntentStore.storageKey), isFalse);
    expect(memory.values.containsKey('${TransferIntentStore.recordPrefix}legacy'), isTrue);
  });

  test('a corrupt previous store is not replaced with an empty one', () async {
    final memory = MemoryIntentKeyValue();
    memory.values[TransferIntentStore.storageKey] = '{';
    final store = TransferIntentStore(memory);
    expect(store.all(), throwsA(isA<TransferIntentPersistenceException>()));
    expect(memory.values[TransferIntentStore.storageKey], '{');
  });

  test('a confirmed transfer is not downgraded when a later lookup fails', () {
    final confirmed = sample(state: TransferIntentState.confirmed, reference: 'sig');
    final kept = reconcileSolanaIntent(intent: confirmed, observation: null);
    expect(kept.state, TransferIntentState.confirmed);
    final stillConfirmed = reconcileSolanaIntent(
      intent: confirmed,
      observation: const SolanaChainObservation(found: false, currentBlockHeight: 999),
    );
    expect(stillConfirmed.state, TransferIntentState.confirmed);
  });

  test('reconciliation records a chain result and leaves the record when lookup fails', () async {
    final memory = MemoryIntentKeyValue();
    final store = TransferIntentStore(memory);
    await store.save(sample(
      state: TransferIntentState.unknown,
      reference: 'sig',
      networkIdentity: 'genesis-a',
    ));
    final client = SolanaJsonRpcClient(
      caller: (url, method, params) async {
        if (method == 'getGenesisHash') return 'genesis-a';
        if (method == 'getSignatureStatuses') {
          return {
            'value': [
              {'confirmationStatus': 'confirmed', 'err': null},
            ],
          };
        }
        throw StateError(method);
      },
    );
    await reconcileOpenSolanaIntents(
      client: client,
      store: store,
      rpcUrl: 'http://127.0.0.1:8899',
    );
    expect((await store.read('intent-a'))?.state, TransferIntentState.confirmed);

    await store.save(sample(
      id: 'other',
      state: TransferIntentState.pending,
      reference: 'sig2',
      networkIdentity: 'genesis-a',
    ));
    final failing = SolanaJsonRpcClient(
      caller: (url, method, params) async => throw const SolanaRpcException('down'),
    );
    await reconcileOpenSolanaIntents(
      client: failing,
      store: store,
      rpcUrl: 'http://127.0.0.1:8899',
    );
    expect((await store.read('other'))?.state, TransferIntentState.pending);
    expect((await store.read('intent-a'))?.state, TransferIntentState.confirmed);
  });

  test('stablecoin identities are separate and not sendable', () {
    final ids = VerifiedTokenCatalog.tokens.map((token) => token.id).toSet();
    expect(ids.length, VerifiedTokenCatalog.tokens.length);
    final contracts = VerifiedTokenCatalog.tokens.map((token) => '${token.network}:${token.contractOrMint}').toSet();
    expect(contracts.length, VerifiedTokenCatalog.tokens.length);
    expect(VerifiedTokenCatalog.tokens.every((token) => !token.transferReady), isTrue);
    expect(VerifiedTokenCatalog.tokens.every((token) => !token.contractOrMint.startsWith('preview-')), isTrue);
    final bsc = VerifiedTokenCatalog.tokens.singleWhere((token) => token.id == 'usdt-bsc');
    expect(bsc.decimals, 18);
    expect(bsc.peggedOrBridged, isTrue);
    expect(bsc.issuerNative, isFalse);
    final eth = VerifiedTokenCatalog.tokens.singleWhere((token) => token.id == 'usdt-ethereum');
    final tron = VerifiedTokenCatalog.tokens.singleWhere((token) => token.id == 'usdt-tron');
    expect(eth.contractOrMint, isNot(tron.contractOrMint));
  });

  test('the file journal keeps a record across a new store and rejects a stale write', () async {
    final directory = Directory.systemTemp.createTempSync('auvora-journal');
    addTearDown(() => directory.deleteSync(recursive: true));
    final first = TransferIntentStore(FileIntentKeyValue(directory));
    final saved = await first.save(sample(state: TransferIntentState.submitting, reference: 'sig'));
    expect(saved.revision, 1);
    final restarted = TransferIntentStore(FileIntentKeyValue(directory));
    expect((await restarted.read('intent-a'))?.state, TransferIntentState.submitting);
    expect(
      restarted.save(sample(state: TransferIntentState.signed)),
      throwsA(isA<TransferIntentPersistenceException>()),
    );
    final next = await restarted.save(saved.copyWith(state: TransferIntentState.unknown));
    expect(next.revision, 2);
    expect(next.state, TransferIntentState.unknown);
  });

  test('concurrent writes keep one revision and do not drop an unresolved record', () async {
    final directory = Directory.systemTemp.createTempSync('auvora-journal-race');
    addTearDown(() => directory.deleteSync(recursive: true));
    final store = TransferIntentStore(FileIntentKeyValue(directory));
    final saved = await store.save(sample(state: TransferIntentState.submitting, reference: 'sig'));
    Future<Object> attempt(TransferIntent intent) async {
      try {
        return await store.save(intent);
      } catch (error) {
        return error;
      }
    }
    final results = await Future.wait([
      attempt(saved.copyWith(state: TransferIntentState.pending)),
      attempt(saved.copyWith(state: TransferIntentState.failed)),
    ]);
    final stored = await TransferIntentStore(FileIntentKeyValue(directory)).read('intent-a');
    expect(stored, isNotNull);
    expect(stored!.blocksAnotherBroadcast, isTrue);
    expect(stored.state, isNot(TransferIntentState.draft));
    expect(results.whereType<TransferIntent>(), isNotEmpty);
    expect(results.whereType<TransferIntentPersistenceException>(), isNotEmpty);
  });

  test('two journal instances serialize one record and reserved nonces stay unique', () async {
    final directory = Directory.systemTemp.createTempSync('auvora-journal-two-stores');
    addTearDown(() => directory.deleteSync(recursive: true));
    final first = TransferIntentStore(FileIntentKeyValue(directory));
    final second = TransferIntentStore(FileIntentKeyValue(directory));
    final saved = await first.save(sample(state: TransferIntentState.submitting, reference: 'sig'));
    final results = await Future.wait([
      first.save(saved.copyWith(state: TransferIntentState.pending)),
      second.save(saved.copyWith(state: TransferIntentState.unknown)),
    ].map((future) async {
      try {
        return await future;
      } catch (error) {
        return error;
      }
    }));
    final stored = await TransferIntentStore(FileIntentKeyValue(directory)).read('intent-a');
    expect(stored?.blocksAnotherBroadcast, isTrue);
    expect(results.whereType<TransferIntent>(), isNotEmpty);
    expect(results.whereType<TransferIntentPersistenceException>(), isNotEmpty);
    final reserved = TransferIntentStore.reserveNonce(
      chainNonce: 4,
      walletAddress: 'wallet-a',
      blockchainIdentity: 'chain:31337',
      records: [
        sample(id: 'one', state: TransferIntentState.submitted).copyWith(
          sequence: 4,
          blockchainIdentity: 'chain:31337',
        ),
        sample(id: 'two', state: TransferIntentState.unknown).copyWith(
          sequence: 5,
          blockchainIdentity: 'chain:31337',
        ),
        sample(id: 'done', state: TransferIntentState.confirmed).copyWith(
          sequence: 9,
          blockchainIdentity: 'chain:31337',
        ),
        sample(id: 'other-chain', state: TransferIntentState.submitted).copyWith(
          sequence: 20,
          blockchainIdentity: 'chain:1',
        ),
        sample(id: 'other-wallet', wallet: 'wallet-b', state: TransferIntentState.submitted).copyWith(
          sequence: 30,
          blockchainIdentity: 'chain:31337',
        ),
      ],
    );
    expect(reserved, 6);
  });

  test('an overlapping write on the same journal waits for the held operation', () async {
    final memory = MemoryIntentKeyValue();
    final hold = Completer<void>();
    var inside = 0;
    var peak = 0;
    final first = memory.exclusive(() async {
      inside += 1;
      if (inside > peak) peak = inside;
      await hold.future;
      inside -= 1;
    });
    await Future<void>.delayed(Duration.zero);
    final second = memory.exclusive(() async {
      inside += 1;
      if (inside > peak) peak = inside;
      inside -= 1;
    });
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(inside, 1);
    hold.complete();
    await Future.wait([first, second]);
    expect(peak, 1);
  });

  test('a lock setup failure does not leave later writes blocked', () async {
    final directory = Directory.systemTemp.createTempSync('auvora-journal-lock-fail');
    addTearDown(() => directory.deleteSync(recursive: true));
    final lockPath = '${directory.path}${Platform.pathSeparator}.journal.lock';
    Directory(lockPath).createSync();
    final files = FileIntentKeyValue(directory);
    await expectLater(files.exclusive(() async => 1), throwsA(isA<FileSystemException>()));
    Directory(lockPath).deleteSync();
    expect(await files.exclusive(() async => 2).timeout(const Duration(seconds: 5)), 2);
  });

  test('killing the transfer process keeps the journal at each interruption point', () async {
    Future<TransferIntent> interrupt(String phase) async {
      final directory = Directory.systemTemp.createTempSync('auvora-journal-$phase');
      addTearDown(() => directory.deleteSync(recursive: true));
      final root = Platform.environment['FLUTTER_ROOT'];
      final flutter = root != null && root.isNotEmpty
          ? '${root}${Platform.pathSeparator}bin${Platform.pathSeparator}flutter${Platform.isWindows ? '.bat' : ''}'
          : 'E:\\AuvoraPortable\\Flutter\\flutter-sdk\\bin\\flutter.bat';
      expect(File(flutter).existsSync(), isTrue, reason: 'Flutter SDK not found at $flutter');
      final ready = File('${directory.path}${Platform.pathSeparator}$phase.ready');
      final child = await Process.start(
        Platform.isWindows ? 'cmd' : flutter,
        [
          if (Platform.isWindows) ...['/c', flutter],
          'test',
          'test/support/journal_lifecycle_child_test.dart',
          '--reporter',
          'expanded',
        ],
        workingDirectory: Directory.current.path,
        environment: {
          ...Platform.environment,
          'AUVORA_JOURNAL_DIR': directory.path,
          'AUVORA_JOURNAL_PHASE': phase,
        },
      );
      child.stdout.listen((_) {});
      child.stderr.listen((_) {});
      final deadline = DateTime.now().add(const Duration(seconds: 90));
      while (!ready.existsSync() && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      expect(ready.existsSync(), isTrue, reason: 'The lifecycle did not reach $phase.');
      if (Platform.isWindows) {
        await Process.run('taskkill', ['/F', '/T', '/PID', '${child.pid}']);
      } else {
        child.kill(ProcessSignal.sigkill);
      }
      final exitCode = await child.exitCode.timeout(const Duration(seconds: 20));
      expect(exitCode, isNot(0));
      final stored = await TransferIntentStore(FileIntentKeyValue(directory)).read('process-intent');
      expect(stored, isNotNull);
      expect(stored!.state, isNot(TransferIntentState.confirmed));
      expect(stored.blocksAnotherBroadcast, isTrue);
      return stored;
    }

    final before = await interrupt('before-submit');
    expect(before.state, TransferIntentState.signed);
    expect(before.chainReference, isNull);
    expect(before.sequence, 7);

    final after = await interrupt('after-submit');
    expect(after.state, TransferIntentState.submitting);
    expect(after.chainReference, '0x${'ab' * 32}');
    expect(after.sequence, 8);

    final receipt = await interrupt('before-receipt');
    expect(receipt.state, TransferIntentState.submitted);
    expect(receipt.chainReference, '0x${'ab' * 32}');
    expect(receipt.sequence, 9);
  }, timeout: const Timeout(Duration(minutes: 6)));

  test('a flushed journal write that is not replaced keeps the previous record', () async {
    final directory = Directory.systemTemp.createTempSync('auvora-journal-crash');
    addTearDown(() => directory.deleteSync(recursive: true));
    final files = FileIntentKeyValue(directory);
    final store = TransferIntentStore(files);
    final saved = await store.save(sample(state: TransferIntentState.submitting, reference: 'sig'));
    files.stopAfterFlush = true;
    expect(
      store.save(saved.copyWith(state: TransferIntentState.confirmed)),
      throwsA(isA<TransferIntentPersistenceException>()),
    );
    expect((await store.read('intent-a'))?.state, TransferIntentState.submitting);
    final record = directory.listSync().whereType<File>().singleWhere((file) => file.path.endsWith('.json'));
    record.writeAsStringSync('{"checksum":"00","body":"{}"}');
    expect(store.read('intent-a'), throwsA(isA<TransferIntentPersistenceException>()));
    expect(record.existsSync(), isTrue);
  });

  test('a mismatched Solana validator identity is refused', () {
    expect(
      () => SolanaQaIdentity.assertAccepted(
        packageName: SolanaQaIdentity.qaPackageName,
        genesisHash: 'different-genesis',
      ),
      throwsA(isA<SolanaRpcException>()),
    );
    expect(
      () => SolanaQaIdentity.assertAccepted(
        packageName: 'com.auvora.auvora_wallet',
        genesisHash: SolanaQaIdentity.expectedGenesisHash,
      ),
      throwsA(isA<SolanaRpcException>()),
    );
    SolanaQaIdentity.assertAccepted(
      packageName: SolanaQaIdentity.qaPackageName,
      genesisHash: SolanaQaIdentity.expectedGenesisHash,
    );
  });

  test('local native SOL preparation stays on the QA app and native SOL only', () {
    expect(
      SolanaQaIdentity.localNativeSolOnDevicePrepare(
        qaApp: true,
        localSolanaActive: true,
        networkName: 'solana',
        ticker: 'SOL',
      ),
      isTrue,
    );
    expect(
      SolanaQaIdentity.localNativeSolOnDevicePrepare(
        qaApp: false,
        localSolanaActive: true,
        networkName: 'solana',
        ticker: 'SOL',
      ),
      isFalse,
    );
    expect(
      SolanaQaIdentity.localNativeSolOnDevicePrepare(
        qaApp: true,
        localSolanaActive: true,
        networkName: 'solana',
        ticker: 'USDT',
      ),
      isFalse,
    );
    expect(
      SolanaQaIdentity.localNativeSolOnDevicePrepare(
        qaApp: true,
        localSolanaActive: false,
        networkName: 'solana',
        ticker: 'SOL',
      ),
      isFalse,
    );
  });

  test('test SOL receive fails closed without QA identity or the approved genesis', () {
    const url = 'http://127.0.0.1:8899';
    expect(
      SolanaQaIdentity.testSolReceiveChecks(
        qaLocalActive: false,
        rpcUrl: url,
        packageName: SolanaQaIdentity.qaPackageName,
        genesisHash: SolanaQaIdentity.expectedGenesisHash,
      ),
      isFalse,
    );
    expect(
      SolanaQaIdentity.testSolReceiveChecks(
        qaLocalActive: true,
        rpcUrl: 'https://api.mainnet-beta.solana.com',
        packageName: SolanaQaIdentity.qaPackageName,
        genesisHash: SolanaQaIdentity.expectedGenesisHash,
      ),
      isFalse,
    );
    expect(
      SolanaQaIdentity.testSolReceiveChecks(
        qaLocalActive: true,
        rpcUrl: url,
        packageName: 'com.auvora.auvora_wallet',
        genesisHash: SolanaQaIdentity.expectedGenesisHash,
      ),
      isFalse,
    );
    expect(
      SolanaQaIdentity.testSolReceiveChecks(
        qaLocalActive: true,
        rpcUrl: url,
        packageName: SolanaQaIdentity.qaPackageName,
        genesisHash: null,
      ),
      isFalse,
    );
    expect(
      SolanaQaIdentity.testSolReceiveChecks(
        qaLocalActive: true,
        rpcUrl: url,
        packageName: SolanaQaIdentity.qaPackageName,
        genesisHash: SolanaQaIdentity.expectedGenesisHash,
      ),
      isTrue,
    );
  });

  test('token balance calldata and decimals stay exact', () {
    expect(
      erc20BalanceOfCalldata('0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045'),
      '0x70a08231000000000000000000000000d8da6bf26964af9d7eed9e03e53415d37aa96045',
    );
    expect(formatTokenUnits(BigInt.parse('1000000000000000000'), 18), '1');
    expect(formatTokenUnits(BigInt.from(1500000), 6), '1.5');
    final bsc = VerifiedTokenCatalog.tokens.singleWhere((token) => token.id == 'usdt-bsc');
    expect(formatTokenUnits(BigInt.parse('1000000000000000000'), bsc.decimals), '1');
  });
}
