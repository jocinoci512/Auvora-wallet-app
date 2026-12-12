import 'package:uuid/uuid.dart';

import '../crypto/hd_derivation.dart';
import '../portfolio/models.dart';
import 'blockchain_adapter.dart';
import 'key_store.dart';
import 'models.dart';

class WalletEngine {
  WalletEngine({
    required SecureKeyStore keyStore,
    required BlockchainLayer blockchainLayer,
  })  : _keyStore = keyStore,
        _blockchainLayer = blockchainLayer;

  final SecureKeyStore _keyStore;
  final BlockchainLayer _blockchainLayer;
  static const _uuid = Uuid();

  SecureKeyStore get keyStore => _keyStore;

  WalletVaultRecord? _wallet;
  List<VaultIndexEntry> _vaults = const [];
  KeyMaterialState _keyState = KeyMaterialState.missing;
  bool _sessionUnlocked = false;

  WalletVaultRecord? get wallet => _wallet;
  List<VaultIndexEntry> get vaults => _vaults;
  KeyMaterialState get keyState => _keyState;
  bool get sessionUnlocked => _sessionUnlocked;

  Future<void> bootstrap() async {
    // One migration pass, then parallel vault/wallet/mnemonic reads (I/O bound).
    await _keyStore.ensureReady();
    final results = await Future.wait<Object?>([
      _keyStore.listVaults(),
      _keyStore.readWallet(),
      _keyStore.readMnemonic(),
    ]);
    _vaults = results[0]! as List<VaultIndexEntry>;
    _wallet = results[1] as WalletVaultRecord?;
    final mnemonic = results[2] as String?;
    _keyState = mnemonic == null ? KeyMaterialState.missing : KeyMaterialState.locked;
    _sessionUnlocked = false;
  }

  Future<WalletVaultRecord> createWallet({
    required String mnemonic,
    bool backupConfirmed = false,
    String? name,
    SecpDerivation secpDerivation = SecpDerivation.bip32,
  }) async {
    final wallet = _buildWallet(
      mnemonic,
      backupConfirmed: backupConfirmed,
      name: name ?? (_vaults.isEmpty ? 'Primary wallet' : 'Wallet ${_vaults.length + 1}'),
      secpDerivation: secpDerivation,
    );
    await _keyStore.saveWallet(mnemonic: mnemonic, wallet: wallet);
    await _keyStore.setActiveWalletId(wallet.walletId);
    _wallet = wallet;
    _vaults = await _keyStore.listVaults();
    _keyState = KeyMaterialState.unlocked;
    _sessionUnlocked = true;
    return wallet;
  }

  Future<WalletVaultRecord> importWallet(
    String mnemonic, {
    bool backupConfirmed = false,
    String? name,
    SecpDerivation secpDerivation = SecpDerivation.bip32,
  }) async {
    return createWallet(
      mnemonic: mnemonic,
      backupConfirmed: backupConfirmed,
      name: name,
      secpDerivation: secpDerivation,
    );
  }

  Future<bool> switchWallet(String walletId) async {
    if (!_sessionUnlocked) return false;
    final next = await _keyStore.readWallet(walletId: walletId);
    if (next == null) return false;
    await _keyStore.setActiveWalletId(walletId);
    _wallet = next;
    _vaults = await _keyStore.listVaults();
    return true;
  }

  Future<void> renameWallet(String walletId, String name) async {
    if (!_sessionUnlocked) return;
    await _keyStore.renameVault(walletId: walletId, name: name);
    _vaults = await _keyStore.listVaults();
    if (_wallet?.walletId == walletId) {
      _wallet = await _keyStore.readWallet(walletId: walletId);
    }
  }

  /// Deletes a non-active or secondary vault. Refuses to delete the last vault.
  Future<bool> deleteWallet(String walletId) async {
    if (!_sessionUnlocked) return false;
    final ok = await _keyStore.deleteVault(walletId);
    if (!ok) return false;
    _vaults = await _keyStore.listVaults();
    _wallet = await _keyStore.readWallet();
    return true;
  }

  void setSessionUnlocked(bool value) {
    _sessionUnlocked = value;
    if (_keyState != KeyMaterialState.missing) {
      _keyState = value ? KeyMaterialState.unlocked : KeyMaterialState.locked;
    }
  }

  Future<String?> mnemonic() async {
    if (!_sessionUnlocked) return null;
    return _keyStore.readMnemonic();
  }

  Future<void> wipe() async {
    await _keyStore.clearWalletEngineState();
    _wallet = null;
    _vaults = const [];
    _keyState = KeyMaterialState.missing;
    _sessionUnlocked = false;
  }

  Future<WalletVaultRecord?> updateSecurityMetadata({
    bool? backupConfirmed,
    DateTime? phraseVerifiedAt,
    DateTime? lastSecurityReviewAt,
  }) async {
    final current = _wallet;
    if (!_sessionUnlocked) return current;
    final phrase = await _keyStore.readMnemonic();
    if (current == null || phrase == null) return current;
    final next = current.copyWith(
      backupConfirmed: backupConfirmed,
      phraseVerifiedAt: phraseVerifiedAt,
      lastSecurityReviewAt: lastSecurityReviewAt,
    );
    await _keyStore.saveWallet(mnemonic: phrase, wallet: next);
    _wallet = next;
    _vaults = await _keyStore.listVaults();
    return next;
  }

  Future<WalletVaultRecord?> rebuildAddressesIfNeeded() async {
    final current = _wallet;
    if (!_sessionUnlocked || current == null) return current;
    final phrase = await _keyStore.readMnemonic();
    if (phrase == null) return current;
    final rebuilt = _buildWallet(
      phrase,
      backupConfirmed: current.backupConfirmed,
      name: current.name,
      secpDerivation: current.secpDerivation,
    );
    final next = _preserveStoredAddresses(current, rebuilt);
    if (_sameAddresses(current, next)) return current;
    await _keyStore.saveWallet(mnemonic: phrase, wallet: next);
    _wallet = next;
    return next;
  }

  /// Keeps every address already stored. A missing chain can be filled with
  /// the vault's own HMAC width. An existing address is never replaced.
  WalletVaultRecord _preserveStoredAddresses(WalletVaultRecord current, WalletVaultRecord rebuilt) {
    if (current.accounts.isEmpty || rebuilt.accounts.isEmpty) return current;
    final stored = current.accounts.first;
    final fresh = rebuilt.accounts.first;
    final storedByChain = {for (final item in stored.addresses) item.chain: item};
    final kept = <WalletAddressRecord>[];
    for (final item in fresh.addresses) {
      final existing = storedByChain[item.chain];
      kept.add(existing != null && existing.address.isNotEmpty ? existing : item);
    }
    for (final existing in stored.addresses) {
      if (!kept.any((item) => item.chain == existing.chain)) kept.add(existing);
    }
    final account = WalletAccountRecord(
      id: stored.id,
      name: stored.name,
      index: stored.index,
      addresses: kept,
      preferredChain: stored.preferredChain,
    );
    return WalletVaultRecord(
      walletId: current.walletId,
      name: current.name,
      accounts: [account, ...current.accounts.skip(1)],
      createdAt: current.createdAt,
      supportedChains: current.supportedChains,
      activeAccountId: current.activeAccountId,
      backupConfirmed: current.backupConfirmed,
      phraseVerifiedAt: current.phraseVerifiedAt,
      lastSecurityReviewAt: current.lastSecurityReviewAt,
      secpDerivation: current.secpDerivation,
    );
  }

  bool _sameAddresses(WalletVaultRecord left, WalletVaultRecord right) {
    String key(WalletVaultRecord record) {
      final accounts = record.accounts;
      if (accounts.isEmpty) return '';
      return [
        for (final item in accounts.first.addresses) '${item.chain.key}:${item.address}',
      ].join('|');
    }

    return key(left) == key(right);
  }

  String? addressForNetwork(AssetNetwork network) {
    final wallet = _wallet;
    if (wallet == null) return null;
    return wallet.primaryAddress(chain: ChainIdMeta.fromAssetNetwork(network));
  }

  /// Reminds when backup is still unconfirmed after creation.
  bool get needsBackupReminder {
    final wallet = _wallet;
    if (wallet == null) return false;
    if (wallet.backupConfirmed) return false;
    return DateTime.now().difference(wallet.createdAt) > const Duration(hours: 1);
  }

  WalletVaultRecord _buildWallet(
    String mnemonic, {
    required bool backupConfirmed,
    required String name,
    SecpDerivation secpDerivation = SecpDerivation.bip32,
  }) {
    final chains = _blockchainLayer.supportedChains.toList(growable: false);
    final account = WalletAccountRecord(
      id: 'main',
      name: 'Main account',
      index: 0,
      addresses: [
        for (final chain in chains)
          _blockchainLayer.adapterFor(chain).deriveAddress(
                mnemonic: mnemonic,
                accountIndex: 0,
                secpDerivation: secpDerivation,
              ),
      ],
      preferredChain: ChainId.ethereum,
    );
    return WalletVaultRecord(
      walletId: _uuid.v4(),
      name: name,
      accounts: [account],
      createdAt: DateTime.now(),
      supportedChains: chains,
      activeAccountId: account.id,
      backupConfirmed: backupConfirmed,
      secpDerivation: secpDerivation,
    );
  }
}
