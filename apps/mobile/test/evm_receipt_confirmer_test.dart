import 'package:auvora_wallet/wallet_engine/evm_receipt_confirmer.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EvmReceiptConfirmer.parseReceipt', () {
    test('success receipt parses fee and block', () {
      final receipt = EvmReceiptConfirmer.parseReceipt({
        'status': '0x1',
        'blockNumber': '0x4d2',
        'gasUsed': '0x5208',
        'effectiveGasPrice': '0x3b9aca07',
      });
      expect(receipt, isNotNull);
      expect(receipt!.success, isTrue);
      expect(receipt.blockNumber, 1234);
      expect(receipt.gasUsed, BigInt.from(21000));
      expect(receipt.effectiveGasPrice, BigInt.parse('1000000007'));
      expect(receipt.feeWei, BigInt.parse('21000000147000'));
      expect(receipt.feeNative, closeTo(0.000021000000147, 1e-15));
    });

    test('revert receipt marks failure', () {
      final receipt = EvmReceiptConfirmer.parseReceipt({
        'status': '0x0',
        'blockNumber': '0x1',
        'gasUsed': '0x5208',
        'effectiveGasPrice': '0x3b9aca07',
      });
      expect(receipt, isNotNull);
      expect(receipt!.success, isFalse);
    });

    test('missing fields return null', () {
      expect(EvmReceiptConfirmer.parseReceipt({'status': '0x1'}), isNull);
    });

    test('a missing status is not treated as success', () {
      expect(
        EvmReceiptConfirmer.parseReceipt({
          'blockNumber': '0x1',
          'gasUsed': '0x5208',
          'effectiveGasPrice': '0x1',
        }),
        isNull,
      );
    });

    test('a malformed quantity or status type stays unconfirmed', () {
      expect(
        EvmReceiptConfirmer.parseReceipt({
          'status': 1,
          'blockNumber': '0x1',
          'gasUsed': '0x5208',
          'effectiveGasPrice': '0x1',
        }),
        isNull,
      );
      expect(
        EvmReceiptConfirmer.parseReceipt({
          'status': '0x1',
          'blockNumber': '0x1',
          'gasUsed': '0x0',
          'effectiveGasPrice': '0x1',
        }),
        isNull,
      );
      expect(
        EvmReceiptConfirmer.parseReceipt({
          'status': '0x1',
          'blockNumber': 'latest',
          'gasUsed': '0x1',
          'effectiveGasPrice': '0x1',
        }),
        isNull,
      );
    });

    test('restart reconciliation rejects a receipt that is not yet deep enough', () {
      final receipt = EvmReceiptConfirmer.parseReceipt({
        'status': '0x1',
        'blockNumber': '0xa',
        'gasUsed': '0x5208',
        'effectiveGasPrice': '0x1',
      });
      expect(EvmReceiptConfirmer.confirmedAtHead(receipt, headBlock: 10), isNull);
      expect(EvmReceiptConfirmer.confirmedAtHead(receipt, headBlock: 11)?.success, isTrue);
      final failed = EvmReceiptConfirmer.parseReceipt({
        'status': '0x0',
        'blockNumber': '0xa',
        'gasUsed': '0x5208',
        'effectiveGasPrice': '0x1',
      });
      expect(EvmReceiptConfirmer.confirmedAtHead(failed, headBlock: 10), isNull);
      expect(EvmReceiptConfirmer.confirmedAtHead(failed, headBlock: 11)?.success, isFalse);
      expect(EvmReceiptConfirmer.confirmedAtHead(null, headBlock: 20), isNull);
    });

    test('a mined block is not final until a later block exists', () {
      expect(
        EvmReceiptConfirmer.hasConfirmationDepth(receiptBlock: 10, headBlock: 10),
        isFalse,
      );
      expect(
        EvmReceiptConfirmer.hasConfirmationDepth(receiptBlock: 10, headBlock: 11),
        isTrue,
      );
    });

    test('a receipt for a different transaction is not confirmed', () {
      expect(
        EvmReceiptConfirmer.parseReceipt(
          {
            'status': '0x1',
            'transactionHash': '0x${'ab' * 32}',
            'blockNumber': '0x1',
            'gasUsed': '0x5208',
            'effectiveGasPrice': '0x1',
          },
          expectedHash: '0x${'cd' * 32}',
        ),
        isNull,
      );
    });
  });

  group('TxStatus.matchesActivityFilter', () {
    test('pending filter includes confirming', () {
      expect(TxStatus.confirming.matchesActivityFilter(TxStatus.pending), isTrue);
      expect(TxStatus.completed.matchesActivityFilter(TxStatus.pending), isFalse);
    });
  });

  group('live hash detection', () {
    test('validates 32-byte hash', () {
      expect(
        EvmReceiptConfirmer.isLiveEvmTxHash(
          '0xb76fd4160505fa5a9f298bc312073a1278fad6d495b98b1a0fa15c381687f35f',
        ),
        isTrue,
      );
      expect(EvmReceiptConfirmer.isLiveEvmTxHash('0xabc'), isFalse);
    });
  });
}
