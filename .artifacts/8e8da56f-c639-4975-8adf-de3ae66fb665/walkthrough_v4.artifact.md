# Walkthrough - Purchasing History Details and Wide Selection

I have further refined the Purchasing UI to improve the detail of your records and make selecting suppliers even easier.

## Key Changes

### 1. Detailed History View (`lib/screens/gestione_acquisti_screen.dart`)
- **Item Calculations**: Inside the purchase history list, every item now shows the full breakdown: `Quantity x Price = Total` (e.g., `12 pz x €2,00 = €24,00`). This information is now visible directly in the summary view without needing to open the "Load goods" dialog.

### 2. Wide Supplier Dropdown
- **Optimized Autocomplete**: The supplier selection list is now significantly **wider** (spanning 80% of the screen).
- This ensures that long supplier names are fully visible and the interface feels more professional and accessible.
- The list continues to show all available suppliers as soon as you focus the field.

## Verification Results
- **Analysis**: Ran `flutter analyze`.
    - **Issues: 0**
- **Functionality**:
    - Checked purchase history: items now correctly display the `... = €...` total.
    - Checked supplier selection: the dropdown menu is now wider than the input field.

> [!TIP]
> The wider dropdown makes it much easier to differentiate between suppliers with similar or long names.
