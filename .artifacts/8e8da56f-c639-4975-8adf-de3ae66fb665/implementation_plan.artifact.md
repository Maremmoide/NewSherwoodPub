# Implementation Plan - Fix Table 13 Payment and Silent Batch Failures

Completely overhaul the payment process to prevent silent failures, optimize database interactions, and provide clear feedback during the transaction.

## Proposed Changes

### 1. High-Performance Payment Service
- **[MODIFY] [order_service.dart](file:///C:/Users/maico/StudioProjects/sherwood_flutter/lib/services/order_service.dart)**:
    - **Bulk Fetching**: Fetch the entire `menu` collection once at the start of `processaPagamento`. This replaces multiple `get()` calls per item with a single local Map lookup.
    - **Atomic Transaction**: Wrap the entire logic in a robust `try-catch` with detailed logging.
    - **Empty Order Protection**: If an order becomes empty during partial payment, ensure it is explicitly deleted.

### 2. Synchronous Payment Dialog (Anti-Crash UX)
- **[MODIFY] [pagamento_dialog.dart](file:///C:/Users/maico/StudioProjects/sherwood_flutter/lib/screens/pagamento_dialog.dart)**:
    - **Loading State**: Add an `_isProcessing` boolean to show a `CircularProgressIndicator` on the "PAGATO" button.
    - **Disable Controls**: Disable all buttons while `_isProcessing` is true to prevent double-submissions or accidental closing.
    - **Awaited Navigation**: Only call `Navigator.pop(context)` **after** the `onProcessaPagamento` future has successfully resolved.

### 3. Transparent Error Handling
- **[MODIFY] [ordini_screen.dart](file:///C:/Users/maico/StudioProjects/sherwood_flutter/lib/screens/ordini_screen.dart)**:
    - Ensure `_processaPagamento` rethrows errors so the `PagamentoDialog` can catch them and stay open.
    - Display the exact technical error in the SnackBar if the payment fails.

## Verification Plan

### Automated Tests
- Run `flutter analyze`.

### Manual Verification
- **Test Table 13**: Attempt payment. If it fails, the dialog MUST stay open and show the error.
- **Speed Test**: Notice that the "PAGATO" click responds much faster due to bulk fetching.
- **Double Click Test**: Rapidly click "PAGATO" and verify that only one transaction is processed.
