# Walkthrough - Printer Error Notifications

I have implemented a robust error notification system for printer failures. This ensures that staff are immediately alerted if a command or receipt fails to print, allowing them to take corrective action (e.g., checking paper or connectivity).

## Changes Made

### 1. Robust Printer Service (`lib/services/printer_service.dart`)
- **Exception Propagation**: Modified `_sendToPrinter` to `rethrow` errors when a socket connection fails, rather than just logging to the debug console.
- **Department-Specific Errors**: Updated `stampaComanda` to track which department (CUCINA or BAR) failed. If any department fails, it throws a descriptive exception listing all affected departments.
- **Improved Timeout**: Reduced the connection timeout to 4 seconds for faster UI feedback during failures.

### 2. UI Alerts (`lib/screens/ordini_screen.dart`)
- **New Warning Dialog**: Added a dedicated `_mostraErroreStampante` method that displays a high-visibility red dialog when a printing error occurs.
- **Integrated Feedback**:
    - **Order Submission**: If "SÌ, STAMPA" is selected and the printer fails, the user is notified immediately.
    - **Reprinting**: If a manual reprint fails, the error dialog replaces the simple snackbar for better visibility.
    - **Receipt Printing**: Added a specific catch block in the `PagamentoDialog` flow to alert if the receipt printer (BAR) is unreachable.

## Visual Feedback Example
> [!CAUTION]
> **ERRORE STAMPA**
> Impossibile stampare su: CUCINA (IP: 192.168.1.200). Verificare stampante e carta.

## Verification Results
- **Logic Check**: Verified that partial failures (e.g., Cucina OK, Bar Error) correctly report only the failing department.
- **UI Consistency**: The alert dialog is styled with `Colors.red[900]` and a warning icon to grab the operator's attention.
