import 'dart:async';
import 'dart:convert' as dart_convert;
import 'package:uuid/uuid.dart';
import 'dart:io';
import 'dart:math' show max, Random;
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../constants/app_colors.dart';
import '../../models/customer.dart';
import '../../models/dealer.dart';
import '../../models/dealer_purchase.dart';
import '../../models/product.dart';
import '../../models/transaction_record.dart';
import '../../providers/cart_provider.dart';
import '../../services/connectivity_service.dart';
import '../../services/escpos_receipt.dart';
import '../../services/label_printer_service.dart';
import '../../services/local_db_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/supabase_service.dart';
import '../../services/update_service.dart';
import 'package:printing/printing.dart' show Printer, Printing, PdfPreview;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:barcode/barcode.dart' as bc;
import '../../services/receipt_printer.dart';
import '../../services/whatsapp_service.dart' as _wa;
import '../auth/login_screen.dart';

/// Sentinel for the picker's "None" row — an empty value cannot be a
/// PopupMenuItem value and still be distinguishable from no selection.
const String _kNoSalesperson = '__none__';

/// Action at the foot of the salesperson menu, so staff are
/// managed where they are picked rather than buried in Settings.
const String _kAddSalesperson = '__add__';

const _defaultProducts = <Product>[];


// ── Currency data ────────────────────────────────────────────────────────────

typedef _Currency = ({String flag, String code, String name, String symbol});

const List<_Currency> _currencies = [
  (flag: '🇮🇳', code: 'INR', name: 'Indian Rupee',           symbol: '₹'),
  (flag: '🇺🇸', code: 'USD', name: 'US Dollar',               symbol: '\$'),
  (flag: '🇪🇺', code: 'EUR', name: 'Euro',                    symbol: '€'),
  (flag: '🇬🇧', code: 'GBP', name: 'British Pound',           symbol: '£'),
  (flag: '🇯🇵', code: 'JPY', name: 'Japanese Yen',            symbol: '¥'),
  (flag: '🇨🇳', code: 'CNY', name: 'Chinese Yuan',            symbol: '¥'),
  (flag: '🇦🇺', code: 'AUD', name: 'Australian Dollar',       symbol: 'A\$'),
  (flag: '🇨🇦', code: 'CAD', name: 'Canadian Dollar',         symbol: 'C\$'),
  (flag: '🇨🇭', code: 'CHF', name: 'Swiss Franc',             symbol: 'Fr'),
  (flag: '🇸🇬', code: 'SGD', name: 'Singapore Dollar',        symbol: 'S\$'),
  (flag: '🇭🇰', code: 'HKD', name: 'Hong Kong Dollar',        symbol: 'HK\$'),
  (flag: '🇳🇿', code: 'NZD', name: 'New Zealand Dollar',      symbol: 'NZ\$'),
  (flag: '🇰🇷', code: 'KRW', name: 'South Korean Won',        symbol: '₩'),
  (flag: '🇳🇴', code: 'NOK', name: 'Norwegian Krone',         symbol: 'kr'),
  (flag: '🇸🇪', code: 'SEK', name: 'Swedish Krona',           symbol: 'kr'),
  (flag: '🇩🇰', code: 'DKK', name: 'Danish Krone',            symbol: 'kr'),
  (flag: '🇲🇽', code: 'MXN', name: 'Mexican Peso',            symbol: 'MX\$'),
  (flag: '🇿🇦', code: 'ZAR', name: 'South African Rand',      symbol: 'R'),
  (flag: '🇧🇷', code: 'BRL', name: 'Brazilian Real',          symbol: 'R\$'),
  (flag: '🇦🇪', code: 'AED', name: 'UAE Dirham',              symbol: 'د.إ'),
  (flag: '🇸🇦', code: 'SAR', name: 'Saudi Riyal',             symbol: '﷼'),
  (flag: '🇹🇭', code: 'THB', name: 'Thai Baht',               symbol: '฿'),
  (flag: '🇮🇩', code: 'IDR', name: 'Indonesian Rupiah',       symbol: 'Rp'),
  (flag: '🇲🇾', code: 'MYR', name: 'Malaysian Ringgit',       symbol: 'RM'),
  (flag: '🇵🇭', code: 'PHP', name: 'Philippine Peso',         symbol: '₱'),
  (flag: '🇵🇰', code: 'PKR', name: 'Pakistani Rupee',         symbol: '₨'),
  (flag: '🇧🇩', code: 'BDT', name: 'Bangladeshi Taka',        symbol: '৳'),
  (flag: '🇱🇰', code: 'LKR', name: 'Sri Lankan Rupee',        symbol: '₨'),
  (flag: '🇳🇵', code: 'NPR', name: 'Nepalese Rupee',          symbol: '₨'),
  (flag: '🇹🇷', code: 'TRY', name: 'Turkish Lira',            symbol: '₺'),
  (flag: '🇷🇺', code: 'RUB', name: 'Russian Ruble',           symbol: '₽'),
  (flag: '🇵🇱', code: 'PLN', name: 'Polish Zloty',            symbol: 'zł'),
  (flag: '🇨🇿', code: 'CZK', name: 'Czech Koruna',            symbol: 'Kč'),
  (flag: '🇭🇺', code: 'HUF', name: 'Hungarian Forint',        symbol: 'Ft'),
  (flag: '🇷🇴', code: 'RON', name: 'Romanian Leu',            symbol: 'lei'),
  (flag: '🇺🇦', code: 'UAH', name: 'Ukrainian Hryvnia',       symbol: '₴'),
  (flag: '🇮🇱', code: 'ILS', name: 'Israeli New Shekel',      symbol: '₪'),
  (flag: '🇰🇼', code: 'KWD', name: 'Kuwaiti Dinar',           symbol: 'KD'),
  (flag: '🇧🇭', code: 'BHD', name: 'Bahraini Dinar',          symbol: 'BD'),
  (flag: '🇶🇦', code: 'QAR', name: 'Qatari Riyal',            symbol: 'QR'),
  (flag: '🇴🇲', code: 'OMR', name: 'Omani Rial',              symbol: 'OMR'),
  (flag: '🇯🇴', code: 'JOD', name: 'Jordanian Dinar',         symbol: 'JD'),
  (flag: '🇪🇬', code: 'EGP', name: 'Egyptian Pound',          symbol: 'E£'),
  (flag: '🇳🇬', code: 'NGN', name: 'Nigerian Naira',          symbol: '₦'),
  (flag: '🇰🇪', code: 'KES', name: 'Kenyan Shilling',         symbol: 'KSh'),
  (flag: '🇬🇭', code: 'GHS', name: 'Ghanaian Cedi',           symbol: '₵'),
  (flag: '🇹🇿', code: 'TZS', name: 'Tanzanian Shilling',      symbol: 'TSh'),
  (flag: '🇺🇬', code: 'UGX', name: 'Ugandan Shilling',        symbol: 'USh'),
  (flag: '🇪🇹', code: 'ETB', name: 'Ethiopian Birr',          symbol: 'Br'),
  (flag: '🇦🇷', code: 'ARS', name: 'Argentine Peso',          symbol: 'AR\$'),
  (flag: '🇨🇱', code: 'CLP', name: 'Chilean Peso',            symbol: 'CL\$'),
  (flag: '🇨🇴', code: 'COP', name: 'Colombian Peso',          symbol: 'CO\$'),
  (flag: '🇵🇪', code: 'PEN', name: 'Peruvian Sol',            symbol: 'S/'),
  (flag: '🇻🇳', code: 'VND', name: 'Vietnamese Dong',         symbol: '₫'),
  (flag: '🇹🇼', code: 'TWD', name: 'Taiwan Dollar',           symbol: 'NT\$'),
  (flag: '🇮🇷', code: 'IRR', name: 'Iranian Rial',            symbol: '﷼'),
  (flag: '🇲🇦', code: 'MAD', name: 'Moroccan Dirham',         symbol: 'MAD'),
  (flag: '🇩🇿', code: 'DZD', name: 'Algerian Dinar',          symbol: 'دج'),
  (flag: '🇹🇳', code: 'TND', name: 'Tunisian Dinar',          symbol: 'DT'),
  (flag: '🇮🇸', code: 'ISK', name: 'Icelandic Króna',         symbol: 'kr'),
  (flag: '🇭🇷', code: 'HRK', name: 'Croatian Kuna',           symbol: 'kn'),
  (flag: '🇷🇸', code: 'RSD', name: 'Serbian Dinar',           symbol: 'din'),
  (flag: '🇧🇬', code: 'BGN', name: 'Bulgarian Lev',           symbol: 'лв'),
  (flag: '🇲🇲', code: 'MMK', name: 'Myanmar Kyat',            symbol: 'K'),
  (flag: '🇰🇭', code: 'KHR', name: 'Cambodian Riel',          symbol: '៛'),
  (flag: '🇱🇦', code: 'LAK', name: 'Lao Kip',                 symbol: '₭'),
  (flag: '🇲🇳', code: 'MNT', name: 'Mongolian Tugrik',        symbol: '₮'),
  (flag: '🇦🇲', code: 'AMD', name: 'Armenian Dram',           symbol: '֏'),
  (flag: '🇬🇪', code: 'GEL', name: 'Georgian Lari',           symbol: '₾'),
  (flag: '🇦🇿', code: 'AZN', name: 'Azerbaijani Manat',       symbol: '₼'),
  (flag: '🇰🇿', code: 'KZT', name: 'Kazakhstani Tenge',       symbol: '₸'),
  (flag: '🇺🇿', code: 'UZS', name: 'Uzbekistani Sum',         symbol: 'лв'),
  (flag: '🇹🇲', code: 'TMT', name: 'Turkmenistani Manat',     symbol: 'T'),
  (flag: '🇧🇾', code: 'BYN', name: 'Belarusian Ruble',        symbol: 'Br'),
  (flag: '🇲🇩', code: 'MDL', name: 'Moldovan Leu',            symbol: 'L'),
  (flag: '🇦🇱', code: 'ALL', name: 'Albanian Lek',            symbol: 'L'),
  (flag: '🇲🇰', code: 'MKD', name: 'Macedonian Denar',        symbol: 'ден'),
  (flag: '🇧🇦', code: 'BAM', name: 'Bosnia Mark',             symbol: 'KM'),
  (flag: '🇲🇹', code: 'MTL', name: 'Maltese Lira',            symbol: 'Lm'),
  (flag: '🇵🇦', code: 'PAB', name: 'Panamanian Balboa',       symbol: 'B/.'),
  (flag: '🇨🇷', code: 'CRC', name: 'Costa Rican Colón',       symbol: '₡'),
  (flag: '🇬🇹', code: 'GTQ', name: 'Guatemalan Quetzal',      symbol: 'Q'),
  (flag: '🇧🇴', code: 'BOB', name: 'Bolivian Boliviano',      symbol: 'Bs.'),
  (flag: '🇵🇾', code: 'PYG', name: 'Paraguayan Guaraní',      symbol: '₲'),
  (flag: '🇺🇾', code: 'UYU', name: 'Uruguayan Peso',          symbol: 'UY\$'),
  (flag: '🇪🇨', code: 'USD', name: 'Ecuadorian (USD)',         symbol: '\$'),
  (flag: '🇨🇺', code: 'CUP', name: 'Cuban Peso',              symbol: '₱'),
  (flag: '🇩🇴', code: 'DOP', name: 'Dominican Peso',          symbol: 'RD\$'),
  (flag: '🇯🇲', code: 'JMD', name: 'Jamaican Dollar',         symbol: 'J\$'),
  (flag: '🇹🇹', code: 'TTD', name: 'Trinidad Dollar',         symbol: 'TT\$'),
  (flag: '🇧🇧', code: 'BBD', name: 'Barbadian Dollar',        symbol: 'Bds\$'),
  (flag: '🇫🇯', code: 'FJD', name: 'Fijian Dollar',           symbol: 'FJ\$'),
  (flag: '🇵🇬', code: 'PGK', name: 'Papua New Guinea Kina',   symbol: 'K'),
];

/// The one true bill number shown anywhere in the app: the invoice number
/// assigned at checkout when there is one, otherwise a short slice of the
/// transaction id. Receipts, reports, dialogs and searches must all use
/// this so a customer's printed number always matches what staff see.
String billNo(TransactionRecord t) =>
    (t.invoiceNumber?.isNotEmpty == true)
        ? t.invoiceNumber!
        : t.id.substring(0, 6).toUpperCase();

/// Money with Indian-style comma grouping: 1234567.5 → "₹12,34,567.50".
/// Top-level so the product/cart card widgets can use it too.
String fmtMoney(String symbol, double v, {int decimals = 2}) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(decimals).split('.');
  var intPart = parts[0];
  if (intPart.length > 3) {
    final last3 = intPart.substring(intPart.length - 3);
    final rest = intPart.substring(0, intPart.length - 3);
    final grouped = rest.replaceAllMapped(
        RegExp(r'(\d)(?=(\d{2})+$)'), (m) => '${m[1]},');
    intPart = '$grouped,$last3';
  }
  final dec = parts.length > 1 ? '.${parts[1]}' : '';
  return '${neg ? '-' : ''}$symbol$intPart$dec';
}

class BillingScreen extends StatefulWidget {
  const BillingScreen({super.key});
  @override
  State<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends State<BillingScreen> {
  List<Product> _products = List.from(_defaultProducts);
  String _selectedCategory = 'All';
  String _searchQuery = '';
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  int _selectedTab = 1;
  String _scanBuffer = '';
  String _inventorySearchQuery = '';
  String _inventoryCategoryFilter = 'All';
  double _rightPanelWidth = 375;

  // Reports state
  String _reportView    = 'Sales';
  String _utilitiesView = 'Quotation';

  // ── Hybrid payment split (cash + UPI) ───────────────────────────────────
  // Kept as plain controllers on the billing screen: the split is recorded
  // into the transaction's payment method string at checkout, so it needs no
  // schema change and syncs like any other bill field.
  final TextEditingController _hybridCashCtrl = TextEditingController();
  final TextEditingController _hybridUpiCtrl = TextEditingController();
  // The barcode-scanner key handler swallows digits typed on the billing tab
  // unless it can see that a known field has focus, so these must exist and
  // be registered in _handleHardwareKey.
  final FocusNode _hybridCashFocus = FocusNode();
  final FocusNode _hybridUpiFocus = FocusNode();

  // ── Quotation screen state ──────────────────────────────────────────────
  final List<_QuoteLine> _quoteLines = [];
  final TextEditingController _quoteCustomerCtrl = TextEditingController();
  final TextEditingController _quotePhoneCtrl = TextEditingController();
  bool _quoteApplyTax = true;
  String? _quoteNumber;
  String _salesSearchQuery = '';
  String _customerSearchQuery = '';
  bool _showCreditOnly = false;
  String _dealerSearchQuery = '';
  bool _showPayableOnly = false;
  List<Dealer> _reportDealers = [];
  List<Customer> _reportCustomers = [];
  List<Customer> _savedCustomers = [];
  List<Customer> _nameAcOptions = [];
  List<Customer> _phoneAcOptions = [];
  bool _acSkipRefocus = false;
  final _customerNameCtrl = TextEditingController();
  final _customerPhoneCtrl = TextEditingController();
  final _customerNameFocus = FocusNode();
  final _customerPhoneFocus = FocusNode();
  final _addCustomerFocus = FocusNode();
  final _discountFocus = FocusNode();
  final _roundCtrl = TextEditingController();
  final _roundFocus = FocusNode();
  // The round-off box is hidden behind a pencil: an empty field sitting in
  // the totals card every sale made it look busy for something used rarely.
  bool _roundEditing = false;
  // Lets Cmd/Ctrl+D open the discount box, whose open/closed state is private
  // to the widget.
  final _discountToggleKey = GlobalKey<_DiscountToggleState>();

  // Dynamic categories (user can add more)
  List<String> _userCategories = [];

  // Dashboard state (real data)
  double _dashSales = 0;
  int    _dashTxCount = 0;
  int    _dashItemsSold = 0;
  double _dashAvgOrder = 0;
  double _dashYestSales = 0;
  int    _dashYestTxCount = 0;
  int    _dashYestItems = 0;
  double _dashYestAvg = 0;
  double _dashWeekSales = 0;
  double _dashMonthSales = 0;
  double _dashYearSales = 0;

  // Per-period additional metrics
  int    _dashWeekTxCount = 0;  int _dashWeekItems = 0;  double _dashWeekAvg = 0;
  int    _dashMonthTxCount = 0; int _dashMonthItems = 0; double _dashMonthAvg = 0;
  int    _dashYearTxCount = 0;  int _dashYearItems = 0;  double _dashYearAvg = 0;

  // Profit per period
  double _dashProfitToday = 0;
  double _dashProfitWeek  = 0;
  double _dashProfitMonth = 0;
  double _dashProfitYear  = 0;

  // Period selector
  String _dashPeriod = 'Today';

  // Chart bars per period
  List<(String, double)> _chartBarsToday = [];
  List<(String, double)> _chartBarsWeek  = [];
  List<(String, double)> _chartBarsMonth = [];
  List<(String, double)> _chartBarsYear  = [];

  // Same-day last week (for "No data yesterday" comparison)
  double _dashLastWeekSameDaySales = 0;

  // Top sold products per period: (name, qty, revenue)
  List<(String, int, double)> _topProductsToday = [];
  List<(String, int, double)> _topProductsWeek  = [];
  List<(String, int, double)> _topProductsMonth = [];
  List<(String, int, double)> _topProductsYear  = [];
  List<(String, double, Color)> _dashCategories = [];
  List<TransactionRecord> _dashRecentTx = [];

  // Sales report period
  String _reportSalesPeriod = 'This Week';

  // ── Custom sales period ─────────────────────────────────────────────────
  // Set when the user picks a specific day, month, year or free range; the
  // metrics below are computed from the transactions in that window.
  DateTimeRange? _customRange; // reloaded after each sale/return
  String _customRangeLabel = 'Custom';
  List<TransactionRecord> _customTx = const [];
  double _customSales = 0, _customProfit = 0;
  int _customTxCount = 0, _customItems = 0;
  List<TransactionRecord> _txListToday = [];
  List<TransactionRecord> _txListWeek  = [];
  List<TransactionRecord> _txListMonth = [];

  // Settings state
  String _storeName = 'BillCat Store';
  String _storeAddress = '';
  String _storePhone = '';
  String _storeEmail = '';
  String _storeGstin = '';
  static const String _supportPhone = '+91 96593 94812';
  String _logoPath = '';
  String _logoUrl  = '';
  String _receiptFooter = 'Thank you for your purchase!';
  String _taxLabel = 'GST';
  String _taxRateDisplay = '0';
  // Master switch. Off => nothing is taxed and no tax line prints, but the
  // saved rate is kept so turning it back on restores it.
  bool _taxEnabled = true;
  String _currencySymbol = '₹';
  String _currencyCode = 'INR';
  String _dialCode = '+91'; // default India
  String _invoiceLayout = 'Classic';
  String _printOrientation = 'Portrait';
  String _storeTerms = 'Payment due within 30 days. Goods once sold will not be taken back.';
  String _storeUpiId = '';
  // The shop's saved UPI IDs, and whether the chosen one prints as a QR on
  // the bill. Empty choice = no QR, which the receipt already honours.
  List<String> _upiIds = [];
  bool _printUpiQr = true;
  String _branchNumber = '01';

  // Printer state
  String _selectedPrinter = 'System Default';
  /// Who the next bill is credited to, and the names this counter can pick
  /// from. Device-local like the printer: each machine keeps its own staff.
  String _salesperson = '';
  List<String> _salespeople = [];
  Printer? _activePrinter;
  String _paperSize = 'A4';
  bool _autoPrint = false;
  // Thermal (ESC/POS) options — printers without a cutter set this false.
  bool _thermalAutoCut = true;

  // Print bill dialog last-used settings
  String _lastPrintDocType = 'Invoice';
  bool _lastPrintToPrinter = false;
  bool _lastPrintWhatsApp = false;

  // Focuses the VARIANT box so a freshly added variant can be renamed in place.
  final FocusNode _variantNameFocus = FocusNode();
  // The variant name shows as plain text until tapped; this flips it to a field.
  bool _variantNameEditing = false;

  // Product whose variants are currently expanded inline in the billing grid.
  String? _expandedVariantProductId;

  // Grid entries: normally all products; while a product's variants are
  // expanded, the grid shows that product followed by its variant cards.
  List<Object> get _displayGridItems {
    final expandedId = _expandedVariantProductId;
    if (expandedId != null) {
      final parent = _filteredProducts.cast<Product?>().firstWhere(
            (p) => p!.id == expandedId,
            orElse: () => null,
          );
      if (parent != null && parent.variants.isNotEmpty) {
        return <Object>[parent, ...parent.variants.map((v) => (parent, v))];
      }
    }
    return List<Object>.from(_filteredProducts);
  }

  // Current queued invoice number
  String _queuedInvoiceNo = '';
  /// The number the next bill will actually be given — read back from the
  /// bills already stored, same as checkout does, so the bar shows the real
  /// INV/<fy>/<seq> rather than the throwaway _queuedInvoiceNo.
  String _nextInvoicePreview = '';
  String _queuedTransactionId = '';

  // Auto-saved invoice PDFs. Empty path = ~/Documents (the previous default).
  bool _autoSaveReceipts = true;
  String _receiptSaveDir = '';

  // Barcode print last-used settings
  double _barcodeLabelW = 58;
  double _barcodeLabelH = 30;
  int _barcodePerRow = 1;
  // Die-cut gap between stickers on a multi-across roll. Without it the sheet
  // is narrower than the liner and every column after the first drifts.
  double _barcodeGapMm = 2;
  String _barcodePrinter = 'System Default';

  // Bulk barcode print view
  Map<String, int> _bulkPrintQtys = {};
  Map<String, bool> _bulkPrintSelected = {};
  List<String> _bulkPrinters = ['System Default'];


  // Top toast
  String _toastMessage = '';
  bool _toastVisible = false;
  bool _toastIsError = false;

  // Update banner
  UpdateInfo? _updateInfo;
  bool _updateDismissed = false;
  bool _isCheckingUpdate = false;
  String _currentVersion = '';
  double? _downloadProgress; // null=idle, 0–1=downloading, 1.0=done
  String _downloadedPath = '';

  // Owner / Staff access
  bool   _ownerLockEnabled = false;
  bool   _isOwnerMode      = false;
  String _ownerPasscode    = '';

  // Settings panel
  bool _showSettings = false;
  bool _isPrinting = false;
  // True while the Print Bill sheet is up. CallbackShortcuts inside the
  // dialog only fires when focus is inside it, and focus can still be on the
  // scan box behind — so Enter is swallowed here instead, where it cannot be
  // missed. A scanner ends every scan with Enter.
  bool _printBillDialogOpen = false;
  // Same for the Confirm Payment sheet: nothing may close a bill from the
  // keyboard. A scanner ends every scan with Enter, and this sheet now also
  // carries the GST bill switch, which must be set before confirming.
  bool _closeBillDialogOpen = false;
  /// What Enter should do while one of those sheets is up — the sheet's own
  /// Confirm, so the key and the button can never drift apart. Null when no
  /// sheet is open.
  VoidCallback? _dialogEnterAction;
  /// When a digit last arrived. A scanner fires its digits and the closing
  /// Enter in one burst, so an Enter right behind a digit is the scanner's,
  /// not the cashier's, and is ignored.
  DateTime? _lastDigitKeyAt;
  static const _scannerEnterWindow = Duration(milliseconds: 200);
  Timer? _printSafetyTimer;
  bool _addingCustomProduct = false;
  final _customNameCtrl = TextEditingController();
  final _customPriceCtrl = TextEditingController();
  final _customNameFocus = FocusNode();
  final _customPriceFocus = FocusNode();
  int _customQty = 1;
  String _settingsPage = 'General';
  String _editStoreName = 'BillCat Store';
  String _editStoreAddress = '';
  String _editLogoPath = '';
  String _editLogoUrl  = '';
  String _editReceiptFooter = 'Thank you for your purchase!';
  String _editTaxLabel = 'VAT';
  String _editTaxRate = '0';
  String _editCurrencyCode = 'INR';
  String _editCurrencySymbol = '₹';
  String _editDialCode = '+91';
  String _editPaperSize = 'A4';
  bool _editAutoPrint = false;
  String _editStorePhone = '';
  String _editStoreEmail = '';
  String _editStoreGstin = '';
  // Business details the Windows Profile page carries that this app did not
  // store before.
  String _ownerName = '', _nationality = 'India', _city = '', _pincode = '', _stateName = '';
  String _editOwnerName = '', _editNationality = 'India', _editCity = '',
      _editPincode = '', _editStateName = '';
  String _editInvoiceLayout = 'Classic';
  String _editPrintOrientation = 'Portrait';
  String _editPrinterTab = 'Regular';
  int _previewRevision = 0;
  String _editStoreTerms = 'Payment due within 30 days. Goods once sold will not be taken back.';
  String _editStoreUpiId = '';
  String _editBranchNumber = '01';

  // WhatsApp Meta Cloud API
  // Off => open WhatsApp with a pre-filled message and the bill link (works
  // for anyone, no Meta setup). On => send the PDF through BillCat's relay
  // (BillCat's own number; shops never hold a token). On by default so every
  // shop gets e-bills without any setup.
  bool _waUseApi = true;
  String _waPhoneNumberId = '';
  String _waAccessToken = '';
  String _editWaPhoneNumberId = '';
  String _editWaAccessToken = '';
  // Shop's own WhatsApp group invite link, shown as a button on e-bills.
  String _waGroupLink = '';
  String _editWaGroupLink = '';

  // Bulk Add draft. Held on the State, not inside the dialog, so closing the
  // sheet and going back to Billing does not throw away half-typed stock.
  // Cleared once the batch is saved.
  // Stands in for "no dealer matched" so the suggestion popup stays open on
  // its "Add new dealer" row. Never reaches the field.
  static const String _kAddDealerOnly = '\u0000add-dealer';
  final _bulkDealerFocus = FocusNode();
  // ── GST page ──
  String _gstPeriod = 'month'; // 'month' | 'last' | 'custom'
  DateTimeRange? _gstCustomRange;
  String _gstTab = 'sales'; // 'sales' | 'purchase'
  final _gstSearchCtrl = TextEditingController();
  String _gstSearch = '';
  List<TransactionRecord> _gstTx = const [];
  List<DealerPurchase> _gstPurchases = const [];
  bool _gstLoading = false;
  final List<_BulkAddRow> _bulkRows = [];
  // Teardown deferred from a closed Bulk Add sheet. showDialog's future
  // resolves the instant Navigator.pop runs, while the dialog is still
  // painting its exit animation, so disposing a controller there is
  // disposing one the fields are about to read. These are freed when the
  // sheet next opens, and at the latest when the screen is disposed.
  final List<void Function()> _bulkPendingDispose = [];
  final TextEditingController _bulkDealerCtrl = TextEditingController();
  final TextEditingController _bulkInvoiceCtrl = TextEditingController();
  DateTime? _bulkPurchaseDate;


  List<Product> get _filteredProducts {
    return _products.where((p) {
      final matchCat = _selectedCategory == 'All' || p.category == _selectedCategory;
      final matchSearch = p.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          p.sku.toLowerCase().contains(_searchQuery.toLowerCase());
      return matchCat && matchSearch;
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
    _cleanupCupsOptions();
    _loadSettingsFromStorage();
    _loadProducts();
    _loadDashboardData();
    _loadSavedCustomers();
    _loadReportDealers(); // the product form's dealer dropdown needs this list
    ConnectivityService.instance.addListener(_onSyncComplete);
    _checkForUpdate();
    _loadCurrentVersion();
    ReceiptPrinter.preWarm();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncTaxRate());
    // Keep the scan/search bar focused when idle so a barcode scanner works
    // without clicking, and focus returns to it after each add.
    _searchFocus.addListener(_keepSearchFocusedWhenIdle);
  }

  void _keepSearchFocusedWhenIdle() {
    if (_searchFocus.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_selectedTab != 1 || _showSettings) return;          // only idle Billing screen
      if (ModalRoute.of(context)?.isCurrent == false) return;  // a dialog is open
      final pf = FocusManager.instance.primaryFocus;
      // Only reclaim focus if nothing meaningful grabbed it (e.g. tapped empty
      // space). Never steal from customer name/phone, discount, qty edits, etc.
      final somethingElseFocused = pf != null && pf.hasPrimaryFocus && pf != _searchFocus;
      if (!somethingElseFocused) _searchFocus.requestFocus();
    });
  }

  // Removes corrupted BillCat-specific CUPS options written by older app versions.
  // Those lpoptions entries caused Printers & Scanners in System Settings to freeze.
  Future<void> _cleanupCupsOptions() async {
    try {
      final file = File('${Platform.environment['HOME']}/.cups/lpoptions');
      if (!file.existsSync()) return;
      final lines = file.readAsLinesSync();
      final cleaned = lines.map((line) {
        // Remove BillCat_* media and PageSize options from any line
        var l = line.replaceAll(RegExp(r'\s*media=BillCat_\S+'), '');
        l = l.replaceAll(RegExp(r'\s*PageSize=Custom\.\d+x\d+'), '');
        return l.trim();
      }).where((l) => l.isNotEmpty).toList();
      if (cleaned.join('\n') != lines.join('\n')) {
        file.writeAsStringSync('${cleaned.join('\n')}\n');
      }
    } catch (_) {}
  }

  Future<void> _loadSettingsFromStorage() async {
    LabelPrinterService.load(); // device-local label-printer profile (not synced)
    final s = await LocalDbService.getSettings();
    if (!mounted) return;
    setState(() {
      _storeName = s['store_name'] ?? _storeName;
      _storeAddress = s['store_address'] ?? _storeAddress;
      _storePhone = s['store_phone'] ?? _storePhone;
      _storeEmail = s['store_email'] ?? _storeEmail;
      _storeGstin = s['store_gstin'] ?? _storeGstin;
      _receiptFooter = s['receipt_footer'] ?? _receiptFooter;
      _taxLabel = s['tax_label'] ?? _taxLabel;
      _taxRateDisplay = s['tax_rate'] ?? _taxRateDisplay;
      _taxEnabled = (s['tax_enabled'] ?? '1') == '1';
      _autoSaveReceipts = (s['receipt_autosave'] ?? '1') == '1';
      _receiptSaveDir = s['receipt_save_dir'] ?? '';
      _currencyCode = s['currency_code'] ?? _currencyCode;
      _currencySymbol = s['currency_symbol'] ?? _currencySymbol;
      _dialCode = s['dial_code'] ?? _dialCode;
      _paperSize = s['paper_size'] ?? _paperSize;
      _selectedPrinter = s['selected_printer'] ?? _selectedPrinter;
      // The counter's staff list and its current pick — device-local, like
      // the printer above: the people at this till are not the people at
      // another, so neither machine may overwrite the other's list.
      _salesperson = s['active_salesperson'] ?? '';
      _salespeople = (s['salespeople'] ?? '')
          .split('|')
          .where((x) => x.trim().isNotEmpty)
          .toList();
      // How wide the cart was last dragged on THIS machine — device-local,
      // like the printer above: screens differ, so one shop's monitor must
      // not set the panel width on another. Clamped to the same range the
      // divider allows, so a hand-edited or stale value can't wedge the
      // panel off-screen.
      _rightPanelWidth =
          (double.tryParse(s['cart_panel_width'] ?? '') ?? _rightPanelWidth)
              .clamp(375.0, 580.0);
      // Label size falls back to the (legacy) synced value for migration; the
      // printer NAME is device-local only — never inherited from another device.
      _barcodeLabelW = double.tryParse(s['barcode_label_w'] ?? '') ?? _barcodeLabelW;
      _barcodeLabelH = double.tryParse(s['barcode_label_h'] ?? '') ?? _barcodeLabelH;
      _barcodePerRow = int.tryParse(s['barcode_per_row'] ?? '') ?? _barcodePerRow;
      _printOrientation = s['print_orientation'] ?? _printOrientation;
      final savedLayout = s['invoice_layout'] ?? _invoiceLayout;
      const _validLayouts = ['Classic','Simple','Modern','GST','Landscape','Theme 1','Theme 2','Theme 3','Theme 4','Theme 5'];
      _invoiceLayout = _validLayouts.contains(savedLayout) ? savedLayout : 'Classic';
      _storeTerms = s['store_terms'] ?? _storeTerms;
      _logoPath = s['logo_path'] ?? _logoPath;
      // Prefer local setting; fall back to auth user metadata logo_url
      final metaLogoUrl = Supabase.instance.client.auth.currentUser
          ?.userMetadata?['logo_url'] as String? ?? '';
      _logoUrl = (s['logo_url']?.isNotEmpty == true ? s['logo_url']! : metaLogoUrl);
      _autoPrint = (s['auto_print'] ?? '0') == '1';
      _thermalAutoCut = (s['thermal_auto_cut'] ?? '1') == '1';
      final savedPrintDocType = s['print_doc_type'] ?? _lastPrintDocType;
      _lastPrintDocType = savedPrintDocType == 'Quotation' ? 'Quotation' : 'Invoice';
      _lastPrintToPrinter = (s['print_to_printer'] ?? '0') == '1';
      _lastPrintWhatsApp = (s['print_via_whatsapp'] ?? '0') == '1';
      _storeUpiId = s['store_upi_id'] ?? _storeUpiId;
      _ownerName   = s['owner_name']  ?? _ownerName;
      _nationality = s['nationality'] ?? _nationality;
      _city        = s['city']        ?? _city;
      _pincode     = s['pincode']     ?? _pincode;
      _stateName   = s['state_name']  ?? _stateName;
      _printUpiQr = (s['print_upi_qr'] ?? '1') == '1';
      try {
        final raw = s['upi_ids'] ?? '';
        _upiIds = raw.isEmpty
            ? []
            : List<String>.from(dart_convert.jsonDecode(raw) as List);
      } catch (_) {
        _upiIds = [];
      }
      _branchNumber = s['branch_number'] ?? _branchNumber;
      _ownerPasscode    = s['owner_passcode'] ?? '';
      _ownerLockEnabled = (s['owner_lock_enabled'] ?? '0') == '1';
      // Read from 'wa_enabled' (same key as the Windows app), not
      // 'wa_use_api': every settings save wrote 'wa_use_api' = '0', so a new
      // default on that key would never reach existing shops.
      _waUseApi = (s['wa_enabled'] ?? '1') == '1';
      _waPhoneNumberId = s['wa_phone_number_id'] ?? '';
      _waAccessToken = s['wa_access_token'] ?? '';
      _waGroupLink = s['wa_group_link'] ?? '';
      _editWaPhoneNumberId = _waPhoneNumberId;
      _editWaAccessToken = _waAccessToken;
      _editWaGroupLink = _waGroupLink;
    });
    // Device-local barcode config (printer name + label size) — overrides the
    // synced values so each machine keeps its own printer without clashing.
    final bc = await LabelPrinterService.loadBarcodeSettings();
    if (mounted && bc.isNotEmpty) {
      setState(() {
        _barcodeLabelW = (bc['labelW'] as num?)?.toDouble() ?? _barcodeLabelW;
        _barcodeLabelH = (bc['labelH'] as num?)?.toDouble() ?? _barcodeLabelH;
        _barcodePerRow = (bc['perRow'] as num?)?.toInt() ?? _barcodePerRow;
        _barcodeGapMm = (bc['gapMm'] as num?)?.toDouble() ?? _barcodeGapMm;
        _barcodePrinter = (bc['printer'] as String?) ?? _barcodePrinter;
      });
    }
    _syncTaxRate();
    _restoreActivePrinter();
    _refreshQueuedInvoiceNo();
  }

  void _refreshQueuedInvoiceNo() {
    final prefix = _storeName.trim().replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    final p = prefix.length >= 3 ? prefix.substring(0, 3) : prefix.padRight(3, 'X');
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final rng = Random.secure();
    final rand = List.generate(5, (_) => chars[rng.nextInt(chars.length)]).join();
    final txId = Uuid().v4();
    if (mounted) setState(() {
      _queuedInvoiceNo = '$p-$rand';
      _queuedTransactionId = txId;
    });
    _refreshInvoicePreview();
  }

  /// Reads the next number in the live series for display only. A pure read:
  /// nextInvoiceNumber() reserves nothing, so showing it here cannot move the
  /// series or skip a number. The bill still takes its number at checkout.
  Future<void> _refreshInvoicePreview() async {
    try {
      final next = await LocalDbService.nextInvoiceNumber();
      if (mounted) setState(() => _nextInvoicePreview = next);
    } catch (_) {}
  }

  Future<void> _restoreActivePrinter() async {
    if (_selectedPrinter == 'PDF Export' || _selectedPrinter == 'System Default') return;
    try {
      final printers = await Printing.listPrinters();
      final match = printers.where((p) => p.name == _selectedPrinter).toList();
      if (match.isNotEmpty && mounted) setState(() => _activePrinter = match.first);
    } catch (_) {}
  }

  void _syncTaxRate() {
    final cart = context.read<CartProvider>();
    cart.setTaxRate(_taxEnabled ? (double.tryParse(_taxRateDisplay) ?? 0.0) : 0.0);
  }

  Future<void> _loadSavedCustomers() async {
    final customers = await LocalDbService.getCustomers();
    if (mounted) setState(() => _savedCustomers = customers);
  }

  Future<void> _loadCurrentVersion() async {
    final v = await UpdateService.currentVersion();
    if (mounted) setState(() => _currentVersion = v);
  }

  Future<void> _checkForUpdate() async {
    try {
      final info = await UpdateService.checkForUpdate();
      if (mounted && info != null) setState(() => _updateInfo = info);
    } catch (_) {}
  }

  Future<void> _manualCheckForUpdate() async {
    if (_isCheckingUpdate) return;
    setState(() { _isCheckingUpdate = true; _updateDismissed = false; });
    try {
      final info = await UpdateService.checkForUpdate();
      if (!mounted) return;
      if (info != null) {
        setState(() { _updateInfo = info; _isCheckingUpdate = false; });
      } else {
        setState(() { _updateInfo = null; _isCheckingUpdate = false; });
        if (mounted) {
          _showToast('BillCat is up to date (v${_currentVersion.isNotEmpty ? _currentVersion : '1.0.0'})');
        }
      }
    } on UpdateCheckError catch (e) {
      if (mounted) {
        setState(() => _isCheckingUpdate = false);
        _showToast(e.message, isError: true);
      }
    } catch (_) {
      if (mounted) setState(() => _isCheckingUpdate = false);
    }
  }

  Future<void> _installUpdate() async {
    final info = _updateInfo;
    if (info == null || _downloadProgress != null) return;
    setState(() { _downloadProgress = 0.0; _downloadedPath = ''; });
    try {
      await UpdateService.installUpdate(
        info.downloadUrl,
        (p) { if (mounted) setState(() => _downloadProgress = p); },
      );
    } on UpdateCheckError catch (e) {
      if (mounted) {
        setState(() => _downloadProgress = null);
        _showToast(e.message, isError: true);
      }
    } catch (_) {
      if (mounted) setState(() => _downloadProgress = null);
    }
  }

  Future<void> _loadProducts() async {
    await LocalDbService.assignMissingBarcodeNos();
    final local = await LocalDbService.getProducts();
    final savedCats = await LocalDbService.getCategories();
    if (mounted) setState(() {
      _products = local;
      final seen = <String>{};
      // Merge: categories from DB table + categories from products
      final fromProducts = local
          .map((p) => p.category)
          .where((c) => c.isNotEmpty)
          .toSet();
      _userCategories = [
        ...savedCats,
        ...fromProducts.where((c) => !savedCats.contains(c)),
      ].where((c) => seen.add(c)).toList();
    });
  }

  Future<void> _loadDashboardData() async {
    // Keep a custom period in step with new sales, returns and edits.
    final custom = _customRange;
    if (custom != null && _reportSalesPeriod == 'Custom') {
      unawaited(_loadCustomPeriod(custom, _customRangeLabel));
    }
    final today     = DateTime.now();
    final yesterday = today.subtract(const Duration(days: 1));

    // Week: Mon–today
    final weekStart = today.subtract(Duration(days: today.weekday - 1));
    // Month: 1st of current month
    final monthStart = DateTime(today.year, today.month, 1);
    // Year: Jan 1
    final yearStart  = DateTime(today.year, 1, 1);

    final lastWeekSameDay = today.subtract(const Duration(days: 7));

    final results = await Future.wait([
      LocalDbService.getTransactionsForDate(today),
      LocalDbService.getTransactionsForDate(yesterday),
      LocalDbService.getTransactionsForRange(weekStart, today),
      LocalDbService.getTransactionsForRange(monthStart, today),
      LocalDbService.getTransactionsForRange(yearStart, today),
      LocalDbService.getTransactionsForDate(lastWeekSameDay),
    ]);

    final todayTx          = results[0];
    final yesterdayTx      = results[1];
    final weekTx           = results[2];
    final monthTx          = results[3];
    final yearTx           = results[4];
    final lastWeekSameDayTx = results[5];

    final products = await LocalDbService.getProducts();
    final catMap          = {for (final p in products) p.id: p.category};
    final buyingPriceMap  = {for (final p in products) p.id: p.buyingPrice};

    // Refund/exchange documents adjust revenue (their totals are negative),
    // but they are not additional *sales*: counting them inflated the
    // transaction count and dragged average order value down, and their
    // negative lines could push Items Sold below zero.
    bool isReturnDoc(TransactionRecord t) =>
        t.paymentMethod.toLowerCase() == 'refund' ||
        t.paymentMethod.toLowerCase().startsWith('exchange-') ||
        (t.invoiceNumber ?? '').startsWith('R-');

    double sales = 0, ySales = 0;
    int txCount = todayTx.where((t) => !isReturnDoc(t)).length,
        yTxCount = yesterdayTx.where((t) => !isReturnDoc(t)).length;
    int items = 0, yItems = 0;
    final catRevenue = <String, double>{};

    for (final t in todayTx) {
      sales += t.total;
      for (final i in t.items) {
        // Returned units reduce the count; exchange units still count as sold.
        items += i.quantity;
        final cat = catMap[i.productId] ?? 'Other';
        catRevenue[cat] = (catRevenue[cat] ?? 0) + i.total;
      }
    }
    for (final t in yesterdayTx) {
      ySales += t.total;
      for (final i in t.items) yItems += i.quantity;
    }

    double weekSales           = weekTx.fold(0.0,           (s, t) => s + t.total);
    double monthSales          = monthTx.fold(0.0,          (s, t) => s + t.total);
    double yearSales           = yearTx.fold(0.0,           (s, t) => s + t.total);
    double lastWeekSameDaySales = lastWeekSameDayTx.fold(0.0, (s, t) => s + t.total);

    int weekItems = 0, monthItems = 0, yearItems = 0;
    for (final t in weekTx)  { for (final i in t.items) weekItems  += i.quantity; }
    for (final t in monthTx) { for (final i in t.items) monthItems += i.quantity; }
    for (final t in yearTx)  { for (final i in t.items) yearItems  += i.quantity; }

    // ── Profit per period ─────────────────────────────────────────────────────
    double calcProfit(List<TransactionRecord> txs) {
      double profit = 0;
      for (final t in txs) {
        double cogs = 0;
        for (final i in t.items) {
          cogs += (buyingPriceMap[i.productId] ?? 0.0) * i.quantity;
        }
        profit += t.total - cogs;
      }
      return profit;
    }
    final profitToday = calcProfit(todayTx);
    final profitWeek  = calcProfit(weekTx);
    final profitMonth = calcProfit(monthTx);
    final profitYear  = calcProfit(yearTx);

    // ── Chart bars ────────────────────────────────────────────────────────────
    // Today: 8 three-hour slots
    final tSlotLabels = ['12a','3a','6a','9a','12p','3p','6p','9p'];
    final tSlotMap = {for (final l in tSlotLabels) l: 0.0};
    for (final t in todayTx) { final l = tSlotLabels[t.createdAt.hour ~/ 3]; tSlotMap[l] = tSlotMap[l]! + t.total; }
    final chartToday = tSlotLabels.map((l) => (l, tSlotMap[l]!)).toList();

    // Week: Mon–Sun
    const wLabels = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
    final wMap = {for (final l in wLabels) l: 0.0};
    for (final t in weekTx) { final l = wLabels[t.createdAt.weekday - 1]; wMap[l] = wMap[l]! + t.total; }
    final chartWeek = wLabels.map((l) => (l, wMap[l]!)).toList();

    // Month: weeks W1–W5
    const mLabels = ['W1','W2','W3','W4','W5'];
    final mMap = {for (final l in mLabels) l: 0.0};
    for (final t in monthTx) { final l = 'W${((t.createdAt.day - 1) ~/ 7) + 1}'; mMap[l] = (mMap[l] ?? 0) + t.total; }
    final chartMonth = mLabels.map((l) => (l, mMap[l]!)).toList();

    // Year: Jan–Dec
    final yMap = {for (int i = 1; i <= 12; i++) _monthName(i): 0.0};
    for (final t in yearTx) { final l = _monthName(t.createdAt.month); yMap[l] = yMap[l]! + t.total; }
    final chartYear = List.generate(12, (i) => (_monthName(i + 1), yMap[_monthName(i + 1)]!));

    // ── Top sold products ─────────────────────────────────────────────────────
    List<(String, int, double)> _topOf(List<TransactionRecord> txs) {
      final map = <String, (int, double)>{};
      for (final t in txs) {
        for (final item in t.items) {
          final e = map[item.productName] ?? (0, 0.0);
          map[item.productName] = (e.$1 + item.quantity, e.$2 + item.total);
        }
      }
      final sorted = map.entries.toList()..sort((a, b) => b.value.$1.compareTo(a.value.$1));
      return sorted.take(5).map((e) => (e.key, e.value.$1, e.value.$2)).toList();
    }
    final topToday = _topOf(todayTx);
    final topWeek  = _topOf(weekTx);
    final topMonth = _topOf(monthTx);
    final topYear  = _topOf(yearTx);

    const catColors = [
      Color(0xFF1B2B4B), Color(0xFF3B82F6), Color(0xFF10B981),
      Color(0xFFF59E0B), Color(0xFF8B5CF6), Color(0xFFEF4444),
    ];
    final sortedCats = catRevenue.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final dashCats = sortedCats.take(5).toList().asMap().entries.map((e) =>
      (e.value.key, e.value.value, catColors[e.key % catColors.length])).toList();

    // ── Payment breakdown ─────────────────────────────────────────────────────
    const payColors = {
      'cash':   Color(0xFF10B981),
      'card':   Color(0xFF3B82F6),
      'upi':    Color(0xFF8B5CF6),
      'hybrid': Color(0xFFF59E0B),
    };
    if (!mounted) return;
    setState(() {
      _dashSales      = sales;
      _dashTxCount    = txCount;
      _dashItemsSold  = items;
      _dashAvgOrder   = txCount > 0 ? sales / txCount : 0;
      _dashYestSales  = ySales;
      _dashYestTxCount = yTxCount;
      _dashYestItems  = yItems;
      _dashYestAvg    = yTxCount > 0 ? ySales / yTxCount : 0;
      _dashWeekSales  = weekSales;
      _dashMonthSales = monthSales;
      _dashYearSales  = yearSales;
      _dashWeekTxCount  = weekTx.length;  _dashWeekItems  = weekItems;  _dashWeekAvg  = weekTx.isNotEmpty  ? weekSales  / weekTx.length  : 0;
      _dashMonthTxCount = monthTx.length; _dashMonthItems = monthItems; _dashMonthAvg = monthTx.isNotEmpty ? monthSales / monthTx.length : 0;
      _dashYearTxCount  = yearTx.length;  _dashYearItems  = yearItems;  _dashYearAvg  = yearTx.isNotEmpty  ? yearSales  / yearTx.length  : 0;
      _chartBarsToday = chartToday;
      _chartBarsWeek  = chartWeek;
      _chartBarsMonth = chartMonth;
      _chartBarsYear  = chartYear;
      _dashLastWeekSameDaySales = lastWeekSameDaySales;
      _topProductsToday = topToday;
      _topProductsWeek  = topWeek;
      _topProductsMonth = topMonth;
      _topProductsYear  = topYear;
      _dashCategories = dashCats;
      _dashRecentTx   = todayTx.take(5).toList();
      _txListToday = todayTx;
      _txListWeek  = weekTx;
      _txListMonth = monthTx;
      _dashProfitToday = profitToday;
      _dashProfitWeek  = profitWeek;
      _dashProfitMonth = profitMonth;
      _dashProfitYear  = profitYear;
    });
  }

  void _onSyncComplete() {
    _loadProducts();
    _loadReportDealers(); // dealers added on another device → dealer dropdown
    _loadDashboardData();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    _printSafetyTimer?.cancel();
    _toastTimer?.cancel();
    ConnectivityService.instance.removeListener(_onSyncComplete);
    _searchController.dispose();
    _searchFocus.dispose();
    _customerNameCtrl.dispose();
    _customerPhoneCtrl.dispose();
    for (final l in _quoteLines) {
      l.dispose();
    }
    _quoteCustomerCtrl.dispose();
    _quotePhoneCtrl.dispose();
    _drainBulkDisposals();
    _bulkDealerFocus.dispose();
    _settingsSearchCtrl.dispose();
    _pBizCtrl.dispose(); _pOwnerCtrl.dispose(); _pPhoneCtrl.dispose();
    _pEmailCtrl.dispose(); _pAddrCtrl.dispose(); _pCityCtrl.dispose();
    _pPinCtrl.dispose(); _pGstinCtrl.dispose();
    _gstSearchCtrl.dispose();
    for (final r in _bulkRows) {
      r.dispose();
    }
    _bulkDealerCtrl.dispose();
    _bulkInvoiceCtrl.dispose();
    _hybridCashCtrl.dispose();
    _hybridUpiCtrl.dispose();
    _hybridCashFocus.dispose();
    _hybridUpiFocus.dispose();
    _customerNameFocus.dispose();
    _customerPhoneFocus.dispose();
    _addCustomerFocus.dispose();
    _discountFocus.dispose();
    _roundCtrl.dispose();
    _roundFocus.dispose();
    _customNameCtrl.dispose();
    _customPriceCtrl.dispose();
    _customNameFocus.dispose();
    _customPriceFocus.dispose();
    _variantNameFocus.dispose();
    super.dispose();
  }

  Timer? _toastTimer;

  void _showToast(String message, {bool isError = false}) {
    setState(() {
      _toastMessage = message;
      _toastIsError = isError;
      _toastVisible = true;
    });
    // One timer, cancelled and restarted each time: separate delayed futures
    // meant an earlier toast's timer hid a later one after a second or two,
    // which is how real errors flashed past unread.
    _toastTimer?.cancel();
    _toastTimer = Timer(
      // Errors carry the reason and need reading; successes can go quickly.
      Duration(seconds: isError ? 7 : 3),
      () { if (mounted) setState(() => _toastVisible = false); },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        backgroundColor: AppColors.background,
        body: Stack(
          children: [
            AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          child: _showSettings
              ? _buildSettingsPanel()
              : Column(
                  key: const ValueKey('main'),
                  children: [
                    _buildTopBar(),
                    _buildUpdateBanner(),
                    Expanded(
              child: IndexedStack(
                index: _selectedTab,
                children: [
                  _buildDashboardView(),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildLeftPanel(),
                      _buildResizeDivider(),
                      _buildRightPanel(),
                    ],
                  ),
                  _buildInventoryView(),
                  _buildReportsView(),
                  _buildUtilitiesView(),
                ],
              ),
            ),
                    _buildBottomBar(),
                  ],
                ),
        ),
            // ── Top toast ──
            _buildToast(),
            // ── Print loading overlay ──
            if (_isPrinting)
              _buildPrintingOverlay(),
          ],
        ),
    );
  }

  Widget _buildPrintingOverlay() {
    return Container(
      color: Colors.black.withValues(alpha: 0.35),
      child: Center(
        child: Container(
          width: 200,
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 44,
                height: 44,
                child: CircularProgressIndicator(
                  strokeWidth: 3.5,
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Preparing\nReceipt...',
                textAlign: TextAlign.center,
                style: GoogleFonts.manrope(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF1D1D1F),
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Top Toast ────────────────────────────────────────────────────────────────

  Widget _buildToast() {
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 380),
      curve: _toastVisible ? Curves.easeOutBack : Curves.easeIn,
      top: _toastVisible ? 24 : -80,
      left: 0,
      right: 0,
      child: Center(
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 280),
          opacity: _toastVisible ? 1.0 : 0.0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(
              color: _toastIsError
                  ? const Color(0xFFB71C1C)
                  : const Color(0xFF1D1D1F),
              borderRadius: BorderRadius.circular(32),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.18),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _toastIsError ? Icons.error_outline_rounded : Icons.check_circle_rounded,
                  color: _toastIsError ? Colors.red[200] : const Color(0xFF4CAF50),
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  _toastMessage,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Update Banner ────────────────────────────────────────────────────────────

  Widget _buildUpdateBanner() {
    if (_updateInfo == null || _updateDismissed) return const SizedBox.shrink();
    final info = _updateInfo!;
    final isDownloading = _downloadProgress != null && _downloadProgress! < 1.0;
    final isDone = _downloadProgress != null && _downloadProgress! >= 1.0;
    final bannerColor = info.mandatory ? AppColors.error : const Color(0xFF1565C0);

    return Material(
      color: bannerColor,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.system_update_alt_rounded,
                    color: Colors.white, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isDownloading
                        ? 'Installing BillCat ${info.version}...'
                        : 'BillCat ${info.version} is available'
                            '${info.releaseNotes.isNotEmpty ? ' — ${info.releaseNotes}' : ''}',
                    style: GoogleFonts.manrope(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 12),
                if (!isDownloading && !isDone)
                  TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.2),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 6),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6)),
                    ),
                    onPressed: _installUpdate,
                    child: const Text('Install Update',
                        style: TextStyle(fontSize: 12)),
                  ),
                if (!info.mandatory && !isDownloading) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 18),
                    onPressed: () => setState(() {
                      _updateDismissed = true;
                      _downloadProgress = null;
                    }),
                    tooltip: 'Dismiss',
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 28, minHeight: 28),
                  ),
                ],
              ],
            ),
            if (isDownloading) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: _downloadProgress,
                        backgroundColor: Colors.white.withValues(alpha: 0.3),
                        valueColor:
                            const AlwaysStoppedAnimation<Color>(Colors.white),
                        minHeight: 4,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${((_downloadProgress ?? 0) * 100).toInt()}%',
                    style: GoogleFonts.manrope(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Top Bar ─────────────────────────────────────────────────────────────────

  Widget _buildTopBar() {
    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 32),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          // Logo
          Image.asset('assets/images/billcat_icon.png', height: 100),
          const SizedBox(width: 20),
          // Nav tabs
          if (!_ownerLockEnabled || _isOwnerMode) ...[
            _navTab('Dashboard', 0),
            const SizedBox(width: 4),
          ],
          _navTab('Billing', 1),
          const SizedBox(width: 4),
          _navTab('Inventory', 2),
          if (!_ownerLockEnabled || _isOwnerMode) ...[
            const SizedBox(width: 4),
            _reportsDropdownTab(),
            const SizedBox(width: 4),
            _utilitiesDropdownTab(),
          ],
          const Spacer(),
          // Lock icon only shown when staff access control is enabled
          if (_ownerLockEnabled) ...[
            _topBarIconBtn(
              _isOwnerMode ? Icons.lock_open_outlined : Icons.lock_outline_rounded,
              _isOwnerMode ? 'Lock (Staff Mode)' : 'Owner Access',
              _isOwnerMode ? _lockOwnerMode : _showOwnerPasscodeDialog,
            ),
            const SizedBox(width: 8),
          ],
          // Print Barcodes (Inventory tab) or Printer (other tabs)
          if (_selectedTab == 2) ...[
            GestureDetector(
              onTap: _showBulkAddDialog,
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.playlist_add_rounded, color: AppColors.textDark, size: 16),
                  const SizedBox(width: 7),
                  Text('Bulk Add',
                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textDark)),
                ]),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () {
                _bulkPrintQtys = { for (final p in _products) p.id: p.stock > 0 ? p.stock : 1 };
                _bulkPrintSelected = {};
                _bulkPrinters = ['System Default'];
                _showBulkPrintDialog();
              },
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.barcode_reader, color: Colors.white, size: 15),
                  const SizedBox(width: 7),
                  Text('Print Barcodes',
                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
                ]),
              ),
            ),
          ],
          if (_selectedTab == 1) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _showReturnExchangeDialog,
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: AppColors.accentBlue,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.assignment_return_outlined,
                      color: Colors.white, size: 15),
                  const SizedBox(width: 7),
                  Text('Return/Exchange',
                      style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.white)),
                ]),
              ),
            ),
          ],
          if (_selectedTab != 2) ...[
            const SizedBox(width: 8),
            _topBarIconBtn(Icons.print_outlined, 'Printer', _showPrinterDialog),
          ],
          const SizedBox(width: 8),
          _topBarIconBtn(Icons.settings_outlined, 'Settings', _openSettings),
          const SizedBox(width: 16),
          // Profile avatar
          _buildProfileMenu(),
        ],
      ),
    );
  }

  // ── Return / Exchange ─────────────────────────────────────────────────────
  //
  // A return is recorded as a NEW transaction linked to the original by
  // invoice number ("R-<original>"): returned items carry negative
  // quantities (with the original bill's discount baked into their unit
  // price), exchange items are normal positive lines. Reports therefore
  // deduct refunds naturally, and insertReturnTransaction puts returned
  // stock back. No schema changes anywhere.

  /// Status chips for a bill: PAID/CREDIT plus RETURNED/EXCHANGED when a
  /// linked return exists. Returns are matched by their "R-<bill>" invoice
  /// number; a return that also contains positive-quantity lines was an
  /// exchange.
  List<(String, Color)> _billBadges(
      List<TransactionRecord> all, TransactionRecord t) {
    final out = <(String, Color)>[];
    final method = t.paymentMethod.toLowerCase();
    // The row IS a return document: label it by what it did.
    if (method == 'refund' ||
        method.startsWith('exchange-') ||
        (t.invoiceNumber ?? '').startsWith('R-')) {
      final hasExchange = t.items.any((i) => i.quantity > 0);
      out.add(hasExchange
          ? ('EXCHANGE', const Color(0xFF2563EB))
          : ('REFUND', const Color(0xFFDC2626)));
      return out;
    }
    if (method.contains('credit')) {
      out.add(('CREDIT', const Color(0xFFD97706)));
    } else {
      out.add(('PAID', const Color(0xFF16A34A)));
    }
    final retInv = 'r-${_billNumber(t)}'.toLowerCase();
    var returned = false, exchanged = false;
    for (final r in all) {
      if ((r.invoiceNumber ?? '').toLowerCase() != retInv) continue;
      returned = true;
      if (r.items.any((i) => i.quantity > 0)) exchanged = true;
    }
    if (exchanged) out.add(('EXCHANGED', const Color(0xFF2563EB)));
    if (returned && !exchanged) out.add(('RETURNED', const Color(0xFFDC2626)));
    return out;
  }

  /// Small pill used by [_billBadges].
  Widget _badgeChip(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Text(label,
            style: GoogleFonts.inter(
                fontSize: 9, fontWeight: FontWeight.w800, color: color)),
      );

  /// Indian-style comma grouping: 1234567.5 → "12,34,567.50".
  String _inr(double v) {
    final neg = v < 0;
    final parts = v.abs().toStringAsFixed(2).split('.');
    var intPart = parts[0];
    String grouped;
    if (intPart.length <= 3) {
      grouped = intPart;
    } else {
      final last3 = intPart.substring(intPart.length - 3);
      var rest = intPart.substring(0, intPart.length - 3);
      final buf = <String>[];
      while (rest.length > 2) {
        buf.insert(0, rest.substring(rest.length - 2));
        rest = rest.substring(0, rest.length - 2);
      }
      if (rest.isNotEmpty) buf.insert(0, rest);
      grouped = '${buf.join(',')},$last3';
    }
    return '${neg ? '-' : ''}$grouped.${parts[1]}';
  }

  /// Display number a bill is known by (matches what receipts print).
  String _billNumber(TransactionRecord t) => billNo(t);

  /// Quantity of [item] already returned against [original] in [all].
  int _alreadyReturned(List<TransactionRecord> all, TransactionRecord original,
      TransactionItem item) {
    final retInv = 'R-${_billNumber(original)}'.toLowerCase();
    var n = 0;
    for (final t in all) {
      if ((t.invoiceNumber ?? '').toLowerCase() != retInv) continue;
      for (final it in t.items) {
        if (it.quantity >= 0) continue;
        // Products are identified by id; two different products can share a
        // name, and matching on name alone made them block each other.
        final sameLine = item.productId.isNotEmpty
            ? (it.productId == item.productId &&
                it.variantId == item.variantId)
            : (it.productName == item.productName &&
                it.variantId == item.variantId);
        if (sameLine) n += -it.quantity;
      }
    }
    return n;
  }

  Future<void> _showReturnExchangeDialog() async {
    final all = await LocalDbService.getTransactions();
    if (!mounted) return;
    final searchCtrl = TextEditingController();
    final scanCtrl = TextEditingController();
    final custNameCtrl = TextEditingController();
    final custPhoneCtrl = TextEditingController();
    final scanFocus = FocusNode();
    // Keep the scan box hot exactly like the Billing screen does (see
    // _keepSearchFocusedWhenIdle): the moment focus falls to nothing, take it
    // back so the dialog is always waiting for a scanner. Never steal from a
    // field the user is actually typing in, nor from the browse picker — both
    // hold primary focus themselves.
    void keepScanFocusedWhenIdle() {
      if (scanFocus.hasFocus) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || scanFocus.context == null) return;
        final pf = FocusManager.instance.primaryFocus;
        final somethingElseFocused =
            pf != null && pf.hasPrimaryFocus && pf != scanFocus;
        if (!somethingElseFocused) scanFocus.requestFocus();
      });
    }
    scanFocus.addListener(keepScanFocusedWhenIdle);
    double creditSettled = 0;
    var topUpMethod = 'cash'; // how a COLLECT difference was paid
    TransactionRecord? bill;
    String? error;
    final returnQty = <int, int>{}; // item index in bill -> qty coming back
    final exchange = <_QuoteLine>[]; // replacement items (name locked)
    bool saving = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
        // ── money math ──
        final b = bill;
        double refund = 0, refundTax = 0;
        if (b != null) {
          final discountFactor =
              b.subtotal > 0 ? 1 - (b.discountAmount / b.subtotal) : 1.0;
          final taxRate = b.subtotal - b.discountAmount > 0
              ? b.taxAmount / (b.subtotal - b.discountAmount)
              : 0.0;
          for (var i = 0; i < b.items.length; i++) {
            final qty = returnQty[i] ?? 0;
            if (qty == 0) continue;
            final net = b.items[i].price * discountFactor * qty;
            refund += net;
            refundTax += net * taxRate;
          }
        }
        final currentRate = (double.tryParse(_taxRateDisplay) ?? 0) / 100;
        double exchangeVal = 0;
        for (final l in exchange) {
          exchangeVal += l.total;
        }
        final exchangeTax = exchangeVal * currentRate;
        final net = (exchangeVal + exchangeTax) - (refund + refundTax);
        final anyReturn = returnQty.values.any((v) => v > 0);
        final canConfirm = b != null && (anyReturn || exchange.isNotEmpty);

        Future<void> confirm({required String action}) async {
          if (b == null || saving) return;
          setLocal(() => saving = true);
          final discountFactor =
              b.subtotal > 0 ? 1 - (b.discountAmount / b.subtotal) : 1.0;
          final items = <TransactionItem>[];
          for (var i = 0; i < b.items.length; i++) {
            final qty = returnQty[i] ?? 0;
            if (qty == 0) continue;
            final src = b.items[i];
            items.add(TransactionItem(
              productId: src.productId,
              productName: src.productName,
              // Keep the exact discounted unit price: rounding it here and
              // then multiplying by qty drifted from the total shown on
              // screen (up to a rupee on large lines).
              price: src.price * discountFactor,
              quantity: -qty,
              variantId: src.variantId,
            ));
          }
          for (final l in exchange) {
            if (l.qty <= 0) continue;
            items.add(TransactionItem(
              productId: l.productId ?? '',
              productName: l.name.text.trim(),
              price: l.priceValue,
              quantity: l.qty,
              variantId: l.variantIdRef,
            ));
          }
          final subtotal = items.fold(0.0, (s, i) => s + i.price * i.quantity);
          final tax = exchangeTax - refundTax;
          final tx = TransactionRecord(
            id: const Uuid().v4(),
            invoiceNumber: 'R-${_billNumber(b)}',
            customerName: custNameCtrl.text.trim().isEmpty
                ? b.customerName
                : custNameCtrl.text.trim(),
            customerPhone: custPhoneCtrl.text.trim().isEmpty
                ? b.customerPhone
                : custPhoneCtrl.text.trim(),
            items: items,
            subtotal: double.parse(subtotal.toStringAsFixed(2)),
            discountAmount: 0,
            taxAmount: double.parse(tax.toStringAsFixed(2)),
            total: double.parse((subtotal + tax).toStringAsFixed(2)),
            // 'refund' when money goes out; a collected top-up is a sale of
            // the difference, so it carries the method it was paid with.
            paymentMethod: net > 0 ? 'exchange-$topUpMethod' : 'refund',
            createdAt: DateTime.now(),
          );
          try {
            await LocalDbService.insertReturnTransaction(tx);
            // If this customer owes money (udhaar), a refund should clear the
            // due first instead of paying cash out over an unpaid balance.
            final phone = (custPhoneCtrl.text.trim().isNotEmpty
                    ? custPhoneCtrl.text.trim()
                    : b.customerPhone) ??
                '';
            if (net < 0 && phone.isNotEmpty) {
              final owed = await LocalDbService.creditBalanceForPhone(phone);
              if (owed > 0) {
                final settle = owed < -net ? owed : -net;
                await LocalDbService.addCreditToCustomer(phone, -settle);
                creditSettled = settle;
              }
            }
          } catch (e) {
            // Never leave the dialog stuck on "Saving...": re-enable the
            // buttons and tell the operator, so the return can be retried.
            setLocal(() {
              saving = false;
              error = 'Could not save this return: $e';
            });
            return;
          }
          ConnectivityService.instance.syncNow();
          if (ctx.mounted) Navigator.pop(ctx);
          _loadProducts();
          _loadDashboardData();
          _showToast(net < 0
              ? (creditSettled > 0
                  ? 'Return recorded — $_currencySymbol${_inr(creditSettled)} '
                      'settled against dues, pay '
                      '$_currencySymbol${_inr(-net - creditSettled)}'
                  : 'Return recorded — refund $_currencySymbol${_inr(-net)}')
              : 'Exchange recorded — collect $_currencySymbol${net.toStringAsFixed(2)}');
          if (action == 'close') return; // recorded only, no document
          if (action == 'print') {
            await _printRecord(tx, docType: 'Return', toPrinter: true);
          } else {
            // E-BILL: share the return note as a PDF (WhatsApp/Mail/AirDrop).
            try {
              final bytes = await ReceiptPrinter.buildPdf(
                tx,
                storeName: _storeName, storeAddress: _storeAddress,
                storePhone: _storePhone, storeEmail: _storeEmail,
                storeGstin: _storeGstin, receiptFooter: _receiptFooter,
                taxLabel: _taxLabel, taxRate: _taxRateDisplay,
                currencySymbol: _currencySymbol, paperSize: _paperSize,
                orientation: _printOrientation, layout: _invoiceLayout,
                storeTerms: _storeTerms, logoPath: _logoPath,
                storeUpiId: _storeUpiId, docType: 'Return',
              );
              await Printing.sharePdf(
                  bytes: bytes,
                  filename: 'Return-${tx.invoiceNumber ?? 'note'}.pdf');
            } catch (e) {
              if (mounted) {
                _showToast('Could not create e-bill: $e', isError: true);
              }
            }
          }
        }

        void addExchange(Product p, ProductVariant? v) {
          final avail = v?.stock ?? p.stock;
          if (avail <= 0) {
            _showToast('${v == null ? p.name : '${p.name} · ${v.name}'} is out '
                'of stock — exchange recorded anyway', isError: true);
          }
          setLocal(() => exchange.add(_QuoteLine(
                initialName: v == null ? p.name : '${p.name} · ${v.name}',
                initialPrice: (v?.price ?? p.price).toStringAsFixed(2),
              )
                ..productId = p.id
                ..variantIdRef = v?.id));
          // Put the cursor back in the scan box so the next barcode just works
          // — including after the browse picker closes.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (scanFocus.context != null) scanFocus.requestFocus();
          });
        }

        // Barcode scanners type the code and press Enter — exact barcode
        // match adds instantly; a unique name match adds too; anything
        // ambiguous opens the picker pre-filtered by hand.
        void scanAdd(String raw) {
          final q = raw.trim();
          final s = q.toLowerCase();
          scanCtrl.clear();
          if (q.isEmpty) return;
          // Use the SAME tolerant matcher the Billing scan uses. A scanner
          // sends the full 13-digit EAN-13 (or a UPC-A with the leading zero
          // stripped) while the stored value is the 12-digit input, so plain
          // equality missed every real scan and fell through to the picker.
          for (final p in _products) {
            if (_barcodeMatches(p.barcodeNo, q)) {
              // Variant products carry stock/price per variant: adding the
              // base product would price it wrongly and move the wrong stock.
              if (p.variants.isNotEmpty) {
                _pickProductForReturn(ctx, addExchange);
                return;
              }
              addExchange(p, null);
              return;
            }
            for (final v in p.variants) {
              if (_barcodeMatches(v.barcodeNo, q)) {
                addExchange(p, v);
                return;
              }
            }
          }
          // Then SKU, mirroring the Billing search box.
          for (final p in _products) {
            if (p.sku.toLowerCase() == s) {
              if (p.variants.isNotEmpty) {
                _pickProductForReturn(ctx, addExchange);
                return;
              }
              addExchange(p, null);
              return;
            }
          }
          final byName = _products
              .where((p) => p.name.toLowerCase().contains(s))
              .toList();
          if (byName.length == 1 && byName.first.variants.isEmpty) {
            addExchange(byName.first, null);
            return;
          }
          _pickProductForReturn(ctx, addExchange);
        }

        return Dialog(
          backgroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: SizedBox(
            width: 560,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Icon(Icons.assignment_return_outlined,
                        size: 20, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                          b == null
                              ? 'Return / Exchange'
                              : 'Return / Exchange — #${_billNumber(b)}',
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.manrope(
                              fontSize: 17, fontWeight: FontWeight.w800)),
                    ),
                    if (b != null)
                      TextButton(
                        onPressed: () => setLocal(() {
                          bill = null;
                          returnQty.clear();
                        }),
                        child: Text('Change bill',
                            style: GoogleFonts.inter(fontSize: 12)),
                      ),
                    IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => Navigator.pop(ctx)),
                  ]),
                  const SizedBox(height: 12),
                  // ── bill picker: search or browse recent bills ──
                  if (b == null) ...[
                    TextField(
                      controller: searchCtrl,
                      autofocus: true,
                      style: GoogleFonts.inter(fontSize: 13),
                      onChanged: (_) => setLocal(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search invoice, customer, phone or item...',
                        prefixIcon: const Icon(Icons.search, size: 18),
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Builder(builder: (_) {
                      final q = searchCtrl.text
                          .trim()
                          .replaceAll('#', '')
                          .toLowerCase();
                      // Every document is listed — sales plus the return /
                      // exchange records themselves — so the history is
                      // complete. Tapping a return jumps to the bill it came
                      // from.
                      final sales = all.where((t) {
                        if (q.isEmpty) return true;
                        if ((t.invoiceNumber ?? '')
                            .toLowerCase()
                            .contains(q)) {
                          return true;
                        }
                        if (t.id
                            .replaceAll('-', '')
                            .toLowerCase()
                            .startsWith(q)) {
                          return true;
                        }
                        if ((t.customerName ?? '')
                            .toLowerCase()
                            .contains(q)) {
                          return true;
                        }
                        if ((t.customerPhone ?? '').contains(q)) return true;
                        return t.items.any((i) =>
                            i.productName.toLowerCase().contains(q));
                      }).take(30).toList();
                      if (sales.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text('No matching bills',
                              style: GoogleFonts.inter(
                                  fontSize: 13, color: AppColors.textMuted)),
                        );
                      }
                      return ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 340),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: sales.length,
                          itemBuilder: (_, i) {
                            final t = sales[i];
                            return InkWell(
                              onTap: () {
                                final inv = t.invoiceNumber ?? '';
                                // A pure refund can't be returned again, so
                                // it redirects to its original bill. An
                                // EXCHANGE document handed goods to the
                                // customer, so it must be openable itself.
                                final hasOutgoing =
                                    t.items.any((i) => i.quantity > 0);
                                final isReturnDoc = !hasOutgoing &&
                                    (t.paymentMethod.toLowerCase() == 'refund' ||
                                        inv.startsWith('R-'));
                                // A return document can't itself be returned:
                                // open the original bill it was raised against.
                                TransactionRecord? target = t;
                                if (isReturnDoc) {
                                  final origNo =
                                      inv.replaceFirst('R-', '').toLowerCase();
                                  target = null;
                                  for (final o in all) {
                                    if (billNo(o).toLowerCase() == origNo) {
                                      target = o;
                                      break;
                                    }
                                  }
                                  if (target == null) {
                                    _showToast(
                                        'Original bill for this return is not '
                                        'on this device',
                                        isError: true);
                                    return;
                                  }
                                }
                                setLocal(() {
                                  bill = target;
                                  returnQty.clear();
                                  // Exchange lines belong to the bill they
                                  // were added against — never carry them
                                  // onto a different customer's bill.
                                  for (final l in exchange) {
                                    final d = l;
                                    Future.delayed(
                                        const Duration(milliseconds: 400),
                                        d.dispose);
                                  }
                                  exchange.clear();
                                  scanCtrl.clear();
                                  error = null;
                                  custNameCtrl.text = target!.customerName ?? '';
                                  custPhoneCtrl.text = target.customerPhone ?? '';
                                });
                                // Bill chosen → the dialog is ready to scan.
                                WidgetsBinding.instance
                                    .addPostFrameCallback((_) {
                                  if (scanFocus.context != null) {
                                    scanFocus.requestFocus();
                                  }
                                });
                              },
                              borderRadius: BorderRadius.circular(10),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 9),
                                child: Row(children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text('#${_billNumber(t)}',
                                            style: GoogleFonts.inter(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700)),
                                        Text(
                                            '${_fmtDate(t.createdAt)} · ${t.items.length} item${t.items.length == 1 ? '' : 's'}'
                                            '${(t.customerName ?? '').isNotEmpty ? ' · ${t.customerName}' : ''}',
                                            style: GoogleFonts.inter(
                                                fontSize: 11,
                                                color: AppColors.textMuted)),
                                        const SizedBox(height: 4),
                                        Wrap(
                                          spacing: 5,
                                          runSpacing: 4,
                                          children: [
                                            for (final badge
                                                in _billBadges(all, t))
                                              _badgeChip(badge.$1, badge.$2),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                      '$_currencySymbol${_inr(t.total)}',
                                      style: GoogleFonts.inter(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: t.total < 0
                                              ? const Color(0xFFDC2626)
                                              : AppColors.textDark)),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.chevron_right_rounded,
                                      size: 16, color: AppColors.textMuted),
                                ]),
                              ),
                            );
                          },
                        ),
                      );
                    }),
                  ],
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(error!,
                          style: GoogleFonts.inter(
                              fontSize: 12, color: Colors.red)),
                    ),
                  if (b != null) ...[
                    const SizedBox(height: 14),
                    Text('Bill #${_billNumber(b)} · ${_fmtDate(b.createdAt)}',
                        style: GoogleFonts.inter(
                            fontSize: 12, color: AppColors.textMuted)),
                    const SizedBox(height: 10),
                    // Customer details — prefilled from the bill, editable
                    // (walk-in sales often have no name on the original).
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: custNameCtrl,
                          style: GoogleFonts.inter(fontSize: 13),
                          decoration: InputDecoration(
                            hintText: 'Customer name',
                            prefixIcon:
                                const Icon(Icons.person_outline, size: 16),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 190,
                        child: TextField(
                          controller: custPhoneCtrl,
                          style: GoogleFonts.inter(fontSize: 13),
                          decoration: InputDecoration(
                            hintText: 'Phone',
                            prefixIcon:
                                const Icon(Icons.phone_outlined, size: 16),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 16),
                    // ── returned items ──
                    Text('ITEMS ON THIS BILL',
                        style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                            color: AppColors.textMuted)),
                    const SizedBox(height: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 230),
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            for (var i = 0; i < b.items.length; i++)
                              Builder(builder: (_) {
                                final it = b.items[i];
                                final maxQty = it.quantity -
                                    _alreadyReturned(all, b, it);
                                final sel = returnQty[i] ?? 0;
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding: const EdgeInsets.fromLTRB(
                                      12, 8, 8, 8),
                                  decoration: BoxDecoration(
                                    color: sel > 0
                                        ? const Color(0xFFFEF2F2)
                                        : AppColors.surface,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                        color: sel > 0
                                            ? const Color(0xFFFECACA)
                                            : AppColors.border),
                                  ),
                                  child: Row(children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(it.productName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: GoogleFonts.inter(
                                                  fontSize: 13,
                                                  fontWeight:
                                                      FontWeight.w600)),
                                          const SizedBox(height: 2),
                                          Text(
                                              '${fmtMoney(_currencySymbol, it.price)} × ${it.quantity}',
                                              style: GoogleFonts.inter(
                                                  fontSize: 11,
                                                  color:
                                                      AppColors.textMuted)),
                                        ],
                                      ),
                                    ),
                                    if (maxQty <= 0)
                                      Text('already returned',
                                          style: GoogleFonts.inter(
                                              fontSize: 11,
                                              color: AppColors.textMuted))
                                    else ...[
                                      if (sel > 0) ...[
                                        IconButton(
                                          icon: const Icon(
                                              Icons.remove_circle_outline,
                                              size: 16),
                                          color: Colors.red,
                                          onPressed: () => setLocal(
                                              () => returnQty[i] = sel - 1),
                                        ),
                                        Text('$sel/$maxQty',
                                            style: GoogleFonts.inter(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                                color: Colors.red)),
                                        const SizedBox(width: 6),
                                      ],
                                      OutlinedButton(
                                        onPressed: sel < maxQty
                                            ? () => setLocal(() =>
                                                returnQty[i] = sel + 1)
                                            : null,
                                        style: OutlinedButton.styleFrom(
                                          visualDensity:
                                              VisualDensity.compact,
                                          side: const BorderSide(
                                              color: AppColors.border),
                                        ),
                                        child: Text('RETURN',
                                            style: GoogleFonts.inter(
                                                fontSize: 10,
                                                fontWeight:
                                                    FontWeight.w800)),
                                      ),
                                      const SizedBox(width: 6),
                                      OutlinedButton(
                                        // Marks the item as coming back and
                                        // jumps to the scan box so the
                                        // replacement can be scanned straight
                                        // away — no extra popup.
                                        onPressed: sel < maxQty
                                            ? () {
                                                setLocal(() =>
                                                    returnQty[i] = sel + 1);
                                                scanFocus.requestFocus();
                                              }
                                            : null,
                                        style: OutlinedButton.styleFrom(
                                          visualDensity:
                                              VisualDensity.compact,
                                          side: const BorderSide(
                                              color: AppColors.border),
                                        ),
                                        child: Text('EXCHANGE',
                                            style: GoogleFonts.inter(
                                                fontSize: 10,
                                                fontWeight:
                                                    FontWeight.w800)),
                                      ),
                                    ],
                                  ]),
                                );
                              }),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text('EXCHANGE WITH',
                        style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                            color: AppColors.textMuted)),
                    const SizedBox(height: 8),
                    // ── exchange items: scan or search to add ──
                    TextField(
                      controller: scanCtrl,
                      focusNode: scanFocus,
                      // A scanner types into whatever holds focus. Once a bill
                      // is chosen the bill-search box is gone, so without this
                      // nothing is focused and the whole scan is dropped.
                      autofocus: true,
                      // A scanner gun types the code and sends NO Enter, so
                      // matching only on submit never fired. The Billing search
                      // box matches on every keystroke and adds the moment one
                      // lands — do the same here. Enter still works below for
                      // typed searches and name lookups.
                      onChanged: (v) {
                        final query = v.trim();
                        if (query.isEmpty) return;
                        for (final p in _products) {
                          if (_barcodeMatches(p.barcodeNo, query) ||
                              p.sku.toLowerCase() == query.toLowerCase()) {
                            scanCtrl.clear();
                            // Variants price and stock separately, so the base
                            // product must never be added on its own.
                            if (p.variants.isNotEmpty) {
                              _pickProductForReturn(ctx, addExchange);
                            } else {
                              addExchange(p, null);
                            }
                            return;
                          }
                          for (final vr in p.variants) {
                            if (_barcodeMatches(vr.barcodeNo, query)) {
                              scanCtrl.clear();
                              addExchange(p, vr);
                              return;
                            }
                          }
                        }
                      },
                      onSubmitted: scanAdd,
                      style: GoogleFonts.inter(fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Scan barcode or search a product to add...',
                        prefixIcon:
                            const Icon(Icons.qr_code_scanner, size: 18),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.add, size: 18),
                          tooltip: 'Browse products',
                          onPressed: () =>
                              _pickProductForReturn(ctx, addExchange),
                        ),
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    for (var i = 0; i < exchange.length; i++)
                      Container(
                        margin: const EdgeInsets.only(top: 6),
                        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(10),
                          border:
                              Border.all(color: const Color(0xFFBFDBFE)),
                        ),
                        child: Row(children: [
                        Expanded(
                            child: Text(exchange[i].name.text,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600))),
                        IconButton(
                          icon: const Icon(Icons.remove_circle_outline,
                              size: 18),
                          onPressed: exchange[i].qty > 1
                              ? () => setLocal(() => exchange[i].qty--)
                              : null,
                        ),
                        Text('${exchange[i].qty}',
                            style: GoogleFonts.inter(
                                fontSize: 13, fontWeight: FontWeight.w700)),
                        IconButton(
                          icon:
                              const Icon(Icons.add_circle_outline, size: 18),
                          onPressed: () => setLocal(() => exchange[i].qty++),
                        ),
                        SizedBox(
                          width: 80,
                          child: Text(
                              '$_currencySymbol${_inr(exchange[i].total)}',
                              textAlign: TextAlign.right,
                              style: GoogleFonts.inter(fontSize: 13)),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 15),
                          onPressed: () => setLocal(() {
                            final l = exchange.removeAt(i);
                            Future.delayed(
                                const Duration(milliseconds: 400), l.dispose);
                          }),
                        ),
                      ])),
                    const SizedBox(height: 14),
                    // ── summary ──
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(children: [
                    Row(children: [
                      Text('OLD BILL AMOUNT',
                          style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textMuted)),
                      const Spacer(),
                      Text('$_currencySymbol${_inr(b.total)}',
                          style: GoogleFonts.inter(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                    ]),
                    if (anyReturn)
                      Row(children: [
                        Text('RETURNING NOW',
                            style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textMuted)),
                        const Spacer(),
                        Text(
                            '-$_currencySymbol${_inr(refund + refundTax)}',
                            style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.red)),
                      ]),
                    if (exchange.isNotEmpty)
                      Row(children: [
                        Text('NEW ITEMS',
                            style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textMuted)),
                        const Spacer(),
                        Text(
                            '$_currencySymbol${_inr(exchangeVal + exchangeTax)}',
                            style: GoogleFonts.inter(
                                fontSize: 13, fontWeight: FontWeight.w600)),
                      ]),
                    const SizedBox(height: 6),
                    Row(children: [
                      Text(
                          net < 0
                              ? 'REFUND TO CUSTOMER'
                              : 'COLLECT FROM CUSTOMER',
                          style: GoogleFonts.manrope(
                              fontSize: 13, fontWeight: FontWeight.w800)),
                      const Spacer(),
                      Text(
                          '$_currencySymbol${_inr(net.abs())}',
                          style: GoogleFonts.manrope(
                              fontSize: 17, fontWeight: FontWeight.w800,
                              color: net < 0
                                  ? Colors.red
                                  : AppColors.primary)),
                    ]),
                    ]),
                    ),
                    if (net > 0) ...[
                      const SizedBox(height: 10),
                      Row(children: [
                        Text('PAID BY',
                            style: GoogleFonts.inter(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.2,
                                color: AppColors.textMuted)),
                        const SizedBox(width: 10),
                        for (final m in const ['cash', 'card', 'upi'])
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(m.toUpperCase(),
                                  style: GoogleFonts.inter(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700)),
                              selected: topUpMethod == m,
                              onSelected: (_) =>
                                  setLocal(() => topUpMethod = m),
                            ),
                          ),
                      ]),
                    ],
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: canConfirm && !saving
                              ? () => confirm(action: 'print')
                              : null,
                          icon: const Icon(Icons.print_outlined, size: 16),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding:
                                const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          label: Text(saving ? 'Saving...' : 'PRINT RECEIPT',
                              style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: canConfirm && !saving
                              ? () => confirm(action: 'ebill')
                              : null,
                          icon: const Icon(Icons.ios_share_outlined,
                              size: 16),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: AppColors.border),
                            padding:
                                const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          label: Text('E-BILL',
                              style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textDark)),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: canConfirm && !saving
                            ? () => confirm(action: 'close')
                            : null,
                        icon: const Icon(Icons.check_circle_outline, size: 17),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF16A34A),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        label: Text('CLOSE BILL',
                            style: GoogleFonts.inter(
                                fontSize: 13, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      }),
    );
    // The dialog route keeps animating out briefly after the future
    // resolves — disposing controllers immediately crashes that last frame.
    await Future.delayed(const Duration(milliseconds: 400));
    searchCtrl.dispose();
    scanCtrl.dispose();
    custNameCtrl.dispose();
    custPhoneCtrl.dispose();
    scanFocus.dispose();
    for (final l in exchange) {
      l.dispose();
    }
  }

  /// Product (and variant) picker for the exchange list.
  void _pickProductForReturn(BuildContext parentCtx,
      void Function(Product, ProductVariant?) onPick) {
    if (_products.isEmpty) {
      _showToast('No products in inventory to exchange with', isError: true);
      return;
    }
    String query = '';
    // useRootNavigator: false keeps this picker inside the same navigator as
    // the Return/Exchange dialog it opens from, so it reliably appears above
    // it instead of being swallowed by the root route.
    showDialog(
      context: parentCtx,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
        final list = _products
            .where(
                (p) => p.name.toLowerCase().contains(query.toLowerCase()))
            .toList();
        return Dialog(
          backgroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: SizedBox(
            width: 420,
            height: 460,
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  autofocus: true,
                  onChanged: (v) => setLocal(() => query = v),
                  decoration: InputDecoration(
                    hintText: 'Search products...',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final p = list[i];
                    final variants = p.variants;
                    if (variants.isEmpty) {
                      return ListTile(
                        dense: true,
                        title: Text(p.name,
                            style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w600)),
                        trailing: Text(
                            fmtMoney(_currencySymbol, p.price),
                            style: GoogleFonts.inter(fontSize: 13)),
                        onTap: () {
                          Navigator.pop(ctx);
                          onPick(p, null);
                        },
                      );
                    }
                    return ExpansionTile(
                      dense: true,
                      title: Text(p.name,
                          style: GoogleFonts.inter(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                      children: [
                        for (final v in variants)
                          ListTile(
                            dense: true,
                            title: Text(v.name,
                                style: GoogleFonts.inter(fontSize: 12)),
                            trailing: Text(
                                fmtMoney(_currencySymbol, v.price),
                                style: GoogleFonts.inter(fontSize: 12)),
                            onTap: () {
                              Navigator.pop(ctx);
                              onPick(p, v);
                            },
                          ),
                      ],
                    );
                  },
                ),
              ),
            ]),
          ),
        );
      }),
    );
  }

  Widget _navTab(String label, int index) {
    final selected = _selectedTab == index;
    return _NavHoverTab(
      selected: selected,
      onTap: () {
        setState(() => _selectedTab = index);
        // Returning to Billing → focus the scan bar so scanning works instantly.
        if (index == 1) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _selectedTab == 1 && !_showSettings) _searchFocus.requestFocus();
          });
        }
      },
      label: label,
    );
  }

  Widget _reportsDropdownTab() {
    final selected = _selectedTab == 3;
    return PopupMenuButton<String>(
      tooltip: '',
      offset: const Offset(0, 40),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      color: Colors.white,
      elevation: 4,
      onSelected: (value) {
        setState(() {
          _selectedTab = 3;
          _reportView = value;
        });
        if (value == 'Customers') _loadReportCustomers();
        if (value == 'Dealers') _loadReportDealers();
      },
      itemBuilder: (_) => [
        'Sales', 'Customers', 'Dealers', 'Inventory',
      ].map((v) => PopupMenuItem<String>(
        value: v,
        height: 40,
        child: Row(
          children: [
            Icon(
              switch (v) {
                'Sales'     => Icons.bar_chart_rounded,
                'Customers' => Icons.people_alt_outlined,
                'Dealers'   => Icons.local_shipping_outlined,
                _           => Icons.inventory_2_outlined,
              },
              size: 16,
              color: (selected && _reportView == v) ? AppColors.accentBlue : AppColors.textMuted,
            ),
            const SizedBox(width: 10),
            Text(v, style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: (selected && _reportView == v) ? FontWeight.w700 : FontWeight.w500,
              color: (selected && _reportView == v) ? AppColors.accentBlue : AppColors.textDark,
            )),
          ],
        ),
      )).toList(),
      child: _DropdownNavHover(
        selected: selected,
        label: selected ? _reportView : 'Reports',
      ),
    );
  }

  Widget _utilitiesDropdownTab() {
    final selected = _selectedTab == 4;
    return PopupMenuButton<String>(
      tooltip: '',
      offset: const Offset(0, 40),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      color: Colors.white,
      elevation: 4,
      onSelected: (value) {
        setState(() {
          _selectedTab = 4;
          _utilitiesView = value;
        });
        if (value == 'GST') _loadGstPeriod();
      },
      itemBuilder: (_) => [
        'Quotation',
        'GST',
      ].map((v) => PopupMenuItem<String>(
        value: v,
        height: 40,
        child: Row(children: [
          Icon(
            switch (v) {
              'Quotation' => Icons.request_quote_outlined,
              'GST'       => Icons.receipt_long_outlined,
              _           => Icons.build_outlined,
            },
            size: 16,
            color: (selected && _utilitiesView == v) ? AppColors.accentBlue : AppColors.textMuted,
          ),
          const SizedBox(width: 10),
          Text(v, style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: (selected && _utilitiesView == v) ? FontWeight.w700 : FontWeight.w500,
            color: (selected && _utilitiesView == v) ? AppColors.accentBlue : AppColors.textDark,
          )),
        ]),
      )).toList(),
      child: _DropdownNavHover(
        selected: selected,
        label: selected ? _utilitiesView : 'Utilities',
      ),
    );
  }

  // ── Left Panel ───────────────────────────────────────────────────────────────

  Widget _buildLeftPanel() {
    return Expanded(
      flex: 62,
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Search bar
            _HoverShadowBox(
              borderRadius: 14,
              child: Container(
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
                boxShadow: const [
                  BoxShadow(color: AppColors.cardShadow, blurRadius: 4, offset: Offset(0, 2)),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(width: 16),
                  const Icon(Icons.qr_code_scanner_rounded, color: AppColors.primary, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      focusNode: _searchFocus,
                      autofocus: true,
                      onChanged: (v) {
                        setState(() => _searchQuery = v);
                        // Auto-add on exact barcode/SKU match (barcode scanner hit)
                        final query = v.trim();
                        if (query.isNotEmpty) {
                          final match = _products.cast<Product?>().firstWhere(
                            (p) => _barcodeMatches(p!.barcodeNo, query) || p.sku.toLowerCase() == query.toLowerCase(), orElse: () => null);
                          if (match != null) {
                            context.read<CartProvider>().addProduct(match);
                            setState(() { _searchQuery = ''; _searchController.clear(); });
                            _showToast('${match.name} added to cart');
                            _searchFocus.unfocus();
                          }
                        }
                      },
                      onSubmitted: (v) {
                        final query = v.trim();
                        if (query.isEmpty) return;
                        // Barcode no match first, then SKU, then name, then partial SKU
                        Product? match = _products.cast<Product?>().firstWhere(
                          (p) => _barcodeMatches(p!.barcodeNo, query), orElse: () => null);
                        match ??= _products.cast<Product?>().firstWhere(
                          (p) => p!.sku.toLowerCase() == query.toLowerCase(), orElse: () => null);
                        match ??= _products.cast<Product?>().firstWhere(
                          (p) => p!.name.toLowerCase() == query.toLowerCase(), orElse: () => null);
                        match ??= _products.cast<Product?>().firstWhere(
                          (p) => p!.sku.toLowerCase().contains(query.toLowerCase()), orElse: () => null);
                        if (match != null) {
                          context.read<CartProvider>().addProduct(match);
                          setState(() { _searchQuery = ''; _searchController.clear(); });
                          _showToast('${match.name} added to cart');
                          _searchFocus.requestFocus(); // keep focus for the next scan
                        } else {
                          _showToast('No product found for "$query"', isError: true);
                        }
                      },
                      style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.textDark),
                      decoration: InputDecoration(
                        hintText: 'Scan or type item name...',
                        hintStyle: GoogleFonts.inter(color: AppColors.textMuted.withValues(alpha: 0.5), fontSize: 14, fontWeight: FontWeight.w400),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  if (_searchQuery.isNotEmpty) ...[
                    GestureDetector(
                      onTap: () => setState(() {
                        _searchQuery = '';
                        _searchController.clear();
                      }),
                      child: Container(
                        margin: const EdgeInsets.only(right: 12),
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(11)),
                        child: const Icon(Icons.close_rounded, size: 14, color: AppColors.textMuted),
                      ),
                    ),
                  ] else
                    const SizedBox(width: 16),
                ],
              ),
            ),
            ), // _HoverShadowBox
            const SizedBox(height: 20),
            // Category chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ['All', ..._userCategories.where((c) => _products.any((p) => p.category == c))].map((cat) {
                  final selected = _selectedCategory == cat;
                  return Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: _CategoryChip(
                      label: cat,
                      selected: selected,
                      onTap: () => setState(() => _selectedCategory = cat),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 20),
            // Product grid
            Expanded(
              child: Consumer<CartProvider>(
                builder: (context, cart, _) {
                  final controller = ScrollController();
                  return Scrollbar(
                    controller: controller,
                    thickness: 4,
                    radius: const Radius.circular(4),
                    thumbVisibility: false,
                    child: GridView.builder(
                      controller: controller,
                      padding: const EdgeInsets.only(right: 8),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 220,
                        mainAxisSpacing: 20,
                        crossAxisSpacing: 20,
                        childAspectRatio: 0.72,
                      ),
                      itemCount: _displayGridItems.length,
                      itemBuilder: (_, i) {
                        final item = _displayGridItems[i];
                        if (item is Product) {
                          return _ProductCard(
                            product: item,
                            onTap: () => _onProductTap(cart, item),
                            currencySymbol: _currencySymbol,
                            variantsExpanded: _expandedVariantProductId == item.id,
                            onVariantArrowTap: () => setState(() {
                              _expandedVariantProductId =
                                  _expandedVariantProductId == item.id ? null : item.id;
                            }),
                          );
                        }
                        final pair = item as (Product, ProductVariant);
                        return _VariantCard(
                          product: pair.$1,
                          variant: pair.$2,
                          currencySymbol: _currencySymbol,
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // A product with variants expands its variant cards inline in the grid;
  // a plain product is added straight to the cart.
  void _onProductTap(CartProvider cart, Product product) {
    if (product.hasVariants) {
      setState(() {
        _expandedVariantProductId =
            _expandedVariantProductId == product.id ? null : product.id;
      });
    } else {
      cart.addProduct(product);
    }
  }

  // ── Right Panel ──────────────────────────────────────────────────────────────

  Widget _buildResizeDivider() {
    return GestureDetector(
      onHorizontalDragUpdate: (details) {
        setState(() {
          _rightPanelWidth =
              (_rightPanelWidth - details.delta.dx).clamp(375.0, 580.0);
        });
      },
      // Saved once the divider is let go, not on every frame of the drag:
      // the width is then restored on the next start, so the cart keeps the
      // size this shop set instead of snapping back to 375.
      onHorizontalDragEnd: (_) {
        LocalDbService.saveSettings(
            {'cart_panel_width': _rightPanelWidth.toStringAsFixed(1)});
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeColumn,
        child: Container(
          width: 6,
          color: Colors.transparent,
          child: Center(
            child: Container(width: 1, color: AppColors.border),
          ),
        ),
      ),
    );
  }

  Widget _buildRightPanel() {
    return Container(
      width: _rightPanelWidth,
      color: Colors.white,
      child: Consumer<CartProvider>(
        builder: (context, cart, _) => Column(
          children: [
            _buildCustomerBar(cart),
            _buildCartTable(cart),
            _buildSummary(cart),
            _buildPaymentMethods(cart),
            _buildActionButtons(context, cart),
          ],
        ),
      ),
    );
  }

  Widget _buildCustomerBar(CartProvider cart) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          // Customer Name with autocomplete
          Expanded(
            flex: 1,
            child: _customerAutocomplete(
              controller: _customerNameCtrl,
              focusNode: _customerNameFocus,
              icon: Icons.person_outline_rounded,
              hint: 'Customer Name',
              filterFn: (c, q) => c.name.toLowerCase().contains(q.toLowerCase()),
              displayFn: (c) => c.name,
              onChanged: (v) { cart.customerName = v; setState(() {}); },
              textInputAction: TextInputAction.next,
              onOptionsChanged: (opts) => _nameAcOptions = opts,
              currentOptions: _nameAcOptions,
              onFieldSubmitted: () => _customerPhoneFocus.requestFocus(),
              onSelected: (c) {
                _customerNameCtrl.text = c.name;
                _customerPhoneCtrl.text = c.phone ?? '';
                cart.customerName = c.name;
                cart.customerPhone = c.phone ?? '';
                setState(() {});
                if (!_acSkipRefocus) Future.microtask(() => _customerNameFocus.requestFocus());
                _acSkipRefocus = false;
              },
            ),
          ),
          const SizedBox(width: 10),
          // Phone with autocomplete
          Expanded(
            flex: 1,
            child: _customerAutocomplete(
              controller: _customerPhoneCtrl,
              focusNode: _customerPhoneFocus,
              icon: Icons.phone_outlined,
              hint: 'Phone Number',
              filterFn: (c, q) => (c.phone ?? '').contains(q),
              displayFn: (c) => c.phone ?? '',
              onChanged: (v) { cart.customerPhone = v; setState(() {}); },
              onOptionsChanged: (opts) => _phoneAcOptions = opts,
              currentOptions: _phoneAcOptions,
              onSelected: (c) {
                _customerNameCtrl.text = c.name;
                _customerPhoneCtrl.text = c.phone ?? '';
                cart.customerName = c.name;
                cart.customerPhone = c.phone ?? '';
                setState(() {});
                if (!_acSkipRefocus) Future.microtask(() => _customerPhoneFocus.requestFocus());
                _acSkipRefocus = false;
              },
              keyboardType: TextInputType.phone,
              onFieldSubmitted: () {
                final name  = _customerNameCtrl.text.trim();
                final phone = _customerPhoneCtrl.text.trim();
                final hasData = name.isNotEmpty || phone.isNotEmpty;
                if (hasData) {
                  final isSaved = _savedCustomers.any((c) =>
                    (name.isNotEmpty && c.name.toLowerCase() == name.toLowerCase()) ||
                    (phone.isNotEmpty && (c.phone ?? '') == phone));
                  if (!isSaved) {
                    _customerPhoneFocus.unfocus();
                    _showAddCustomerDialog(cart);
                    return;
                  }
                }
                _addCustomerFocus.requestFocus();
              },
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
          ),
          const SizedBox(width: 10),
          ListenableBuilder(
            listenable: Listenable.merge([_customerNameCtrl, _customerPhoneCtrl]),
            builder: (context, _) {
              final name  = _customerNameCtrl.text.trim();
              final phone = _customerPhoneCtrl.text.trim();
              final hasData = name.isNotEmpty || phone.isNotEmpty;

              if (hasData) {
                final isSaved = _savedCustomers.any((c) =>
                  (name.isNotEmpty && c.name.toLowerCase() == name.toLowerCase()) ||
                  (phone.isNotEmpty && (c.phone ?? '') == phone));

                if (isSaved) {
                  // saved customer → subtle clear-customer button
                  return Tooltip(
                    message: 'Clear customer',
                    child: GestureDetector(
                      onTap: () {
                        _customerNameCtrl.clear();
                        _customerPhoneCtrl.clear();
                        cart.customerName = '';
                        cart.customerPhone = '';
                        setState(() {});
                      },
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          border: Border.all(color: AppColors.border),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.person_remove_outlined, color: AppColors.textMuted, size: 18),
                      ),
                    ),
                  );
                } else {
                  // new customer → dark add-person button that saves directly
                  return GestureDetector(
                    onTap: () async {
                      if (name.isEmpty) return;
                      await LocalDbService.upsertCustomerByPhone(
                        name: name,
                        phone: phone.isEmpty ? null : phone,
                      );
                      cart.customerName = name;
                      cart.customerPhone = phone;
                      await _loadSavedCustomers();
                      if (ConnectivityService.instance.isOnline) {
                        ConnectivityService.instance.syncNow();
                      }
                      if (mounted) _showToast('Customer saved!');
                    },
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.person_add_rounded, color: Colors.white, size: 18),
                    ),
                  );
                }
              }

              return Focus(
                focusNode: _addCustomerFocus,
                child: GestureDetector(
                  onTap: () => _showAddCustomerDialog(cart),
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.person_add_rounded, color: Colors.white, size: 18),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _customerAutocomplete({
    required TextEditingController controller,
    required FocusNode focusNode,
    required IconData icon,
    required String hint,
    required bool Function(Customer, String) filterFn,
    required String Function(Customer) displayFn,
    required ValueChanged<String> onChanged,
    required ValueChanged<Customer> onSelected,
    required void Function(List<Customer>) onOptionsChanged,
    required List<Customer> currentOptions,
    TextInputType? keyboardType,
    VoidCallback? onFieldSubmitted,
    TextInputAction? textInputAction,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return RawAutocomplete<Customer>(
      textEditingController: controller,
      focusNode: focusNode,
      optionsBuilder: (v) {
        if (v.text.trim().isEmpty) { onOptionsChanged([]); return const []; }
        final opts = _savedCustomers.where((c) => filterFn(c, v.text)).take(6).toList();
        onOptionsChanged(opts);
        return opts;
      },
      displayStringForOption: displayFn,
      onSelected: onSelected,
      fieldViewBuilder: (context, textCtrl, fn, onSubmit) {
        return Container(
          height: 42,
          decoration: BoxDecoration(
            color: AppColors.surfaceVariant.withValues(alpha: 0.5),
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(width: 10),
              Icon(icon, size: 15, color: AppColors.textMuted),
              const SizedBox(width: 7),
              Expanded(
                child: TextField(
                  controller: textCtrl,
                  focusNode: fn,
                  onChanged: onChanged,
                  textInputAction: textInputAction ?? TextInputAction.done,
                  onSubmitted: (_) {
                    if (currentOptions.isNotEmpty) {
                      final first = currentOptions.first;
                      _acSkipRefocus = true;
                      onOptionsChanged([]);
                      fn.unfocus();
                      onSelected(first);
                    } else {
                      onSubmit();
                      onFieldSubmitted?.call();
                    }
                  },
                  keyboardType: keyboardType,
                  inputFormatters: inputFormatters,
                  style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w500,
                      color: AppColors.textDark),
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
          ),
        );
      },
      optionsViewBuilder: (context, onSel, options) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200, maxWidth: 280),
            child: ListView.builder(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              itemCount: options.length,
              itemBuilder: (_, i) {
                final c = options.elementAt(i);
                final isFirst = i == 0;
                return InkWell(
                  onTap: () => onSel(c),
                  child: Container(
                    color: isFirst ? AppColors.primary.withValues(alpha: 0.07) : null,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(children: [
                      Icon(Icons.person_outline_rounded, size: 14,
                          color: isFirst ? AppColors.primary : AppColors.textMuted),
                      const SizedBox(width: 8),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c.name, style: GoogleFonts.inter(fontSize: 12,
                            fontWeight: isFirst ? FontWeight.w700 : FontWeight.w600,
                            color: isFirst ? AppColors.primary : AppColors.textDark)),
                        if (c.phone != null && c.phone!.isNotEmpty)
                          Text(c.phone!, style: GoogleFonts.inter(fontSize: 11,
                              color: isFirst ? AppColors.primary.withValues(alpha: 0.7) : AppColors.textMuted)),
                      ])),
                    ]),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _customerField({
    required IconData icon,
    required String hint,
    required Function(String) onChanged,
    TextInputType? keyboardType,
  }) {
    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant.withValues(alpha: 0.5),
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: TextField(
        onChanged: onChanged,
        keyboardType: keyboardType,
        style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppColors.textDark),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: GoogleFonts.inter(
              color: AppColors.textMuted.withValues(alpha: 0.5),
              fontSize: 12,
              fontWeight: FontWeight.w300),
          prefixIcon: Icon(icon, color: AppColors.primary, size: 16),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }

  Widget _buildCartTable(CartProvider cart) {
    return Expanded(
      child: ClipRect(child: Column(
        children: [
          // Table header
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 24, vertical: 12),
            color: AppColors.surfaceVariant,
            child: Row(
              children: [
                Expanded(
                    child: Text('DESCRIPTION',
                        style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                            letterSpacing: 1.5))),
                SizedBox(
                    width: 90,
                    child: Text('QTY',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                            letterSpacing: 1.5))),
                SizedBox(
                    width: 90,
                    child: Text('AMOUNT',
                        textAlign: TextAlign.right,
                        style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                            letterSpacing: 1.5))),
                // Empty, but kept: it holds the header in line with the
                // per-row x buttons below. CLEAR BILL further down the panel
                // is the way to wipe a bill.
                const SizedBox(width: 28),
              ],
            ),
          ),
          // Cart items
          Expanded(
            child: (cart.items.isEmpty && !_addingCustomProduct)
                ? Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.receipt_long_outlined, size: 40, color: AppColors.border),
                          const SizedBox(height: 8),
                          Text('No items added', style: GoogleFonts.inter(color: AppColors.textMuted, fontSize: 13)),
                          const SizedBox(height: 14),
                          OutlinedButton.icon(
                            onPressed: () { setState(() { _addingCustomProduct = true; _customQty = 1; _customNameCtrl.clear(); _customPriceCtrl.clear(); }); Future.microtask(() => _customNameFocus.requestFocus()); },
                            icon: const Icon(Icons.add_rounded, size: 15),
                            label: Text('Custom Product', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600)),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              side: const BorderSide(color: AppColors.border),
                              foregroundColor: AppColors.textDark,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ],
                      ),
                    ))
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: cart.items.length + 1,
                    separatorBuilder: (_, i) => i < cart.items.length - 1
                        ? const Divider(height: 1, thickness: 0.5, color: AppColors.border, indent: 8, endIndent: 8)
                        : const SizedBox.shrink(),
                    itemBuilder: (_, i) {
                      if (i == cart.items.length) {
                        return _addingCustomProduct
                            ? _buildInlineCustomRow(cart)
                            : _addCustomProductBtn(cart);
                      }
                      return _CartRow(
                          key: ValueKey(cart.items[i].lineId),
                          item: cart.items[i], cart: cart, currencySymbol: _currencySymbol);
                    },
                  ),
          ),
        ],
      )),
    );
  }

  Widget _addCustomProductBtn(CartProvider cart) {
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: 16, vertical: 12),
      child: OutlinedButton.icon(
        onPressed: () { setState(() { _addingCustomProduct = true; _customQty = 1; _customNameCtrl.clear(); _customPriceCtrl.clear(); }); Future.microtask(() => _customNameFocus.requestFocus()); },
        icon: const Icon(Icons.add, size: 18, color: AppColors.primary),
        label: Text('CUSTOM PRODUCT',
            style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
                letterSpacing: 0.8)),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(double.infinity, 46),
          side: const BorderSide(color: AppColors.border),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  Widget _buildInlineCustomRow(CartProvider cart) {
    void confirm() {
      final name = _customNameCtrl.text.trim();
      final price = double.tryParse(_customPriceCtrl.text) ?? 0;
      if (name.isNotEmpty && price > 0) {
        final product = Product(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          name: name, price: price,
          category: 'Custom', emoji: '📦', sku: 'CUSTOM', stock: 99,
        );
        for (int i = 0; i < _customQty; i++) cart.addProduct(product);
        setState(() => _addingCustomProduct = false);
      }
    }

    final typedPrice = double.tryParse(_customPriceCtrl.text) ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Row(
        children: [
          // Name + a sub-line where a saved row shows its SKU, so the row
          // reads the same as the products above it.
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _customNameCtrl,
                  focusNode: _customNameFocus,
                  maxLines: 1,
                  style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.primary),
                  decoration: InputDecoration.collapsed(
                    hintText: 'Item name',
                    hintStyle: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textMuted),
                  ),
                  onSubmitted: (_) => Future.microtask(() => _customPriceFocus.requestFocus()),
                ),
                const SizedBox(height: 2),
                Text('SKU: CUSTOM',
                    style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w300,
                        color: AppColors.textMuted.withValues(alpha: 0.6), letterSpacing: 0.5)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Qty controls
          Container(
            width: 90,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: AppColors.surfaceVariant,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                GestureDetector(
                  onTap: () { if (_customQty > 1) setState(() => _customQty--); },
                  child: Container(
                    width: 22, height: 22,
                    alignment: Alignment.center,
                    child: Icon(Icons.remove, size: 14,
                        color: _customQty > 1 ? AppColors.primary : AppColors.textMuted.withValues(alpha: 0.3)),
                  ),
                ),
                SizedBox(
                  width: 32,
                  child: Text('$_customQty', textAlign: TextAlign.center,
                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary)),
                ),
                GestureDetector(
                  onTap: () => setState(() => _customQty++),
                  child: Container(
                    width: 22, height: 22,
                    alignment: Alignment.center,
                    child: Icon(Icons.add, size: 14, color: AppColors.primary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Price sits where a saved row shows its amount, with the line total
          // underneath in place of the unit price.
          SizedBox(
            width: 82,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                TextField(
                  controller: _customPriceCtrl,
                  focusNode: _customPriceFocus,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  textAlign: TextAlign.right,
                  style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary),
                  decoration: InputDecoration.collapsed(
                    hintText: '0.00',
                    hintStyle: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textMuted),
                  ),
                  onChanged: (_) => setState(() {}), // keep the total below live
                  // No tick to press: entering the price and moving on adds it.
                  onSubmitted: (_) => confirm(),
                  onTapOutside: (_) => confirm(),
                ),
                Text(
                    typedPrice > 0
                        ? '${fmtMoney(_currencySymbol, typedPrice * _customQty)} total'
                        : 'enter price',
                    style: GoogleFonts.inter(fontSize: 9, color: AppColors.textMuted.withValues(alpha: 0.6), fontWeight: FontWeight.w300)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            // Clearing first makes confirm() a no-op if the blur fires on the
            // way out, so cancelling can never add the item.
            onTap: () {
              _customNameCtrl.clear();
              _customPriceCtrl.clear();
              setState(() => _addingCustomProduct = false);
            },
            child: Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted.withValues(alpha: 0.5)),
          ),
        ],
      ),
    );
  }

  Widget _buildSummary(CartProvider cart) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
        boxShadow: [
          BoxShadow(
              color: Color(0x08000000),
              blurRadius: 20,
              offset: Offset(0, -4)),
        ],
      ),
      child: Column(
        children: [
          // The four summary lines share one gap, so they read as an evenly
          // ruled block; the wider gap is kept for the rule above the total.
          _summaryRow('SUBTOTAL', cart.subtotal),
          const SizedBox(height: 6),
          // Discount row. The whole block (label, %/currency pills, figure and
          // the input that drops below them) lives in _DiscountToggle: the
          // input needs the card's full width, which it can only take if it
          // is laid out under the row rather than inside it.
          _DiscountToggle(
              key: _discountToggleKey,
              cart: cart,
              currencySymbol: _currencySymbol,
              focusNode: _discountFocus,
              fmt: _fmtComma),
          const SizedBox(height: 6),
          if (cart.taxAmount > 0) ...[
            _summaryRow('TAX ($_taxLabel $_taxRateDisplay%)', cart.taxAmount),
            const SizedBox(height: 6),
          ],
          // Round off: type the final amount to take the paise off a bill.
          // Nothing is rounded unless a figure is typed here.
          Row(
            children: [
              SizedBox(
                width: 78,
                child: Text('ROUND OFF',
                    style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textMuted,
                        letterSpacing: 1.5)),
              ),
              const SizedBox(width: 10),
              if (_roundEditing)
                _roundOffBox(cart)
              else
                SizedBox(
                  width: 28,
                  height: 28,
                  child: IconButton(
                    tooltip: 'Set the final amount',
                    onPressed: cart.items.isEmpty
                        ? null
                        : () {
                            setState(() => _roundEditing = true);
                            Future.microtask(() => _roundFocus.requestFocus());
                          },
                    icon: const Icon(Icons.edit_outlined, size: 14),
                    color: AppColors.textMuted,
                    style: IconButton.styleFrom(
                        minimumSize: const Size(24, 24),
                        padding: EdgeInsets.zero),
                  ),
                ),
              const Spacer(),
              // Always signed and always shown, like the discount above it:
              // a figure that appears and disappears made the card jump.
              // A round-off only ever takes money off, so it is never '+'.
              Text(
                  '-${_fmtComma(cart.roundOff.abs())}',
                  style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.success)),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 14),
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('TOTAL PAYABLE',
                      style: GoogleFonts.inter(
                          fontSize: 9,
                          fontWeight: FontWeight.w400,
                          color: AppColors.textMuted,
                          letterSpacing: 1.5)),
                  const SizedBox(height: 2),
                  Text(
                      _fmtComma(cart.total),
                      style: GoogleFonts.manrope(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: AppColors.primary,
                          letterSpacing: -1)),
                ],
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: BorderRadius.circular(100),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text('${cart.itemCount} ITEMS',
                    style: GoogleFonts.inter(
                        fontSize: 9, fontWeight: FontWeight.w700,
                        color: AppColors.textMuted, letterSpacing: 1.0)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, double amount) {
    return Row(
      children: [
        Text(label,
            style: GoogleFonts.inter(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: AppColors.textMuted,
                letterSpacing: 1.5)),
        const Spacer(),
        Text(_fmtComma(amount),
            style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark)),
      ],
    );
  }

  /// The ROUND OFF entry box: the final amount to charge, e.g. 1040 on a
  /// 1047.28 bill. Refuses anything above the exact total or at or below
  /// zero — it only ever brings a bill down.
  Widget _roundOffBox(CartProvider cart) {
    final exact = cart.rawTotal;
    // The cart drops a typed figure once items or the discount change;
    // clear the box to match, unless the cursor is in it right now.
    if (cart.roundedTo == null &&
        _roundCtrl.text.isNotEmpty &&
        !_roundFocus.hasFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            context.read<CartProvider>().roundedTo == null &&
            !_roundFocus.hasFocus) {
          _roundCtrl.clear();
          setState(() => _roundEditing = false);
        }
      });
    }
    final text = _roundCtrl.text.trim();
    final typed = double.tryParse(text);
    final bad =
        text.isNotEmpty && (typed == null || typed <= 0 || typed > exact);
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: c, width: w),
        );
    return SizedBox(
      width: 70,
      height: 28,
      child: TextField(
        controller: _roundCtrl,
        focusNode: _roundFocus,
        enabled: cart.items.isNotEmpty,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
        ],
        textAlign: TextAlign.right,
        style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textDark),
        onChanged: (v) {
          final x = double.tryParse(v.trim());
          cart.setRoundedTotal(x != null && x > 0 && x <= exact ? x : null);
        },
        onSubmitted: (_) => _searchFocus.requestFocus(),
        decoration: InputDecoration(
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          filled: true,
          fillColor: AppColors.surfaceVariant,
          hintText: 'final',
          hintStyle: GoogleFonts.inter(
              fontSize: 11.5,
              color: AppColors.textMuted.withValues(alpha: 0.6)),
          // Flat until you use it: a border at rest made the totals card
          // look busy next to the discount control.
          border: border(Colors.transparent),
          enabledBorder: border(
              bad ? const Color(0xFFE5484D) : Colors.transparent),
          focusedBorder:
              border(bad ? const Color(0xFFE5484D) : AppColors.border),
        ),
      ),
    );
  }

  Widget _buildPaymentMethods(CartProvider cart) {
    const methods = [
      (PaymentMethod.cash, 'Cash'),
      (PaymentMethod.card, 'Card'),
      (PaymentMethod.upi, 'UPI/QR'),
      (PaymentMethod.hybrid, 'Hybrid'),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('PAYMENT METHOD',
              style: GoogleFonts.inter(
                  fontSize: 9,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textMuted,
                  letterSpacing: 1.5)),
          const SizedBox(height: 10),
          Row(
            spacing: 8,
            children: methods.map((m) {
              final selected = cart.paymentMethod == m.$1;
              return Expanded(child: GestureDetector(
                onTap: () {
                  // A split belongs to the bill it was typed for: dropping
                  // hybrid (or re-picking it) must not leave stale amounts.
                  if (m.$1 != PaymentMethod.hybrid) {
                    _hybridCashCtrl.clear();
                    _hybridUpiCtrl.clear();
                  }
                  cart.setPaymentMethod(m.$1);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 6, vertical: 7),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.accentBlue.withValues(alpha: 0.05)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(100),
                    border: Border.all(
                        color: selected
                            ? AppColors.accentBlue
                            : AppColors.border,
                        width: selected ? 2 : 1),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.accentBlue
                              : Colors.transparent,
                          border: Border.all(
                              color: selected
                                  ? AppColors.accentBlue
                                  : AppColors.border,
                              width: 1.5),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Flexible(child: Text(m.$2.toUpperCase(),
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                              fontSize: 10,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              letterSpacing: 0.5,
                              color: selected
                                  ? AppColors.accentBlue
                                  : AppColors.textMuted))),
                    ],
                  ),
                ),
              ));
            }).toList(),
          ),
          if (cart.paymentMethod == PaymentMethod.hybrid)
            _buildHybridSplit(cart),
        ],
      ),
    );
  }

  /// One box showing where the period's money actually sits: notes in the
  /// drawer vs money that landed in the bank (card, UPI, and the UPI half of
  /// hybrid bills). Refunds are already netted off because their totals are
  /// negative.
  Widget _buildCashBankCard(List<TransactionRecord> txList) {
    double cash = 0, bank = 0;
    for (final t in txList) {
      final split = _cashBankSplit(t);
      cash += split.$1;
      bank += split.$2;
    }
    final total = cash + bank;
    final sales = txList.fold<double>(0, (s, t) => s + t.total);
    final unallocated = sales - total;
    final cashPct = total.abs() < 0.01 ? 0.0 : (cash / total).clamp(0.0, 1.0);

    Widget half(String label, double amount, IconData icon, Color color,
        String sub) {
      return Expanded(
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 19, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label.toUpperCase(),
                    style: GoogleFonts.inter(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.4,
                        color: AppColors.textMuted)),
                const SizedBox(height: 3),
                Text(fmtMoney(_currencySymbol, amount),
                    style: GoogleFonts.manrope(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark)),
                Text(sub,
                    style: GoogleFonts.inter(
                        fontSize: 10, color: AppColors.textMuted)),
              ],
            ),
          ),
        ]),
      );
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(children: [
        Row(children: [
          half('Cash in hand', cash, Icons.payments_outlined,
              const Color(0xFF16A34A), 'notes in the drawer'),
          Container(
              width: 1,
              height: 44,
              color: AppColors.border,
              margin: const EdgeInsets.symmetric(horizontal: 16)),
          half('Bank / digital', bank, Icons.account_balance_outlined,
              const Color(0xFF2563EB), 'card, UPI and hybrid'),
        ]),
        if (unallocated.abs() >= 0.01)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(children: [
              const Icon(Icons.info_outline,
                  size: 13, color: Color(0xFFD97706)),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                    '${fmtMoney(_currencySymbol, unallocated)} not attributed '
                    '(unpaid dues or hybrid bills closed without a split)',
                    style: GoogleFonts.inter(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFD97706))),
              ),
            ]),
          ),
        const SizedBox(height: 14),
        // Proportion bar: green = cash, blue = bank.
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: 7,
            child: Row(children: [
              Expanded(
                  flex: (cashPct * 1000).round().clamp(0, 1000),
                  child: Container(color: const Color(0xFF16A34A))),
              Expanded(
                  flex: ((1 - cashPct) * 1000).round().clamp(0, 1000),
                  child: Container(color: const Color(0xFF2563EB))),
            ]),
          ),
        ),
      ]),
    );
  }

  /// Parses an amount typed at the counter: cashiers type "1,500" and
  /// sometimes paste the currency symbol, both of which double.tryParse
  /// rejects (silently becoming 0 and mis-recording the split).
  static double parseAmount(String raw) {
    final cleaned =
        raw.replaceAll(RegExp(r'[^0-9.\-]'), '');
    return double.tryParse(cleaned) ?? 0;
  }

  /// Splits a bill's total into cash-in-drawer vs money-in-bank.
  /// Handles hybrid bills stored as "Cash 500.00 + UPI 1500.00", card/UPI
  /// sales, and refunds (which take money back out of the drawer).
  (double cash, double bank) _cashBankSplit(TransactionRecord t) {
    final m = t.paymentMethod.toLowerCase();

    // Hybrid split: read the two amounts actually recorded on the bill.
    if (m.contains(' + ') ||
        m.contains('paid ') ||
        m.startsWith('cash ') ||
        m.startsWith('upi ')) {
      double part(String key) {
        final match = RegExp('$key\\s+([0-9]+\\.?[0-9]*)').firstMatch(m);
        return match == null ? 0 : (double.tryParse(match.group(1)!) ?? 0);
      }

      return (part('cash'), part('upi') + part('card'));
    }
    // Part-paid (udhaar) bills: only what was actually collected counts.
    final paidMatch = RegExp(r'paid\s+([0-9]+\.?[0-9]*)').firstMatch(m);
    final received = paidMatch != null
        ? (double.tryParse(paidMatch.group(1)!) ?? t.total)
        : t.total;

    if (m.startsWith('card') || m.startsWith('upi') ||
        m.startsWith('exchange-card') || m.startsWith('exchange-upi')) {
      return (0, received);
    }
    // An unsplit hybrid bill is genuinely unknown: counting it as cash
    // invents notes that aren't in the drawer, so leave it out of both
    // buckets (the "unallocated" line on the card explains the gap).
    if (m == 'hybrid' || m.startsWith('hybrid ')) return (0, 0);
    // Cash sales, cash top-ups, and refunds (negative totals) hit the drawer.
    return (received, 0);
  }

  /// Human label for a stored payment method, expanding a hybrid split
  /// ("hybrid:cash=500.00,upi=1500.00") into "Cash Rs.500 + UPI Rs.1,500".
  String payLabelFor(String method) {
    final m = method.toLowerCase();
    // Hybrid bills store their split as "Cash 500.00 + UPI 1500.00":
    // already readable, just add the currency symbol for on-screen display.
    if (m.contains(' + ') || m.startsWith('cash ') || m.startsWith('upi ')) {
      return method.replaceAllMapped(
          RegExp(r'([0-9]+\.?[0-9]*)'),
          (mt) => fmtMoney(
              _currencySymbol, double.tryParse(mt.group(1)!) ?? 0));
    }
    return {
          'cash': 'Cash',
          'card': 'Card',
          'upi': 'UPI/QR',
          'hybrid': 'Hybrid',
        }[m] ??
        method;
  }

  /// Payment string stored on the bill. For a hybrid bill this encodes the
  /// split ("hybrid:cash=500.00,upi=1500.00") so the cash drawer and UPI
  /// takings can be reconciled; every other method is unchanged (null).
  String? _hybridPaymentLabel(CartProvider cart) {
    if (cart.paymentMethod != PaymentMethod.hybrid) return null;
    final cash = parseAmount(_hybridCashCtrl.text);
    final upi = parseAmount(_hybridUpiCtrl.text);
    if (cash <= 0 && upi <= 0) return null; // nothing entered: plain 'hybrid'
    // Printed receipts render this string directly (uppercased), so keep it
    // readable — "Cash 500.00 + UPI 1500.00" prints correctly everywhere,
    // including on the thermal printer's ASCII-only character set.
    final bits = <String>[
      if (cash > 0) 'Cash ${cash.toStringAsFixed(2)}',
      if (upi > 0) 'UPI ${upi.toStringAsFixed(2)}',
    ];
    return bits.join(' + ');
  }

  /// Cash + UPI split shown under the payment row when Hybrid is picked.
  /// Typing one side fills the other so the two always add up to the bill.
  Widget _buildHybridSplit(CartProvider cart) {
    final total = cart.total;
    final cash = parseAmount(_hybridCashCtrl.text);
    final upi = parseAmount(_hybridUpiCtrl.text);
    final diff = total - (cash + upi);

    Widget field(String label, TextEditingController ctrl, FocusNode focus,
        IconData icon, void Function(String) onChanged) {
      return Expanded(
        child: TextField(
          controller: ctrl,
          focusNode: focus,
          onChanged: onChanged,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            labelText: label,
            labelStyle: GoogleFonts.inter(fontSize: 11),
            prefixIcon: Icon(icon, size: 15),
            prefixText: _currencySymbol,
            isDense: true,
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(children: [
        Row(children: [
          field('Cash', _hybridCashCtrl, _hybridCashFocus,
              Icons.payments_outlined, (v) {
            // clamp(0, total) throws when total is negative, so bound it
            // manually and keep the remainder sane.
            final rest = total - parseAmount(v);
            _hybridUpiCtrl.text = rest <= 0 ? '' : rest.toStringAsFixed(2);
            setState(() {});
          }),
          const SizedBox(width: 8),
          field('UPI', _hybridUpiCtrl, _hybridUpiFocus, Icons.qr_code_2, (v) {
            final rest = total - parseAmount(v);
            _hybridCashCtrl.text = rest <= 0 ? '' : rest.toStringAsFixed(2);
            setState(() {});
          }),
        ]),
        if (diff.abs() >= 0.01)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              Icon(Icons.info_outline,
                  size: 13,
                  color: diff > 0 ? const Color(0xFFD97706) : Colors.red),
              const SizedBox(width: 5),
              Text(
                  diff > 0
                      ? '${fmtMoney(_currencySymbol, diff)} still unallocated'
                      : '${fmtMoney(_currencySymbol, -diff)} over the bill total',
                  style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color:
                          diff > 0 ? const Color(0xFFD97706) : Colors.red)),
            ]),
          ),
      ]),
    );
  }

  Widget _buildActionButtons(BuildContext context, CartProvider cart) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: cart.items.isEmpty
                      ? null
                      : () => _confirmClear(context, cart),
                  icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                  label: Text('CLEAR BILL',
                      style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5)),
                  style: OutlinedButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(vertical: 13),
                    side: const BorderSide(color: AppColors.border),
                    foregroundColor: AppColors.textDark,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: (cart.items.isEmpty || _isPrinting) ? null : () => _showPrintBillDialog(cart),
                  icon: const Icon(Icons.print_outlined, size: 16),
                  label: Text('PRINT BILL',
                      style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5)),
                  style: ElevatedButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(vertical: 13),
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    disabledBackgroundColor: AppColors.border,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 60,
            child: ElevatedButton.icon(
              onPressed: cart.items.isEmpty
                  ? null
                  : () => _closeBill(context, cart),
              icon: const Icon(Icons.check_circle_outline_rounded,
                  size: 22),
              label: Text('Paid - Close Bill',
                  style: GoogleFonts.manrope(
                      fontSize: 15, fontWeight: FontWeight.w700)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                disabledBackgroundColor: AppColors.border,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Bottom Bar ───────────────────────────────────────────────────────────────

  Widget _buildBottomBar() {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          _bottomBarBtn(Icons.keyboard_outlined, 'SHORTCUTS',
              onPressed: _showShortcutsDialog),
          const SizedBox(width: 4),
          _bottomBarBtn(Icons.inventory_2_outlined, 'INVENTORY',
              onPressed: () =>
                  setState(() => _selectedTab = 2)),
          const SizedBox(width: 4),
          _bottomBarBtn(Icons.receipt_outlined, 'LAST RECEIPT'),
          const Spacer(),
          // The number this bill will actually be given, beside the
          // salesperson it will be credited to — the two facts about the
          // bill in hand, read together.
          if (_nextInvoicePreview.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.receipt_long_outlined,
                      size: 13,
                      color: AppColors.textMuted.withValues(alpha: 0.9)),
                  const SizedBox(width: 5),
                  Text.rich(
                    TextSpan(children: [
                      const TextSpan(text: 'Invoice : '),
                      TextSpan(
                          text: _nextInvoicePreview,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
                    style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.w400,
                        color: AppColors.textMuted.withValues(alpha: 0.95),
                        letterSpacing: 0.5),
                  ),
                ],
              ),
            ),
          Text('SESSION: ${TimeOfDay.now().format(context)}  •',
              style: GoogleFonts.inter(
                  fontSize: 10,
                  fontWeight: FontWeight.w300,
                  color: AppColors.textMuted.withValues(alpha: 0.7),
                  letterSpacing: 0.5)),
          // Last on the bar, where the account name used to sit: who is
          // selling says more about the till than who is logged in, and the
          // name is shown once here rather than twice.
          _salespersonPicker(),
        ],
      ),
    );
  }


  /// Every keyboard shortcut the billing screen listens for, in one list.
  /// The button in the status bar used to do nothing at all.
  void _showShortcutsDialog() {
    // Keep this in step with _handleHardwareKey: it is the only place a
    // shopkeeper can discover these.
    const rows = <(String, String)>[
      ('⌘ N', 'Customer name'),
      ('⌘ D', 'Discount'),
      ('⌘ =', 'Custom product'),
      ('⌘ P', 'Next payment method'),
      ('⌘ B', 'Print bill'),
      ('⌘ C', 'Paid — close bill'),
      ('⌥ X', 'Print, then close the bill'),
      ('⇧ +', 'Custom product'),
      ('Enter', 'Scanned barcode adds to the cart'),
    ];
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: SizedBox(
          width: 420,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(9)),
                    child: const Icon(Icons.keyboard_outlined,
                        size: 18, color: AppColors.primary),
                  ),
                  const SizedBox(width: 12),
                  Text('Keyboard shortcuts',
                      style: GoogleFonts.manrope(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textDark)),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => Navigator.pop(ctx),
                    child: const Icon(Icons.close_rounded,
                        size: 18, color: AppColors.textMuted),
                  ),
                ]),
                const SizedBox(height: 6),
                Text('On the Billing screen, when no dialog is open.',
                    style: GoogleFonts.inter(
                        fontSize: 12, color: AppColors.textMuted)),
                const SizedBox(height: 16),
                for (final (keys, what) in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      Container(
                        constraints: const BoxConstraints(minWidth: 58),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(keys,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textDark)),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(what,
                            style: GoogleFonts.inter(
                                fontSize: 13, color: AppColors.textDark)),
                      ),
                    ]),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottomBarBtn(IconData icon, String label,
      {VoidCallback? onPressed}) {
    return TextButton.icon(
      onPressed: onPressed ?? () {},
      icon: Icon(icon, size: 14, color: AppColors.textMuted),
      label: Text(label,
          style: GoogleFonts.inter(
              fontSize: 10,
              fontWeight: FontWeight.w500,
              color: AppColors.textMuted,
              letterSpacing: 0.8)),
      style: TextButton.styleFrom(
        padding:
            const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        minimumSize: Size.zero,
      ),
    );
  }

  String _sessionUserLabel() {
    final email = SupabaseService.currentUser?.email ?? '';
    final local = email.split('@').first;
    final parts = local.split(RegExp(r'[._\-]'));
    if (parts.length >= 2) {
      return '${parts[0].toUpperCase()} ${parts[1][0].toUpperCase()}.';
    }
    return local.toUpperCase();
  }

  // ── Top bar helper ───────────────────────────────────────────────────────────

  Widget _topBarIconBtn(IconData icon, String tooltip, VoidCallback onTap) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 18, color: AppColors.textMuted),
        ),
      ),
    );
  }

  // ── Profile menu ─────────────────────────────────────────────────────────────

  Widget _buildProfileMenu() {
    final user = SupabaseService.currentUser;
    final email = user?.email ?? 'user@example.com';
    final initials = email.isNotEmpty ? email[0].toUpperCase() : 'U';

    return PopupMenuButton<String>(
      offset: const Offset(0, 44),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 4,
      color: Colors.white,
      onSelected: (value) {
        if (value == 'logout') _confirmLogout(context);
        if (value == 'profile') {
          _openSettings();
          setState(() => _settingsPage = 'Profile');
        }
        if (value == 'support') {
          Clipboard.setData(ClipboardData(text: _supportPhone));
          _showToast('Support number $_supportPhone copied');
        }
      },
      itemBuilder: (_) => [
        // Header — non-interactive user info
        PopupMenuItem<String>(
          enabled: false,
          padding: EdgeInsets.zero,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _logoPath.isNotEmpty && File(_logoPath).existsSync()
                      ? Image.file(File(_logoPath),
                          width: 36, height: 36, fit: BoxFit.cover)
                      : Center(
                          child: Text(initials,
                              style: GoogleFonts.manrope(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white)),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          _storeName.trim().isEmpty
                              ? 'My Account'
                              : _storeName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textDark)),
                      Text(email,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w300,
                              color: AppColors.textMuted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem<String>(
          value: 'profile',
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              const Icon(Icons.person_outline_rounded,
                  size: 16, color: AppColors.textMuted),
              const SizedBox(width: 10),
              Text('Profile',
                  style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textDark)),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'support',
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              const Icon(Icons.support_agent_rounded,
                  size: 16, color: AppColors.textMuted),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Customer Support',
                      style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textDark)),
                  Text(_supportPhone,
                      style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textMuted)),
                ],
              ),
            ],
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem<String>(
          value: 'logout',
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              const Icon(Icons.logout_rounded,
                  size: 16, color: AppColors.error),
              const SizedBox(width: 10),
              Text('Logout',
                  style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppColors.error)),
            ],
          ),
        ),
      ],
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: AppColors.primary,
          shape: BoxShape.circle,
        ),
        clipBehavior: Clip.antiAlias,
        child: _logoPath.isNotEmpty && File(_logoPath).existsSync()
            ? Image.file(File(_logoPath),
                width: 36, height: 36, fit: BoxFit.cover)
            : Center(
                child: Text(initials,
                    style: GoogleFonts.manrope(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.white)),
              ),
      ),
    );
  }

  Future<String> _uploadLogoToCloud(String localPath) async {
    try {
      final client = Supabase.instance.client;
      final userId = client.auth.currentUser?.id;
      if (userId == null) return '';
      final bytes = await File(localPath).readAsBytes();
      final ext = localPath.split('.').last.toLowerCase();
      await client.storage.from('logos').uploadBinary(
        '$userId.$ext', bytes,
        fileOptions: const FileOptions(upsert: true),
      );
      final url = client.storage.from('logos').getPublicUrl('$userId.$ext');
      // Persist URL in auth user metadata so it syncs across devices
      await client.auth.updateUser(UserAttributes(data: {'logo_url': url}));
      return url;
    } catch (e) {
      debugPrint('Logo upload failed: $e');
      return '';
    }
  }

  void _showProfileDialog(String email) {
    _editStoreName    = _storeName;
    _editOwnerName    = _ownerName;
    _editNationality  = _nationality;
    _editCity         = _city;
    _editPincode      = _pincode;
    _editStateName    = _stateName;
    _pBizCtrl.text   = _storeName;   _pOwnerCtrl.text = _ownerName;
    _pPhoneCtrl.text = _storePhone;  _pEmailCtrl.text = _storeEmail;
    _pAddrCtrl.text  = _storeAddress; _pCityCtrl.text = _city;
    _pPinCtrl.text   = _pincode;     _pGstinCtrl.text = _storeGstin;
    _editStoreAddress = _storeAddress;
    _editStorePhone   = _storePhone;
    _editStoreEmail   = _storeEmail;
    _editStoreGstin   = _storeGstin;
    _editStoreUpiId   = _storeUpiId;
    _editBranchNumber = _branchNumber;
    _editLogoPath     = _logoPath;
    _editLogoUrl      = _logoUrl;

    String dialogLogoPath = _logoPath;
    String dialogLogoUrl  = _logoUrl;
    bool isSaving = false;

    final initials = _storeName.trim().split(RegExp(r'\s+')).take(2)
        .map((w) => w.isNotEmpty ? w[0].toUpperCase() : '').join();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => Dialog(
          backgroundColor: const Color(0xFFF2F2F7),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── Header ──
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                  color: AppColors.primary,
                  child: Row(
                    children: [
                      // Tappable logo
                      GestureDetector(
                        onTap: () async {
                          final r = await FilePicker.platform.pickFiles(type: FileType.image);
                          if (r?.files.single.path != null) {
                            final copied = await LocalDbService.copyImageToAppDir(r!.files.single.path!);
                            setDlg(() {
                              dialogLogoPath = copied;
                              _editLogoPath  = copied;
                            });
                          }
                        },
                        child: Stack(
                          children: [
                            Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.12),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.25), width: 1.5),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: dialogLogoPath.isNotEmpty
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(11),
                                      child: Image.file(File(dialogLogoPath),
                                          width: 56, height: 56, fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => _logoFallback(initials)),
                                    )
                                  : dialogLogoUrl.isNotEmpty
                                      ? ClipRRect(
                                          borderRadius: BorderRadius.circular(11),
                                          child: Image.network(dialogLogoUrl,
                                              width: 56, height: 56, fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) => _logoFallback(initials)),
                                        )
                                      : _logoFallback(initials),
                            ),
                            // Camera overlay
                            Positioned(
                              right: 0, bottom: 0,
                              child: Container(
                                width: 20, height: 20,
                                decoration: BoxDecoration(
                                  color: AppColors.accent,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: AppColors.primary, width: 1.5),
                                ),
                                child: const Icon(Icons.camera_alt_rounded,
                                    size: 11, color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_editStoreName.isNotEmpty ? _editStoreName : _storeName,
                                style: GoogleFonts.manrope(
                                    fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
                            const SizedBox(height: 2),
                            Text(email,
                                style: GoogleFonts.inter(
                                    fontSize: 11.5, color: Colors.white.withValues(alpha: 0.6))),
                            const SizedBox(height: 4),
                            GestureDetector(
                              onTap: () async {
                                final r = await FilePicker.platform.pickFiles(type: FileType.image);
                                if (r?.files.single.path != null) {
                                  final copied = await LocalDbService.copyImageToAppDir(r!.files.single.path!);
                                  setDlg(() {
                                    dialogLogoPath = copied;
                                    _editLogoPath  = copied;
                                  });
                                }
                              },
                              child: Text(
                                dialogLogoPath.isNotEmpty || dialogLogoUrl.isNotEmpty
                                    ? 'Change logo' : 'Upload logo',
                                style: GoogleFonts.inter(
                                    fontSize: 11, fontWeight: FontWeight.w500,
                                    color: AppColors.accent,
                                    decoration: TextDecoration.underline,
                                    decorationColor: AppColors.accent),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (dialogLogoPath.isNotEmpty)
                        GestureDetector(
                          onTap: () => setDlg(() {
                            dialogLogoPath = '';
                            dialogLogoUrl  = '';
                            _editLogoPath  = '';
                            _editLogoUrl   = '';
                          }),
                          child: Icon(Icons.close_rounded,
                              size: 16, color: Colors.white.withValues(alpha: 0.5)),
                        ),
                    ],
                  ),
                ),

                // ── Scrollable fields ──
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _settingsSectionHeader('BUSINESS DETAILS'),
                        _settingsCard([
                          _settingsTextField('Business Name', _editStoreName,
                              (v) => _editStoreName = v),
                          _settingsDivider(),
                          _settingsTextField('Address', _editStoreAddress,
                              (v) => _editStoreAddress = v, maxLines: 2),
                        ]),
                        const SizedBox(height: 20),
                        _settingsSectionHeader('CONTACT INFO'),
                        _settingsCard([
                          _settingsTextField('Phone Number', _editStorePhone,
                              (v) => _editStorePhone = v,
                              keyboardType: TextInputType.phone),
                          _settingsDivider(),
                          _settingsTextField('Business Email', _editStoreEmail,
                              (v) => _editStoreEmail = v,
                              keyboardType: TextInputType.emailAddress),
                        ]),
                        const SizedBox(height: 20),
                        _settingsSectionHeader('TAX & PAYMENTS'),
                        _settingsCard([
                          _settingsTextField('GSTIN', _editStoreGstin,
                              (v) => _editStoreGstin = v),
                          _settingsDivider(),
                          _settingsTextField('UPI ID', _editStoreUpiId,
                              (v) => _editStoreUpiId = v),
                          _settingsDivider(),
                          _settingsTextField('Branch Number', _editBranchNumber,
                              (v) => setState(() => _editBranchNumber = v),
                              hint: 'e.g. 01'),
                        ]),
                        const SizedBox(height: 20),
                        _settingsSectionHeader('BILLCAT ACCOUNT'),
                        _settingsCard([
                          Builder(builder: (_) {
                            final rawUid = Supabase.instance.client.auth.currentUser?.id ?? '';
                            final shortId = rawUid.isEmpty ? '—' : rawUid.replaceAll('-', '').substring(0, rawUid.length >= 6 ? 6 : rawUid.length).toUpperCase();
                            return Container(
                              constraints: const BoxConstraints(minHeight: 46),
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: Row(
                                children: [
                                  Text('BillCat ID',
                                      style: GoogleFonts.inter(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w500,
                                          color: const Color(0xFF1C1C1E))),
                                  const Spacer(),
                                  GestureDetector(
                                    onTap: () {
                                      Clipboard.setData(ClipboardData(text: shortId));
                                      _showToast('BillCat ID copied!');
                                    },
                                    child: Row(
                                      children: [
                                        Text(shortId,
                                            style: GoogleFonts.inter(
                                                fontSize: 13,
                                                color: const Color(0xFF8E8E93),
                                                fontFeatures: [const FontFeature.tabularFigures()])),
                                        const SizedBox(width: 6),
                                        const Icon(Icons.copy_rounded, size: 14, color: Color(0xFF8E8E93)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ]),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),

                // ── Footer ──
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  decoration: const BoxDecoration(
                    color: Color(0xFFF2F2F7),
                    border: Border(top: BorderSide(color: Color(0xFFD8D8DC), width: 0.5)),
                  ),
                  child: Row(
                    children: [
                      TextButton.icon(
                        onPressed: isSaving ? null : () {
                          Navigator.pop(ctx);
                          _confirmLogout(context);
                        },
                        icon: const Icon(Icons.logout_rounded, size: 14, color: AppColors.error),
                        label: Text('Logout',
                            style: GoogleFonts.inter(
                                fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.error)),
                        style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8)),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: isSaving ? null : () => Navigator.pop(ctx),
                        style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            foregroundColor: AppColors.textMuted),
                        child: Text('Cancel',
                            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500)),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: isSaving ? null : () async {
                          setDlg(() => isSaving = true);
                          // Upload logo to cloud if a new local file was picked
                          if (_editLogoPath.isNotEmpty) {
                            final url = await _uploadLogoToCloud(_editLogoPath);
                            if (url.isNotEmpty) _editLogoUrl = url;
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                          setState(() {
                            _storeName    = _editStoreName.trim().isEmpty ? 'BillCat Store' : _editStoreName.trim();
                            _storeAddress = _editStoreAddress.trim();
                            _storePhone   = _editStorePhone.trim();
                            _storeEmail   = _editStoreEmail.trim();
                            _storeGstin   = _editStoreGstin.trim();
                            _storeUpiId   = _editStoreUpiId.trim();
                            _branchNumber = _editBranchNumber.trim().isEmpty ? '01' : _editBranchNumber.trim();
                            _logoPath     = _editLogoPath;
                            _logoUrl      = _editLogoUrl;
                          });
                          _persistSettings();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        child: isSaving
                            ? const SizedBox(width: 16, height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : Text('Save Changes',
                                style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _logoFallback(String initials) => Center(
        child: Text(initials.isNotEmpty ? initials : 'B',
            style: GoogleFonts.manrope(
                fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white)),
      );

  // ── Settings panel (Apple-style) ─────────────────────────────────────────────

  void _openSettings() {
    setState(() {
      _editStoreName = _storeName;
      _editStoreAddress = _storeAddress;
      _editStorePhone = _storePhone;
      _editStoreEmail = _storeEmail;
      _editStoreGstin = _storeGstin;
      _editReceiptFooter = _receiptFooter;
      _editTaxLabel = _taxLabel;
      _editTaxRate = _taxRateDisplay;
      _editCurrencyCode = _currencyCode;
      _editCurrencySymbol = _currencySymbol;
      _editDialCode = _dialCode;
      _editPaperSize = _paperSize;
      _editAutoPrint = _autoPrint;
      _editInvoiceLayout = _invoiceLayout;
      _editPrintOrientation = _printOrientation;
      // Tab must match the paper size, else the Paper Size dropdown's value
      // (e.g. "3 inch") won't be among its items and DropdownButton asserts.
      _editPrinterTab = ['A4', 'A5'].contains(_paperSize) ? 'Regular' : 'Thermal';
      _editStoreTerms = _storeTerms;
      _editLogoPath = _logoPath;
      _editLogoUrl  = _logoUrl;
      _editStoreUpiId = _storeUpiId;
      _editBranchNumber = _branchNumber;
      _settingsPage = 'General';
      _showSettings = true;
    });
  }

  void _saveSettings() {
    setState(() {
      _storeName = _editStoreName.trim().isEmpty ? 'BillCat Store' : _editStoreName.trim();
      _ownerName   = _editOwnerName.trim();
      _nationality = _editNationality.trim();
      _city        = _editCity.trim();
      _pincode     = _editPincode.trim();
      _stateName   = _editStateName.trim();
      _storeAddress = _editStoreAddress.trim();
      _storePhone = _editStorePhone.trim();
      _storeEmail = _editStoreEmail.trim();
      _storeGstin = _editStoreGstin.trim();
      _receiptFooter = _editReceiptFooter.trim();
      _taxLabel = _editTaxLabel.trim().isEmpty ? 'GST' : _editTaxLabel.trim();
      _taxRateDisplay = _editTaxRate.trim().isEmpty ? '0' : _editTaxRate.trim();
      _syncTaxRate();
      _currencyCode = _editCurrencyCode;
      _currencySymbol = _editCurrencySymbol;
      _dialCode = _editDialCode;
      _paperSize = _editPaperSize;
      _autoPrint = _editAutoPrint;
      _invoiceLayout = _editInvoiceLayout;
      _printOrientation = _editPrintOrientation;
      _storeTerms = _editStoreTerms;
      _logoPath = _editLogoPath;
      _logoUrl  = _editLogoUrl;
      _storeUpiId = _editStoreUpiId.trim();
      _branchNumber = _editBranchNumber.trim().isEmpty ? '01' : _editBranchNumber.trim();
      _waPhoneNumberId = _editWaPhoneNumberId.trim();
      _waAccessToken = _editWaAccessToken.trim();
      _waGroupLink = _editWaGroupLink.trim();
      _showSettings = false;
    });
    _persistSettings();
  }

  Future<void> _persistSettings() async {
    await LocalDbService.saveSettings({
      'store_name': _storeName,
      'store_address': _storeAddress,
      'store_phone': _storePhone,
      'store_email': _storeEmail,
      'store_gstin': _storeGstin,
      'receipt_footer': _receiptFooter,
      'tax_label': _taxLabel,
      'tax_rate': _taxRateDisplay,
      'tax_enabled': _taxEnabled ? '1' : '0',
      'receipt_autosave': _autoSaveReceipts ? '1' : '0',
      'receipt_save_dir': _receiptSaveDir,
      'currency_code': _currencyCode,
      'currency_symbol': _currencySymbol,
      'dial_code': _dialCode,
      'paper_size': _paperSize,
      'selected_printer': _selectedPrinter,
      'print_orientation': _printOrientation,
      'invoice_layout': _invoiceLayout,
      'store_terms': _storeTerms,
      'logo_path': _logoPath,
      'logo_url':  _logoUrl,
      'auto_print': _autoPrint ? '1' : '0',
      'store_upi_id': _storeUpiId,
      'owner_name': _ownerName,
      'nationality': _nationality,
      'city': _city,
      'pincode': _pincode,
      'state_name': _stateName,
      'print_upi_qr': _printUpiQr ? '1' : '0',
      'upi_ids': dart_convert.jsonEncode(_upiIds),
      'branch_number': _branchNumber,
      'wa_use_api': _waUseApi ? '1' : '0',
      'wa_enabled': _waUseApi ? '1' : '0',
      'wa_phone_number_id': _waPhoneNumberId,
      'wa_access_token': _waAccessToken,
      'wa_group_link': _waGroupLink,
    });
    ConnectivityService.instance.syncNow();
  }

  // Mirrors the Windows v1.27.0 sidebar. Tax and Account are gone: Account
  // is the block above, and the Tax page was dropped there because Windows
  // products carry their own GST rate. This app still bills on one
  // store-wide rate, so that rate is no longer editable here — a deliberate
  // choice, not an oversight.
  static const _settingsNavItems = [
    (icon: Icons.storefront_outlined,         label: 'General'),
    (icon: Icons.print_outlined,              label: 'Printer'),
    (icon: Icons.shield_outlined,             label: 'Security'),
    (icon: Icons.chat_bubble_outline_rounded, label: 'WhatsApp'),
    (icon: Icons.delete_sweep_outlined,       label: 'Data'),
  ];

  /// Words each page answers to in "Find a setting", beyond its own name.
  static const _settingsKeywords = {
    'Profile': 'store name address gstin phone email logo business',
    'General': 'currency rupee region dial code pdf invoice update version',
    'Printer': 'print paper receipt thermal a4 layout upi qr',
    'Security': 'passcode password staff owner lock access',
    'WhatsApp': 'whatsapp e-bill ebill group invite link',
    'Data': 'reset delete clear recycle bin data',
  };

  final _settingsSearchCtrl = TextEditingController();
  // Profile fields own their controllers: rebuilding the page on every
  // keystroke made TextFormField(initialValue:) drop characters.
  final _pBizCtrl = TextEditingController();
  final _pOwnerCtrl = TextEditingController();
  final _pPhoneCtrl = TextEditingController();
  final _pEmailCtrl = TextEditingController();
  final _pAddrCtrl = TextEditingController();
  final _pCityCtrl = TextEditingController();
  final _pPinCtrl = TextEditingController();
  final _pGstinCtrl = TextEditingController();
  String _settingsSearch = '';

  Widget _buildSettingsPanel() {
    return Container(
      key: const ValueKey('settings'),
      color: const Color(0xFFF2F2F7),
      child: Column(
        children: [
          // ── header bar ──
          Container(
            height: 64,
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: Color(0xFFE0E0E0))),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                TextButton.icon(
                  // Saves on the way out: without a Done button this is the
                  // only exit, and it must not discard what was typed.
                  onPressed: _saveSettings,
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 14),
                  label: Text('Back',
                      style: GoogleFonts.inter(
                          fontSize: 14, fontWeight: FontWeight.w500)),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
                const Spacer(),
                Text('Settings',
                    style: GoogleFonts.manrope(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1D1D1F))),
                const Spacer(),
                // No Done button, as on Windows. Back saves, so the two
                // Spacers still need something to balance against.
                const SizedBox(width: 72),
              ],
            ),
          ),
          // ── body: sidebar + content ──
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildSettingsSidebar(),
                Container(width: 1, color: const Color(0xFFD8D8DC)),
                Expanded(child: _buildSettingsContent()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsSidebar() {
    return Container(
      width: 200,
      color: const Color(0xFFF5F5F7),
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Account block, Windows-style: who is signed in, and the way into
          // the Profile page — it has no row of its own in the list.
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
            onTap: () => setState(() => _settingsPage = 'Profile'),
            child: Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _settingsPage == 'Profile'
                  ? AppColors.primary.withValues(alpha: 0.10)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(19),
                ),
                clipBehavior: Clip.antiAlias,
                alignment: Alignment.center,
                child: _logoPath.isNotEmpty && File(_logoPath).existsSync()
                    ? Image.file(File(_logoPath),
                        width: 38, height: 38, fit: BoxFit.cover)
                    : Text(
                        (_storeName.trim().isEmpty
                                ? 'B'
                                : _storeName.trim()[0])
                            .toUpperCase(),
                        style: GoogleFonts.manrope(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Colors.white)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_storeName.trim().isEmpty ? 'BillCat' : _storeName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF1D1D1F))),
                    Text(SupabaseService.currentUser?.email ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                            fontSize: 11, color: const Color(0xFF8E8E93))),
                  ],
                ),
              ),
            ]),
            ),
            ),
          ),
          // Find a setting: filters the pages below by name or keyword.
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SizedBox(
              height: 34,
              child: TextField(
                controller: _settingsSearchCtrl,
                onChanged: (v) => setState(() => _settingsSearch = v),
                style: GoogleFonts.inter(fontSize: 12.5),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  prefixIcon: const Icon(Icons.search, size: 15),
                  prefixIconConstraints:
                      const BoxConstraints(minWidth: 30, minHeight: 30),
                  hintText: 'Find a setting',
                  hintStyle: GoogleFonts.inter(
                      fontSize: 12.5, color: const Color(0xFF8E8E93)),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide:
                          const BorderSide(color: Color(0xFFD8D8DC))),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide:
                          const BorderSide(color: Color(0xFFD8D8DC))),
                ),
              ),
            ),
          ),
          ..._settingsNavItems.where((item) {
            final q = _settingsSearch.trim().toLowerCase();
            if (q.isEmpty) return true;
            return item.label.toLowerCase().contains(q) ||
                (_settingsKeywords[item.label] ?? '').contains(q);
          }).map((item) {
          final selected = _settingsPage == item.label;
          return Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => setState(() => _settingsPage = item.label),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.primary.withValues(alpha: 0.10)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(item.icon,
                          size: 16,
                          color: selected ? AppColors.primary : const Color(0xFF8E8E93)),
                      const SizedBox(width: 10),
                      Text(item.label,
                          style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                              color: selected
                                  ? AppColors.primary
                                  : const Color(0xFF3C3C43))),
                    ],
                  ),
                ),
              ),
            ),
          );
          }),
        ],
      ),
    );
  }

  Widget _buildSettingsContent() {
    if (_settingsPage == 'Printer') return _buildSettingsPrinter();
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
      // Top-left at 1000, as on Windows: centred at 500 left most of the
      // window empty and squeezed every row.
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: switch (_settingsPage) {
            'Profile'   => _buildSettingsProfile(),
            'General'   => _buildSettingsStore(),
            'Security'  => _buildSettingsSecurity(),
            'WhatsApp'  => _buildSettingsWhatsApp(),
            'Data'      => _buildSettingsData(),
            _           => const SizedBox.shrink(),
          },
        ),
      ),
    );
  }

  // ── Store ──
  Widget _buildSettingsStore() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _settingsPageTitle('General', Icons.storefront_outlined),
        const SizedBox(height: 24),
        _settingsCard([
          _settingsTextField('Store Name', _editStoreName,
              (v) => setState(() => _editStoreName = v)),
          _settingsDivider(),
          _settingsTextField('Store Address', _editStoreAddress,
              (v) => setState(() => _editStoreAddress = v)),
        ]),
        const SizedBox(height: 24),
        _settingsSectionHeader('CURRENCY'),
        const SizedBox(height: 8),
        _settingsCard([
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () async {
                final result = await _showCurrencyPicker(context, _editCurrencyCode);
                if (result != null) {
                  setState(() {
                    _editCurrencyCode = result.code;
                    _editCurrencySymbol = result.symbol;
                  });
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Text(
                      _currencies.firstWhere((c) => c.code == _editCurrencyCode,
                          orElse: () => _currencies.first).flag,
                      style: const TextStyle(fontSize: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('$_editCurrencyCode  $_editCurrencySymbol',
                              style: GoogleFonts.inter(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFF1D1D1F))),
                          Text(
                            _currencies.firstWhere(
                                (c) => c.code == _editCurrencyCode,
                                orElse: () => _currencies.first).name,
                            style: GoogleFonts.inter(
                                fontSize: 12, color: const Color(0xFF6E6E73)),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded,
                        color: Color(0xFFC7C7CC), size: 20),
                  ],
                ),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 24),
        _settingsSectionHeader('REGION'),
        const SizedBox(height: 8),
        _settingsCard([
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () async {
                final picked = await _showDialCodePicker(context, _editDialCode);
                if (picked != null) setState(() => _editDialCode = picked);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(children: [
                  const Icon(Icons.language_rounded, size: 20, color: AppColors.textMuted),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Country Dial Code', style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500, color: const Color(0xFF1D1D1F))),
                    Text('Used for WhatsApp: $_editDialCode', style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF6E6E73))),
                  ])),
                  Text(_editDialCode, style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.primary)),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right_rounded, color: Color(0xFFC7C7CC), size: 20),
                ]),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 24),
        _settingsSectionHeader('SAVED INVOICES'),
        const SizedBox(height: 8),
        _settingsCard([
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(children: [
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Save a PDF of every bill',
                      style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600,
                          color: _autoSaveReceipts ? AppColors.primary : AppColors.textMuted)),
                  Text(
                      _autoSaveReceipts
                          ? 'Filed by year, month and date'
                          : 'Bills are not saved to this Mac',
                      style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted)),
                ],
              )),
              Switch(
                value: _autoSaveReceipts,
                onChanged: (v) => setState(() => _autoSaveReceipts = v),
                activeTrackColor: AppColors.primary,
                activeThumbColor: Colors.white,
              ),
            ]),
          ),
          _settingsDivider(),
          Opacity(
            opacity: _autoSaveReceipts ? 1 : 0.4,
            child: IgnorePointer(
              ignoring: !_autoSaveReceipts,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () async {
                    final dir = await FilePicker.platform.getDirectoryPath(
                        dialogTitle: 'Where should bills be saved?');
                    if (dir != null && dir.isNotEmpty) {
                      setState(() => _receiptSaveDir = dir);
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Row(children: [
                      const Icon(Icons.folder_outlined, size: 20, color: AppColors.textMuted),
                      const SizedBox(width: 12),
                      Expanded(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Location', style: GoogleFonts.inter(fontSize: 14)),
                          Text(
                              _receiptSaveDir.trim().isEmpty
                                  ? 'Documents (default)'
                                  : _receiptSaveDir,
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                  fontSize: 12, color: AppColors.textMuted)),
                        ],
                      )),
                      if (_receiptSaveDir.trim().isNotEmpty)
                        GestureDetector(
                          onTap: () => setState(() => _receiptSaveDir = ''),
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Text('Reset', style: GoogleFonts.inter(
                                fontSize: 12, fontWeight: FontWeight.w600,
                                color: AppColors.accentBlue)),
                          ),
                        ),
                      Text('Change', style: GoogleFonts.inter(fontSize: 13,
                          fontWeight: FontWeight.w600, color: AppColors.primary)),
                      const SizedBox(width: 4),
                      const Icon(Icons.chevron_right_rounded, color: Color(0xFFC7C7CC), size: 20),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ]),
        // App — Windows v1.27.0 puts the update check and version here.
        _settingsSectionHeader('APP'),
        _settingsCard([
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              const Icon(Icons.system_update_alt_rounded,
                  size: 20, color: AppColors.textMuted),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Update app',
                        style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF1D1D1F))),
                    Text('Get the latest BillCat features and fixes',
                        style: GoogleFonts.inter(
                            fontSize: 12, color: AppColors.textMuted)),
                  ],
                ),
              ),
              OutlinedButton(
                onPressed:
                    _isCheckingUpdate ? null : _manualCheckForUpdate,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFFD8D8DC)),
                  foregroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9)),
                ),
                child: Text(
                    _isCheckingUpdate ? 'Checking…' : 'Check for updates',
                    style: GoogleFonts.inter(
                        fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
          const Divider(height: 1, color: Color(0xFFE5E5EA)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              const Icon(Icons.info_outline_rounded,
                  size: 20, color: AppColors.textMuted),
              const SizedBox(width: 12),
              Expanded(
                child: Text('Version',
                    style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF1D1D1F))),
              ),
              Text('v${_appVersion()}',
                  style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF1D1D1F))),
            ]),
          ),
        ]),
      ],
    );
  }

  static const _dialCodes = [
    ('+91', '🇮🇳', 'India'), ('+1', '🇺🇸', 'United States'), ('+44', '🇬🇧', 'United Kingdom'),
    ('+971', '🇦🇪', 'UAE'), ('+966', '🇸🇦', 'Saudi Arabia'), ('+65', '🇸🇬', 'Singapore'),
    ('+60', '🇲🇾', 'Malaysia'), ('+92', '🇵🇰', 'Pakistan'), ('+880', '🇧🇩', 'Bangladesh'),
    ('+94', '🇱🇰', 'Sri Lanka'), ('+977', '🇳🇵', 'Nepal'), ('+61', '🇦🇺', 'Australia'),
    ('+49', '🇩🇪', 'Germany'), ('+33', '🇫🇷', 'France'), ('+81', '🇯🇵', 'Japan'),
    ('+86', '🇨🇳', 'China'), ('+55', '🇧🇷', 'Brazil'), ('+27', '🇿🇦', 'South Africa'),
    ('+234', '🇳🇬', 'Nigeria'), ('+254', '🇰🇪', 'Kenya'),
  ];

  Future<String?> _showDialCodePicker(BuildContext context, String current) async {
    return showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text('Select Country', style: GoogleFonts.manrope(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
          for (final (code, flag, name) in _dialCodes)
            ListTile(
              leading: Text(flag, style: const TextStyle(fontSize: 22)),
              title: Text(name, style: GoogleFonts.inter(fontSize: 14)),
              trailing: Text(code, style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted)),
              selected: code == current,
              selectedTileColor: AppColors.primary.withValues(alpha: 0.06),
              onTap: () => Navigator.pop(ctx, code),
            ),
        ],
      ),
    );
  }

  // ── Tax ──
  Widget _buildSettingsTax() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _settingsPageTitle('Tax', Icons.percent_rounded),
        const SizedBox(height: 24),
        _settingsCard([
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Charge Tax',
                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600,
                          color: _taxEnabled ? AppColors.primary : AppColors.textMuted)),
                  Text(
                      _taxEnabled
                          ? 'Tax is added to bills and shown on receipts'
                          : 'No tax is charged and no tax line is printed',
                      style: GoogleFonts.inter(fontSize: 11, color: AppColors.textMuted)),
                ],
              )),
              Switch(
                value: _taxEnabled,
                onChanged: (v) {
                  setState(() => _taxEnabled = v);
                  // Apply straight away so the open cart re-totals.
                  _syncTaxRate();
                },
                activeTrackColor: AppColors.primary,
                activeThumbColor: Colors.white,
              ),
            ]),
          ),
          _settingsDivider(),
          // The rate is kept while tax is off — turning it back on restores it.
          Opacity(
            opacity: _taxEnabled ? 1 : 0.4,
            child: IgnorePointer(
              ignoring: !_taxEnabled,
              child: Column(children: [
                _settingsTextField('Tax Label', _editTaxLabel,
                    (v) => setState(() => _editTaxLabel = v)),
                _settingsDivider(),
                _settingsTextField('Tax Rate (%)', _editTaxRate,
                    (v) => setState(() => _editTaxRate = v),
                    keyboardType: TextInputType.number),
              ]),
            ),
          ),
        ]),
      ],
    );
  }

  // ── Receipt ──
  Widget _buildSettingsReceipt() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _settingsPageTitle('Receipt', Icons.receipt_long_outlined),
        const SizedBox(height: 24),
        _settingsCard([
          _settingsTextField('Receipt Footer', _editReceiptFooter,
              (v) => setState(() => _editReceiptFooter = v), maxLines: 3),
        ]),
      ],
    );
  }

  // ── Printer ──
  Widget _buildSettingsPrinter() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Left: settings column ──────────────────────────────────────
        SizedBox(
          width: 420,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _settingsPageTitle('Print Settings', Icons.print_outlined),
                const SizedBox(height: 20),

                // Printer type tabs (Regular / Thermal)
                Container(
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEEEF0),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.all(3),
                  child: Row(children: [
                    for (final t in ['Regular', 'Thermal'])
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() {
                            _editPrinterTab = t;
                            const reg = ['Classic','Simple','Modern','GST','Landscape'];
                            const thm = ['Theme 1','Theme 2','Theme 3','Theme 4','Theme 5'];
                            final valid = t == 'Regular' ? reg : thm;
                            if (!valid.contains(_editInvoiceLayout)) {
                              _editInvoiceLayout = t == 'Regular' ? 'Classic' : 'Theme 1';
                            }
                            _editPaperSize = t == 'Regular' ? 'A4' : '3 inch';
                            _previewRevision++;
                          }),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            decoration: BoxDecoration(
                              color: _editPrinterTab == t ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: _editPrinterTab == t
                                  ? [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 4, offset: const Offset(0, 1))]
                                  : [],
                            ),
                            child: Center(
                              child: Text('$t Printer',
                                  style: GoogleFonts.inter(
                                      fontSize: 12,
                                      fontWeight: _editPrinterTab == t ? FontWeight.w600 : FontWeight.w400,
                                      color: _editPrinterTab == t ? const Color(0xFF1D1D1F) : const Color(0xFF6E6E73))),
                            ),
                          ),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 24),

                // Invoice layout themes
                _settingsSectionHeader('INVOICE LAYOUT'),
                const SizedBox(height: 12),
                Builder(builder: (context) {
                  const reg = ['Classic','Simple','Modern','GST','Landscape'];
                  const thm = ['Theme 1','Theme 2','Theme 3','Theme 4','Theme 5'];
                  final layouts = _editPrinterTab == 'Regular' ? reg : thm;
                  return SizedBox(
                    height: 100,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      itemCount: layouts.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, i) {
                        final layout = layouts[i];
                        final selected = _editInvoiceLayout == layout;
                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              _editInvoiceLayout = layout;
                              _invoiceLayout = layout;
                              _previewRevision++;
                            });
                            LocalDbService.saveSettings({'invoice_layout': layout});
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            width: 88,
                            height: 100,
                            decoration: BoxDecoration(
                              color: selected
                                  ? AppColors.primary.withValues(alpha: 0.06)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: selected ? AppColors.primary : const Color(0xFFD8D8DC),
                                width: selected ? 1.5 : 1,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _layoutThumb(layout, selected: selected),
                                const SizedBox(height: 6),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                  child: Text(layout,
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      style: GoogleFonts.inter(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w600,
                                          color: selected
                                              ? AppColors.primary
                                              : const Color(0xFF6E6E73))),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  );
                }),
                const SizedBox(height: 24),

                // Company info
                _settingsSectionHeader('COMPANY INFO / HEADER'),
                const SizedBox(height: 8),
                _settingsCard([
                  _settingsTextField('Company Name', _editStoreName, (v) => setState(() => _editStoreName = v)),
                  _settingsDivider(),
                  _settingsTextField('Address', _editStoreAddress, (v) => setState(() => _editStoreAddress = v)),
                  _settingsDivider(),
                  _settingsTextField('Phone Number', _editStorePhone, (v) => setState(() => _editStorePhone = v), keyboardType: TextInputType.phone),
                  _settingsDivider(),
                  _settingsTextField('Email', _editStoreEmail, (v) => setState(() => _editStoreEmail = v), keyboardType: TextInputType.emailAddress),
                  _settingsDivider(),
                  _settingsTextField('GSTIN', _editStoreGstin, (v) => setState(() => _editStoreGstin = v)),
                  _settingsDivider(),
                  _settingsTextField('UPI ID', _editStoreUpiId, (v) => setState(() => _editStoreUpiId = v)),
                  _settingsDivider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    child: Row(children: [
                      Expanded(child: Text('Company Logo', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark))),
                      if (_editLogoPath.isNotEmpty) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.file(File(_editLogoPath), width: 40, height: 40, fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const SizedBox()),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () => setState(() => _editLogoPath = ''),
                          child: Icon(Icons.close_rounded, size: 16, color: AppColors.error),
                        ),
                        const SizedBox(width: 8),
                      ],
                      TextButton.icon(
                        onPressed: () async {
                          final r = await FilePicker.platform.pickFiles(type: FileType.image);
                          if (r != null) {
                            final copied = await LocalDbService.copyImageToAppDir(r.files.single.path!);
                            setState(() => _editLogoPath = copied);
                          }
                        },
                        icon: const Icon(Icons.upload_rounded, size: 16),
                        label: Text(_editLogoPath.isEmpty ? 'Upload' : 'Change'),
                        style: TextButton.styleFrom(foregroundColor: AppColors.primary, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6)),
                      ),
                    ]),
                  ),
                ]),
                const SizedBox(height: 24),

                // Page setup
                _settingsSectionHeader('PAGE SETUP'),
                const SizedBox(height: 8),
                _settingsCard([
                  _settingsDropdownRow('Paper Size',
                    _editPrinterTab == 'Regular' ? ['A4', 'A5'] : ['2 inch', '3 inch', '4 inch', 'Custom'],
                    _editPaperSize, (v) => setState(() { _editPaperSize = v!; _previewRevision++; })),
                  _settingsDivider(),
                  _settingsDropdownRow('Orientation', ['Portrait', 'Landscape'], _editPrintOrientation, (v) => setState(() { _editPrintOrientation = v!; _previewRevision++; })),
                ]),
                const SizedBox(height: 24),

                // Receipt footer
                _settingsSectionHeader('RECEIPT FOOTER'),
                const SizedBox(height: 8),
                _settingsCard([
                  _settingsTextField('Footer Text', _editReceiptFooter, (v) => setState(() => _editReceiptFooter = v), maxLines: 2),
                ]),
                const SizedBox(height: 24),

                // Terms & Conditions (used in Tax Invoice layout)
                _settingsSectionHeader('TERMS & CONDITIONS'),
                const SizedBox(height: 8),
                _settingsCard([
                  _settingsTextField('Terms & Conditions', _editStoreTerms, (v) => setState(() => _editStoreTerms = v), maxLines: 3),
                ]),
                const SizedBox(height: 24),

                // Auto print
                _settingsSectionHeader('OPTIONS'),
                const SizedBox(height: 8),
                _settingsCard([
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Row(children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Auto Print', style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF1D1D1F))),
                        Text('Automatically print receipt after checkout',
                            style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF6E6E73))),
                      ])),
                      Switch.adaptive(value: _editAutoPrint, onChanged: (v) => setState(() => _editAutoPrint = v), activeColor: AppColors.primary),
                    ]),
                  ),
                ]),
                const SizedBox(height: 28),
              ],
            ),
          ),
        ),

        // Vertical divider
        Container(width: 1, color: const Color(0xFFD8D8DC)),

        // ── Right: live preview ────────────────────────────────────────
        Expanded(
          child: Container(
            color: const Color(0xFFE8E8ED),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Preview header bar
                Container(
                  height: 44,
                  color: const Color(0xFFF2F2F7),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(children: [
                    const Icon(Icons.visibility_outlined, size: 14, color: Color(0xFF6E6E73)),
                    const SizedBox(width: 6),
                    Text('Live Preview',
                        style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF6E6E73))),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => _printRecord(_testReceipt()),
                      icon: const Icon(Icons.print_outlined, size: 13),
                      label: Text('Print Test', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w500)),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      ),
                    ),
                  ]),
                ),
                Container(height: 1, color: const Color(0xFFD8D8DC)),
                // Preview body — renders the actual PDF bytes
                Expanded(
                  child: PdfPreview(
                    key: ValueKey(_previewRevision),
                    build: (_) => ReceiptPrinter.buildPdf(
                      _testReceipt(),
                      storeName: _editStoreName,
                      storeAddress: _editStoreAddress,
                      storePhone: _editStorePhone,
                      storeEmail: _editStoreEmail,
                      storeGstin: _editStoreGstin,
                      receiptFooter: _editReceiptFooter,
                      taxLabel: _editTaxLabel,
                      taxRate: _editTaxRate,
                      currencySymbol: _editCurrencySymbol,
                      paperSize: _editPaperSize,
                      orientation: _editPrintOrientation,
                      layout: _editInvoiceLayout,
                      storeTerms: _editStoreTerms,
                      logoPath: _editLogoPath,
                      storeUpiId: _editStoreUpiId,
                    ),
                    allowPrinting: false,
                    allowSharing: false,
                    canChangePageFormat: false,
                    canChangeOrientation: false,
                    canDebug: false,
                    useActions: false,
                    scrollViewDecoration: const BoxDecoration(color: Color(0xFF3C3C3C)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // Layout theme thumbnail widget
  Widget _layoutThumb(String layout, {required bool selected}) {
    final c = selected ? AppColors.primary : const Color(0xFFBBBBBB);
    final line = (double w, double h) => Container(
          width: w, height: h,
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(1)),
        );
    final gap = const SizedBox(height: 2.5);

    switch (layout) {
      case 'Classic':
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
          line(28, 3), gap, line(36, 1.5), gap, line(36, 1.5), gap, line(36, 1.5), gap, line(24, 3),
        ]);
      case 'Simple':
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
          line(24, 2.5), const SizedBox(height: 1.5), line(36, 1), const SizedBox(height: 1.5),
          line(36, 1), const SizedBox(height: 1.5), line(36, 1), const SizedBox(height: 1.5),
          line(36, 1), const SizedBox(height: 1.5), line(20, 2.5),
        ]);
      case 'Modern':
        return Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(border: Border.all(color: c, width: 0.7))),
            const SizedBox(width: 2),
            Container(width: 10, height: 10, decoration: BoxDecoration(border: Border.all(color: c, width: 0.7))),
            const SizedBox(width: 2),
            Container(width: 10, height: 10, decoration: BoxDecoration(border: Border.all(color: c, width: 0.7))),
          ]), gap, line(36, 1.5), gap, line(36, 1.5), gap, line(36, 1.5), gap, line(22, 3),
        ]);
      case 'GST':
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
          line(28, 2.5), gap,
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 17, height: 12, decoration: BoxDecoration(border: Border.all(color: c, width: 0.7), borderRadius: BorderRadius.circular(1))),
            const SizedBox(width: 2),
            Container(width: 17, height: 12, decoration: BoxDecoration(border: Border.all(color: c, width: 0.7), borderRadius: BorderRadius.circular(1))),
          ]), gap, line(36, 8), gap,
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 20, height: 8, decoration: BoxDecoration(border: Border.all(color: c, width: 0.7), borderRadius: BorderRadius.circular(1))),
            const SizedBox(width: 2),
            Container(width: 14, height: 8, decoration: BoxDecoration(border: Border.all(color: c, width: 0.7), borderRadius: BorderRadius.circular(1))),
          ]), gap, line(22, 2.5),
        ]);
      case 'Landscape':
        return Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
          Column(mainAxisSize: MainAxisSize.min, children: [line(16, 3), gap, line(16, 1.5), gap, line(16, 1.5)]),
          const SizedBox(width: 3),
          Column(mainAxisSize: MainAxisSize.min, children: [line(18, 1.5), gap, line(18, 1.5), gap, line(18, 1.5), gap, line(12, 3)]),
        ]);
      // ── Thermal ───────────────────────────────────────────────────────────
      case 'Theme 1':
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
          line(22, 2.5), gap, line(28, 1), gap, line(28, 1), gap, line(28, 1), gap, line(16, 2.5),
        ]);
      case 'Theme 2':
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
          line(20, 2), const SizedBox(height: 1.5), line(28, 0.8), const SizedBox(height: 1.5),
          line(28, 0.8), const SizedBox(height: 1.5), line(28, 0.8), const SizedBox(height: 1.5),
          line(28, 0.8), const SizedBox(height: 1.5), line(28, 0.8), const SizedBox(height: 1.5), line(14, 2),
        ]);
      case 'Theme 3':
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
          line(22, 3), gap, line(28, 2), gap, line(28, 2), gap, line(18, 4),
        ]);
      case 'Theme 4':
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
          line(22, 2.5), gap, line(28, 1), gap, line(28, 1), gap,
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 7, height: 5, decoration: BoxDecoration(border: Border.all(color: c, width: 0.5))),
            const SizedBox(width: 1),
            Container(width: 7, height: 5, decoration: BoxDecoration(border: Border.all(color: c, width: 0.5))),
            const SizedBox(width: 1),
            Container(width: 7, height: 5, decoration: BoxDecoration(border: Border.all(color: c, width: 0.5))),
          ]), gap, line(16, 2.5),
        ]);
      case 'Theme 5':
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
          line(22, 2.5), gap,
          Row(mainAxisSize: MainAxisSize.min, children: [
            for (int i = 0; i < 4; i++) ...[
              if (i > 0) const SizedBox(width: 2),
              Container(width: i == 1 ? 9 : 4, height: 3, color: c),
            ],
          ]), gap,
          for (int r = 0; r < 3; r++) ...[
            Row(mainAxisSize: MainAxisSize.min, children: [
              for (int i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 2),
                Container(width: i == 1 ? 9 : 4, height: 2.5, color: c.withValues(alpha: 0.5)),
              ],
            ]),
            const SizedBox(height: 2),
          ],
          line(16, 2.5),
        ]);
      default:
        return line(32, 20);
    }
  }

  // Receipt preview panel (Flutter-rendered, updates instantly)

  // ── Thermal preview rendered from the REAL print bytes ─────────────────────
  // The old preview was a hand-built mock and had drifted from the approved
  // receipt. This decodes what EscPosReceipt actually emits, so the preview
  // cannot disagree with the paper. Read-only: nothing here changes printing.
  Widget _buildThermalTruePreview() {
    final cols = EscPosReceipt.colsForPaper(_editPaperSize);
    final sample = TransactionRecord(
      id: 'preview-000000',
      customerName: 'Test Customer',
      customerPhone: '',
      items: [
        TransactionItem(productId: 'a', productName: 'Sample Product A',
            price: 250, quantity: 2, description: ''),
        TransactionItem(productId: 'b', productName: 'Sample Product B',
            price: 180, quantity: 1, description: ''),
      ],
      subtotal: 680,
      discountAmount: 0,
      taxAmount: _taxEnabled
          ? 680 * ((double.tryParse(_editTaxRate) ?? 0) / 100)
          : 0,
      total: 680 +
          (_taxEnabled ? 680 * ((double.tryParse(_editTaxRate) ?? 0) / 100) : 0),
      paymentMethod: 'cash',
      createdAt: DateTime.now(),
      invoiceNumber: '178792',
    );

    List<int> bytes;
    try {
      bytes = EscPosReceipt(cols: cols, cut: false).build(
        sample,
        storeName: _editStoreName.isEmpty ? 'BillCat Store' : _editStoreName,
        storeAddress: _editStoreAddress,
        storePhone: _editStorePhone,
        storeGstin: _editStoreGstin,
        receiptFooter: _editReceiptFooter,
        taxLabel: _editTaxLabel,
        taxRate: _editTaxRate,
        currencySymbol: _editCurrencySymbol,
        storeTerms: _storeTerms,
      );
    } catch (_) {
      return const Center(child: Text('Preview unavailable'));
    }

    final lines = _decodeEscPos(bytes);
    return LayoutBuilder(builder: (context, c) {
      // Monospace sized so exactly `cols` characters span the paper — that is
      // what makes the column alignment match the printed receipt.
      final paperW = (c.maxWidth - 96).clamp(240.0, 560.0);
      final charW = paperW / cols;
      final fontSize = charW / 0.6; // Courier advance is 0.6em
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 24),
        child: Center(
          child: Container(
            width: paperW + 32,
            padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [BoxShadow(
                  color: Colors.black.withValues(alpha: 0.18),
                  blurRadius: 16, offset: const Offset(0, 6))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final l in lines)
                  Text(
                    l.text,
                    textAlign: l.align == 1
                        ? TextAlign.center
                        : l.align == 2 ? TextAlign.right : TextAlign.left,
                    style: TextStyle(
                      fontFamily: 'Courier',
                      fontSize: l.big ? fontSize * 1.7 : fontSize,
                      height: 1.35,
                      fontWeight:
                          l.bold || l.big ? FontWeight.w700 : FontWeight.w400,
                      color: const Color(0xFF1D1D1F),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    });
  }

  /// Walks the ESC/POS stream and pulls out the printable lines with the
  /// alignment, bold and double-size state that was active for each. Raster
  /// images, QR blocks and the cut are skipped — they have no text.
  List<_RcptLine> _decodeEscPos(List<int> b) {
    final out = <_RcptLine>[];
    final buf = StringBuffer();
    var align = 0, size = 0;
    var bold = false;

    void flush() {
      final t = buf.toString();
      buf.clear();
      out.add(_RcptLine(t, align, bold, size != 0));
    }

    var i = 0;
    while (i < b.length) {
      final c = b[i];
      if (c == 0x1B) { // ESC
        final n = i + 1 < b.length ? b[i + 1] : 0;
        if (n == 0x61) { align = i + 2 < b.length ? b[i + 2] : 0; i += 3; continue; }
        if (n == 0x45) { bold = (i + 2 < b.length ? b[i + 2] : 0) != 0; i += 3; continue; }
        if (n == 0x40) { align = 0; bold = false; size = 0; i += 2; continue; }
        if (n == 0x64 || n == 0x4A) { i += 3; continue; } // feed
        i += 2; continue;
      }
      if (c == 0x1D) { // GS
        final n = i + 1 < b.length ? b[i + 1] : 0;
        if (n == 0x21) { size = i + 2 < b.length ? b[i + 2] : 0; i += 3; continue; }
        if (n == 0x56) { i += 3; continue; } // cut
        if (n == 0x76) { // raster: skip header + payload
          if (i + 7 < b.length) {
            final wb = b[i + 4] | (b[i + 5] << 8);
            final h = b[i + 6] | (b[i + 7] << 8);
            i += 8 + wb * h;
          } else { i = b.length; }
          continue;
        }
        if (n == 0x28) { // GS ( k — QR
          if (i + 3 < b.length) {
            final len = b[i + 3] | (b[i + 4] << 8);
            i += 5 + len;
          } else { i = b.length; }
          continue;
        }
        i += 2; continue;
      }
      if (c == 0x0A) { flush(); i++; continue; }
      if (c >= 0x20 && c <= 0x7E) { buf.write(String.fromCharCode(c)); }
      i++;
    }
    if (buf.isNotEmpty) flush();
    // Trim the trailing feed lines the printer needs but a screen doesn't.
    while (out.isNotEmpty && out.last.text.trim().isEmpty) {
      out.removeLast();
    }
    return out;
  }

  Widget _buildReceiptPreview() {
    // Thermal shows the genuine article, decoded from the print bytes.
    if (_editPrinterTab == 'Thermal') return _buildThermalTruePreview();
    if (_editInvoiceLayout == 'GST') return _buildTaxInvoicePreview();
    if (_editInvoiceLayout == 'Classic') return _buildClassicInvoicePreview();

    final isNarrow = _editPrinterTab == 'Thermal';
    final w = _editPaperSize == '2 inch' ? 175.0 : isNarrow ? 220.0 : _editPaperSize == 'A5' ? 260.0 : 310.0;
    final isGst = false;
    final isCompact = _editInvoiceLayout == 'Simple';
    final double fs = isCompact ? 7.0 : (isNarrow ? 8.0 : _editPaperSize == 'A5' ? 8.8 : 9.5);

    Widget sep() => Container(height: 0.5, color: const Color(0xFF888888), margin: EdgeInsets.symmetric(vertical: isCompact ? 3 : 5));
    Widget row(String l, String r, {bool bold = false, double? fsize}) => Row(children: [
          Expanded(child: Text(l, style: TextStyle(fontSize: fsize ?? fs, color: bold ? const Color(0xFF1D1D1F) : const Color(0xFF555555)))),
          Text(r, style: TextStyle(fontSize: fsize ?? fs, fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: const Color(0xFF1D1D1F))),
        ]);

    return LayoutBuilder(builder: (context, constraints) {
      final scale = ((constraints.maxWidth - 48) / w).clamp(1.0, 4.0);
      return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 24),
      child: Center(
        child: SizedBox(
          width: w * scale,
          child: FittedBox(
            fit: BoxFit.fitWidth,
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: w,
              child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(3),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 16, offset: const Offset(0, 6))],
          ),
          padding: EdgeInsets.all(isNarrow ? 10 : 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Center(child: Text(
                _editStoreName.isEmpty ? 'BillCat Store' : _editStoreName,
                style: TextStyle(fontSize: fs + 3, fontWeight: FontWeight.bold, color: const Color(0xFF1D1D1F)),
                textAlign: TextAlign.center,
              )),
              if (_editStoreAddress.isNotEmpty) ...[
                const SizedBox(height: 2),
                Center(child: Text(_editStoreAddress, style: TextStyle(fontSize: fs - 1, color: const Color(0xFF777777)), textAlign: TextAlign.center)),
              ],
              if (_editStorePhone.isNotEmpty) ...[
                const SizedBox(height: 1),
                Center(child: Text('Tel: $_editStorePhone', style: TextStyle(fontSize: fs - 1, color: const Color(0xFF777777)))),
              ],
              if (_editStoreEmail.isNotEmpty) ...[
                const SizedBox(height: 1),
                Center(child: Text(_editStoreEmail, style: TextStyle(fontSize: fs - 1, color: const Color(0xFF777777)))),
              ],
              if (isGst && _editStoreGstin.isNotEmpty) ...[
                const SizedBox(height: 1),
                Center(child: Text('GSTIN: $_editStoreGstin', style: TextStyle(fontSize: fs - 1, color: const Color(0xFF555555)))),
              ],
              sep(),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('Bill #A1B2C3D4', style: TextStyle(fontSize: fs - 1.5, color: const Color(0xFF888888))),
                Text('28/04/2026  14:30', style: TextStyle(fontSize: fs - 1.5, color: const Color(0xFF888888))),
              ]),
              SizedBox(height: isCompact ? 2 : 3),
              Text('Customer: Sample Customer', style: TextStyle(fontSize: fs - 1.5, color: const Color(0xFF888888))),
              sep(),
              // Column headers
              Row(children: [
                Expanded(flex: 5, child: Text('ITEM', style: TextStyle(fontSize: fs - 1, fontWeight: FontWeight.bold, color: const Color(0xFF888888)))),
                Text('QTY', style: TextStyle(fontSize: fs - 1, fontWeight: FontWeight.bold, color: const Color(0xFF888888))),
                const SizedBox(width: 8),
                Text('TOTAL', style: TextStyle(fontSize: fs - 1, fontWeight: FontWeight.bold, color: const Color(0xFF888888))),
              ]),
              SizedBox(height: isCompact ? 2 : 4),
              // Sample items
              for (final item in [('Sample Product A', 'x2', '${_editCurrencySymbol}500'), ('Sample Product B', 'x1', '${_editCurrencySymbol}180')])
                Padding(
                  padding: EdgeInsets.symmetric(vertical: isCompact ? 1 : 2),
                  child: Row(children: [
                    Expanded(flex: 5, child: Text(item.$1, style: TextStyle(fontSize: fs, color: const Color(0xFF1D1D1F)))),
                    Text(item.$2, style: TextStyle(fontSize: fs, color: const Color(0xFF555555))),
                    const SizedBox(width: 8),
                    Text(item.$3, style: TextStyle(fontSize: fs, fontWeight: FontWeight.bold, color: const Color(0xFF1D1D1F))),
                  ]),
                ),
              sep(),
              row('Subtotal', '${_editCurrencySymbol}680'),
              row('$_editTaxLabel ($_editTaxRate%)', '${_editCurrencySymbol}${(680 * (double.tryParse(_editTaxRate) ?? 18) / 100).toStringAsFixed(2)}'),
              SizedBox(height: isCompact ? 2 : 3),
              Container(height: 1, color: const Color(0xFF1D1D1F)),
              SizedBox(height: isCompact ? 2 : 3),
              row('TOTAL', '${_editCurrencySymbol}${(680 * (1 + (double.tryParse(_editTaxRate) ?? 18) / 100)).toStringAsFixed(2)}', bold: true, fsize: fs + 2),
              SizedBox(height: isCompact ? 1 : 2),
              row('Payment', 'CASH'),
              // GST table
              if (isGst) ...[
                sep(),
                Text('Tax Summary', style: TextStyle(fontSize: fs - 0.5, fontWeight: FontWeight.bold, color: const Color(0xFF555555))),
                const SizedBox(height: 3),
                Container(
                  decoration: BoxDecoration(border: Border.all(color: const Color(0xFFCCCCCC), width: 0.5)),
                  child: Column(children: [
                    Container(color: const Color(0xFFF5F5F5), padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Row(children: [
                        Expanded(child: Text('HSN', style: TextStyle(fontSize: fs - 1.5, fontWeight: FontWeight.bold))),
                        Expanded(child: Text('Taxable', style: TextStyle(fontSize: fs - 1.5, fontWeight: FontWeight.bold))),
                        Expanded(child: Text('CGST', style: TextStyle(fontSize: fs - 1.5, fontWeight: FontWeight.bold))),
                        Expanded(child: Text('SGST', style: TextStyle(fontSize: fs - 1.5, fontWeight: FontWeight.bold))),
                        Expanded(child: Text('Total', style: TextStyle(fontSize: fs - 1.5, fontWeight: FontWeight.bold))),
                      ]),
                    ),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Row(children: [
                        Expanded(child: Text('1234', style: TextStyle(fontSize: fs - 1.5))),
                        Expanded(child: Text('${_editCurrencySymbol}680', style: TextStyle(fontSize: fs - 1.5))),
                        Expanded(child: Text('${_editCurrencySymbol}61', style: TextStyle(fontSize: fs - 1.5))),
                        Expanded(child: Text('${_editCurrencySymbol}61', style: TextStyle(fontSize: fs - 1.5))),
                        Expanded(child: Text('${_editCurrencySymbol}122', style: TextStyle(fontSize: fs - 1.5))),
                      ]),
                    ),
                  ]),
                ),
              ],
              sep(),
              Center(child: Text(
                _editReceiptFooter.isEmpty ? 'Thank you for your purchase!' : _editReceiptFooter,
                style: TextStyle(fontSize: fs - 1, color: const Color(0xFF888888)),
                textAlign: TextAlign.center,
              )),
            ],
          ),
        ),
            ),
          ),
        ),
      ),
    );
    });
  }

  // Tax Invoice A4 preview (Flutter-rendered)
  Widget _buildTaxInvoicePreview() {
    const fs = 8.5;
    const c555 = Color(0xFF555555);
    const c888 = Color(0xFF888888);
    const c1d = Color(0xFF1D1D1F);
    const cBorder = Color(0xFFCCCCCC);

    Widget sep() => Container(height: 0.5, color: c888, margin: const EdgeInsets.symmetric(vertical: 5));

    Widget labelVal(String lbl, String val) => Row(children: [
          SizedBox(width: 70, child: Text(lbl, style: const TextStyle(fontSize: fs - 1, color: c888))),
          Text(': ', style: const TextStyle(fontSize: fs - 1, color: c888)),
          Expanded(child: Text(val, style: const TextStyle(fontSize: fs - 1, fontWeight: FontWeight.bold, color: c1d))),
        ]);

    Widget totalRow(String l, String r, {bool bold = false, double fsize = fs}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 1.5),
          child: Row(children: [
            Expanded(child: Text(l, style: TextStyle(fontSize: fsize, color: c555))),
            Text(r, style: TextStyle(fontSize: fsize, fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: c1d)),
          ]),
        );

    final taxPct = double.tryParse(_editTaxRate) ?? 18.0;
    final cgst = (680 * taxPct / 100) / 2;

    return LayoutBuilder(builder: (context, constraints) {
      const cardW = 380.0;
      final scale = ((constraints.maxWidth - 48) / cardW).clamp(1.0, 4.0);
      return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 24),
      child: Center(
        child: SizedBox(
          width: cardW * scale,
          child: FittedBox(
            fit: BoxFit.fitWidth,
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: cardW,
              child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(3),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 16, offset: const Offset(0, 6))],
          ),
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Title
              const Center(
                child: Text('TAX INVOICE',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, letterSpacing: 2, color: Color(0xFF2D2D2D))),
              ),
              const SizedBox(height: 8),
              // Company header
              Text(_editStoreName.isEmpty ? 'BillCat Store' : _editStoreName,
                  style: const TextStyle(fontSize: fs + 1, fontWeight: FontWeight.bold, color: c1d)),
              if (_editStoreAddress.isNotEmpty)
                Text(_editStoreAddress, style: const TextStyle(fontSize: fs - 1, color: c888)),
              if (_editStorePhone.isNotEmpty)
                Text('Phone: $_editStorePhone', style: const TextStyle(fontSize: fs - 1, color: c888)),
              if (_editStoreGstin.isNotEmpty)
                Text('GSTIN: $_editStoreGstin', style: const TextStyle(fontSize: fs, fontWeight: FontWeight.bold, color: c555)),
              sep(),
              // Bill To / Invoice Details two-column
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(border: Border.all(color: cBorder, width: 0.5), borderRadius: BorderRadius.circular(3)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Bill To:', style: TextStyle(fontSize: fs - 1.5, fontWeight: FontWeight.bold, color: c888)),
                      const SizedBox(height: 3),
                      const Text('Walk-In Customer', style: TextStyle(fontSize: fs, fontWeight: FontWeight.bold, color: c1d)),
                      const Text('9876543210', style: TextStyle(fontSize: fs - 1, color: c888)),
                    ]),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(border: Border.all(color: cBorder, width: 0.5), borderRadius: BorderRadius.circular(3)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Invoice Details:', style: TextStyle(fontSize: fs - 1.5, fontWeight: FontWeight.bold, color: c888)),
                      const SizedBox(height: 3),
                      labelVal('Invoice No.', 'INV-A1B2C3D4'),
                      labelVal('Date', '28/04/2026'),
                      labelVal('Time', '14:30'),
                    ]),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              // Items table header
              Container(
                color: const Color(0xFF2D2D2D),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                child: Row(children: const [
                  SizedBox(width: 14, child: Text('#', style: TextStyle(fontSize: fs - 2, color: Colors.white, fontWeight: FontWeight.bold))),
                  Expanded(flex: 4, child: Text('Item', style: TextStyle(fontSize: fs - 2, color: Colors.white, fontWeight: FontWeight.bold))),
                  SizedBox(width: 24, child: Text('Qty', textAlign: TextAlign.center, style: TextStyle(fontSize: fs - 2, color: Colors.white, fontWeight: FontWeight.bold))),
                  SizedBox(width: 44, child: Text('Price', textAlign: TextAlign.right, style: TextStyle(fontSize: fs - 2, color: Colors.white, fontWeight: FontWeight.bold))),
                  SizedBox(width: 44, child: Text('Amount', textAlign: TextAlign.right, style: TextStyle(fontSize: fs - 2, color: Colors.white, fontWeight: FontWeight.bold))),
                ]),
              ),
              // Items
              for (final item in [('1', 'Sample Product A', '2', '250.00', '500.00'), ('2', 'Sample Product B', '1', '180.00', '180.00')])
                Container(
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: cBorder, width: 0.5))),
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                  child: Row(children: [
                    SizedBox(width: 14, child: Text(item.$1, style: const TextStyle(fontSize: fs - 2, color: c555))),
                    Expanded(flex: 4, child: Text(item.$2, style: const TextStyle(fontSize: fs - 1, color: c1d))),
                    SizedBox(width: 24, child: Text(item.$3, textAlign: TextAlign.center, style: const TextStyle(fontSize: fs - 1, color: c555))),
                    SizedBox(width: 44, child: Text('$_editCurrencySymbol${item.$4}', textAlign: TextAlign.right, style: const TextStyle(fontSize: fs - 1, color: c555))),
                    SizedBox(width: 44, child: Text('$_editCurrencySymbol${item.$5}', textAlign: TextAlign.right, style: const TextStyle(fontSize: fs - 1, fontWeight: FontWeight.bold, color: c1d))),
                  ]),
                ),
              const SizedBox(height: 8),
              // Tax summary + totals
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Tax summary
                Expanded(
                  flex: 55,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Tax Summary:', style: TextStyle(fontSize: fs, fontWeight: FontWeight.bold, color: c555)),
                    const SizedBox(height: 3),
                    Container(
                      decoration: BoxDecoration(border: Border.all(color: cBorder, width: 0.5)),
                      child: Column(children: [
                        Container(
                          color: const Color(0xFF5A5A5A),
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          child: Row(children: const [
                            Expanded(child: Text('Tax%', style: TextStyle(fontSize: fs - 2.5, color: Colors.white, fontWeight: FontWeight.bold))),
                            Expanded(child: Text('CGST', textAlign: TextAlign.right, style: TextStyle(fontSize: fs - 2.5, color: Colors.white, fontWeight: FontWeight.bold))),
                            Expanded(child: Text('SGST', textAlign: TextAlign.right, style: TextStyle(fontSize: fs - 2.5, color: Colors.white, fontWeight: FontWeight.bold))),
                            Expanded(child: Text('Total', textAlign: TextAlign.right, style: TextStyle(fontSize: fs - 2.5, color: Colors.white, fontWeight: FontWeight.bold))),
                          ]),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          child: Row(children: [
                            Expanded(child: Text('$_editTaxRate%', style: const TextStyle(fontSize: fs - 2.5, color: c555))),
                            Expanded(child: Text('$_editCurrencySymbol${cgst.toStringAsFixed(0)}', textAlign: TextAlign.right, style: const TextStyle(fontSize: fs - 2.5, color: c555))),
                            Expanded(child: Text('$_editCurrencySymbol${cgst.toStringAsFixed(0)}', textAlign: TextAlign.right, style: const TextStyle(fontSize: fs - 2.5, color: c555))),
                            Expanded(child: Text('$_editCurrencySymbol${(cgst * 2).toStringAsFixed(0)}', textAlign: TextAlign.right, style: const TextStyle(fontSize: fs - 2.5, color: c555))),
                          ]),
                        ),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(width: 10),
                // Totals
                Expanded(
                  flex: 42,
                  child: Column(children: [
                    totalRow('Sub Total', '$_editCurrencySymbol 680.00'),
                    totalRow('CGST', '$_editCurrencySymbol${cgst.toStringAsFixed(2)}'),
                    totalRow('SGST', '$_editCurrencySymbol${cgst.toStringAsFixed(2)}'),
                    const Divider(height: 8, thickness: 0.5),
                    totalRow('Total', '$_editCurrencySymbol${(680 + cgst * 2).toStringAsFixed(2)}', bold: true, fsize: fs + 1),
                  ]),
                ),
              ]),
              sep(),
              // Amount in words
              RichText(text: TextSpan(children: [
                const TextSpan(text: 'Amount In Words: ', style: TextStyle(fontSize: fs - 1, fontWeight: FontWeight.bold, color: c555)),
                TextSpan(text: 'Six Hundred Eighty Rupees Only', style: const TextStyle(fontSize: fs - 1, color: c888)),
              ])),
              sep(),
              // Footer
              if (_editReceiptFooter.isNotEmpty || _editStoreTerms.isNotEmpty)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (_editReceiptFooter.isNotEmpty)
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Description:', style: TextStyle(fontSize: fs - 1, fontWeight: FontWeight.bold, color: c555)),
                      const SizedBox(height: 2),
                      Text(_editReceiptFooter, style: const TextStyle(fontSize: fs - 2, color: c888)),
                    ])),
                  if (_editReceiptFooter.isNotEmpty && _editStoreTerms.isNotEmpty) const SizedBox(width: 8),
                  if (_editStoreTerms.isNotEmpty)
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Terms & Conditions:', style: TextStyle(fontSize: fs - 1, fontWeight: FontWeight.bold, color: c555)),
                      const SizedBox(height: 2),
                      Text(_editStoreTerms, style: const TextStyle(fontSize: fs - 2, color: c888)),
                    ])),
                ]),
            ],
          ),
        ),
            ),
          ),
        ),
      ),
    );
    });
  }

  // Classic Tax Invoice preview (Flutter-rendered)
  Widget _buildClassicInvoicePreview() {
    const w = 310.0;
    const fs = 7.5;
    const c1d = Color(0xFF1D1D1F);
    const c55 = Color(0xFF555555);
    const c88 = Color(0xFF888888);
    const cBorder = Color(0xFFCCCCCC);
    const cGrey = Color(0xFFF0F0F0);

    final invoiceNo = 'Inv. PREVIEW';
    final now = DateTime.now();
    final dateStr = '${now.day.toString().padLeft(2,'0')}-${now.month.toString().padLeft(2,'0')}-${now.year}';

    Widget cell(String v, {bool bold = false, Color? c, TextAlign a = TextAlign.left, double? size}) =>
        Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          child: Text(v, textAlign: a,
            style: TextStyle(fontSize: size ?? fs - 1, fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              color: c ?? c1d)));

    Widget greyHeader(String t) => Container(color: cGrey,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Text(t, style: TextStyle(fontSize: fs - 0.5, fontWeight: FontWeight.w700, color: c1d)));

    Widget detLine(String lbl, String val) => Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(children: [
        Text(lbl, style: TextStyle(fontSize: fs - 1.5, color: c88)),
        Text(': ', style: TextStyle(fontSize: fs - 1.5, color: c88)),
        Text(val, style: TextStyle(fontSize: fs - 1.5, color: c1d)),
      ]));

    Widget totLine(String lbl, String val, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(lbl, style: TextStyle(fontSize: fs - 1.5, color: bold ? c1d : c55, fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
        Text(val, style: TextStyle(fontSize: fs - 1.5, color: bold ? c1d : c55, fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
      ]));

    return LayoutBuilder(builder: (context, constraints) {
      final scale = ((constraints.maxWidth - 48) / w).clamp(1.0, 4.0);
      return SingleChildScrollView(
        child: Center(
          child: SizedBox(
            width: w * scale,
            child: FittedBox(
              fit: BoxFit.fitWidth,
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: w,
                child: Container(
                  decoration: BoxDecoration(border: Border.all(color: cBorder, width: 0.8)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    // Title
                    Container(
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: cBorder))),
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Center(child: Text('Tax Invoice', style: TextStyle(fontSize: fs + 1, fontWeight: FontWeight.w700, color: c1d))),
                    ),
                    // Company info (left) | Invoice details (right)
                    IntrinsicHeight(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Expanded(flex: 55, child: Container(
                          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: cBorder))),
                          padding: const EdgeInsets.all(8),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Container(width: 44, height: 44, decoration: BoxDecoration(color: cGrey, border: Border.all(color: cBorder, width: 0.5)),
                              child: _editLogoPath.isNotEmpty
                                  ? ClipRRect(child: Image.file(File(_editLogoPath), width: 44, height: 44, fit: BoxFit.cover))
                                  : Center(child: Text('IMG', style: TextStyle(fontSize: 7, color: c88)))),
                            const SizedBox(width: 8),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(_editStoreName.isNotEmpty ? _editStoreName : 'Company',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c1d)),
                              if (_editStoreAddress.isNotEmpty) Text(_editStoreAddress,
                                style: TextStyle(fontSize: fs - 2, color: c55)),
                              if (_editStorePhone.isNotEmpty) RichText(text: TextSpan(children: [
                                TextSpan(text: 'Phone: ', style: TextStyle(fontSize: fs - 2, color: c88)),
                                TextSpan(text: _editStorePhone, style: TextStyle(fontSize: fs - 2, fontWeight: FontWeight.w700, color: c1d)),
                              ])),
                              if (_editStoreEmail.isNotEmpty) RichText(text: TextSpan(children: [
                                TextSpan(text: 'Email: ', style: TextStyle(fontSize: fs - 2, color: c88)),
                                TextSpan(text: _editStoreEmail, style: TextStyle(fontSize: fs - 2, fontWeight: FontWeight.w700, color: c1d)),
                              ])),
                            ])),
                          ]),
                        )),
                        Container(width: 0.5, color: cBorder),
                        Expanded(flex: 45, child: Container(
                          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: cBorder))),
                          padding: const EdgeInsets.all(8),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            detLine('Invoice No.', invoiceNo),
                            detLine('Date', dateStr),
                            detLine('Time', '12:00 PM'),
                            detLine('Due Date', dateStr),
                          ]),
                        )),
                      ]),
                    ),
                    // Bill To | Invoice Details
                    IntrinsicHeight(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Expanded(flex: 55, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          greyHeader('Bill To:'),
                          Padding(padding: const EdgeInsets.all(6), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Sample Customer', style: TextStyle(fontSize: fs - 1, color: c1d)),
                            Text('Contact No.: 9999999999', style: TextStyle(fontSize: fs - 2, color: c55)),
                            const SizedBox(height: 8),
                          ])),
                        ])),
                        Container(width: 0.5, color: cBorder),
                        Expanded(flex: 45, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          greyHeader('Invoice Details:'),
                          Padding(padding: const EdgeInsets.all(6), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            detLine('Invoice No.', invoiceNo),
                            detLine('Date', dateStr),
                            detLine('Time', '12:00 PM'),
                            detLine('Due Date', dateStr),
                          ])),
                        ])),
                      ]),
                    ),
                    Container(height: 0.5, color: cBorder),
                    // Ship To
                    greyHeader('Ship To:'),
                    Container(
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: cBorder))),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      child: Text('—', style: TextStyle(fontSize: fs - 1, color: c55)),
                    ),
                    // Items header
                    Container(color: cGrey,
                      child: Row(children: [
                        for (final h in [('#', 14.0, TextAlign.center), ('Item name', 80.0, TextAlign.left),
                          ('HSC/SAC', 38.0, TextAlign.center), ('Qty', 28.0, TextAlign.center),
                          ('Price', 38.0, TextAlign.right), ('Disc', 36.0, TextAlign.right),
                          ('GST', 34.0, TextAlign.right), ('Amt', 36.0, TextAlign.right)])
                          SizedBox(width: h.$2, child: cell(h.$1, bold: true, a: h.$3)),
                      ])),
                    Container(height: 0.5, color: cBorder),
                    // Sample rows
                    for (final row in [('1','Sample Product A','—','2','₹250','₹0','₹0','₹500'), ('2','Sample Product B','—','1','₹180','₹0','₹0','₹180')])
                      Column(children: [
                        Row(children: [
                          SizedBox(width: 14, child: cell(row.$1, a: TextAlign.center)),
                          SizedBox(width: 80, child: cell(row.$2, bold: true)),
                          SizedBox(width: 38, child: cell(row.$3, a: TextAlign.center)),
                          SizedBox(width: 28, child: cell(row.$4, a: TextAlign.center)),
                          SizedBox(width: 38, child: cell(row.$5, a: TextAlign.right)),
                          SizedBox(width: 36, child: cell(row.$6, a: TextAlign.right)),
                          SizedBox(width: 34, child: cell(row.$7, a: TextAlign.right)),
                          SizedBox(width: 36, child: cell(row.$8, bold: true, a: TextAlign.right)),
                        ]),
                        Container(height: 0.5, color: cBorder),
                      ]),
                    // TOTAL row
                    Container(color: cGrey,
                      child: Row(children: [
                        const SizedBox(width: 14),
                        SizedBox(width: 80, child: cell('TOTAL', bold: true)),
                        const SizedBox(width: 38),
                        SizedBox(width: 28, child: cell('3', bold: true, a: TextAlign.center)),
                        const SizedBox(width: 38),
                        SizedBox(width: 36, child: cell('₹0', bold: true, a: TextAlign.right)),
                        SizedBox(width: 34, child: cell('₹0', bold: true, a: TextAlign.right)),
                        SizedBox(width: 36, child: cell('₹680', bold: true, a: TextAlign.right)),
                      ])),
                    Container(height: 0.5, color: cBorder),
                    // Tax Summary | Totals
                    IntrinsicHeight(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Expanded(flex: 55, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          // Tax table header
                          Container(color: cGrey, child: Row(children: [
                            SizedBox(width: 28, child: cell('HSN', bold: true, a: TextAlign.center, size: fs - 3)),
                            Container(width: 0.5, color: cBorder),
                            SizedBox(width: 38, child: cell('Taxable', bold: true, a: TextAlign.center, size: fs - 3)),
                            Container(width: 0.5, color: cBorder),
                            Expanded(child: Column(children: [
                              Container(decoration: BoxDecoration(border: Border(bottom: BorderSide(color: cBorder))),
                                child: Center(child: Text('CGST', style: TextStyle(fontSize: fs - 3, fontWeight: FontWeight.w700)))),
                              Row(children: [
                                Expanded(child: Center(child: Text('Rate', style: TextStyle(fontSize: fs - 3.5)))),
                                Container(width: 0.5, color: cBorder),
                                Expanded(child: Center(child: Text('Amt', style: TextStyle(fontSize: fs - 3.5)))),
                              ]),
                            ])),
                            Container(width: 0.5, color: cBorder),
                            Expanded(child: Column(children: [
                              Container(decoration: BoxDecoration(border: Border(bottom: BorderSide(color: cBorder))),
                                child: Center(child: Text('SGST', style: TextStyle(fontSize: fs - 3, fontWeight: FontWeight.w700)))),
                              Row(children: [
                                Expanded(child: Center(child: Text('Rate', style: TextStyle(fontSize: fs - 3.5)))),
                                Container(width: 0.5, color: cBorder),
                                Expanded(child: Center(child: Text('Amt', style: TextStyle(fontSize: fs - 3.5)))),
                              ]),
                            ])),
                            Container(width: 0.5, color: cBorder),
                            SizedBox(width: 32, child: cell('Total Tax', bold: true, a: TextAlign.center, size: fs - 3)),
                          ])),
                          Container(height: 0.5, color: cBorder),
                          // Data row
                          Row(children: [
                            SizedBox(width: 28, child: cell('—', a: TextAlign.center, size: fs - 2.5)),
                            Container(width: 0.5, color: cBorder),
                            SizedBox(width: 38, child: cell('₹680', a: TextAlign.right, size: fs - 2.5)),
                            Container(width: 0.5, color: cBorder),
                            Expanded(child: Row(children: [
                              Expanded(child: cell('${_editTaxRate}%', a: TextAlign.right, size: fs - 2.5)),
                              Container(width: 0.5, color: cBorder),
                              Expanded(child: cell('₹0', a: TextAlign.right, size: fs - 2.5)),
                            ])),
                            Container(width: 0.5, color: cBorder),
                            Expanded(child: Row(children: [
                              Expanded(child: cell('${_editTaxRate}%', a: TextAlign.right, size: fs - 2.5)),
                              Container(width: 0.5, color: cBorder),
                              Expanded(child: cell('₹0', a: TextAlign.right, size: fs - 2.5)),
                            ])),
                            Container(width: 0.5, color: cBorder),
                            SizedBox(width: 32, child: cell('₹0', a: TextAlign.right, size: fs - 2.5)),
                          ]),
                          Container(height: 0.5, color: cBorder),
                          // Payment mode
                          Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            child: RichText(text: TextSpan(children: [
                              TextSpan(text: 'Payment Mode: ', style: TextStyle(fontSize: fs - 1.5, color: c88)),
                              TextSpan(text: 'Cash', style: TextStyle(fontSize: fs - 1.5, fontWeight: FontWeight.w700, color: c1d)),
                            ]))),
                        ])),
                        Container(width: 0.5, color: cBorder),
                        // Totals right column
                        Expanded(flex: 45, child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            totLine('Sub Total', '₹680.00'),
                            totLine('Tax ($_editTaxRate%)', '₹0.00'),
                            Container(height: 0.5, color: cBorder, margin: const EdgeInsets.symmetric(vertical: 3)),
                            totLine('Total', '$_editCurrencySymbol 680.00', bold: true),
                            const SizedBox(height: 4),
                            Text('Invoice Amount In Words:', style: TextStyle(fontSize: fs - 2, color: c55, fontWeight: FontWeight.w700)),
                            Text('Six Hundred Eighty only', style: TextStyle(fontSize: fs - 2.5, color: c88)),
                            const SizedBox(height: 3),
                            totLine('Received', '₹680.00'),
                            totLine('Balance', '₹0.00'),
                          ]),
                        )),
                      ]),
                    ),
                    Container(height: 0.5, color: cBorder),
                    // Footer
                    IntrinsicHeight(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Expanded(flex: 55, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          greyHeader('Description:'),
                          Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            child: Text(_editReceiptFooter.isNotEmpty ? _editReceiptFooter : 'Sale Description',
                              style: TextStyle(fontSize: fs - 2, color: c55))),
                          Container(height: 0.5, color: cBorder),
                          greyHeader('Bank Details:'),
                          Padding(padding: const EdgeInsets.all(6),
                            child: Row(children: [
                              Container(width: 30, height: 30, color: cGrey,
                                child: Center(child: Text('QR', style: TextStyle(fontSize: 7, color: c88)))),
                              const SizedBox(width: 6),
                              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('Bank Name: —', style: TextStyle(fontSize: fs - 2.5, color: c55)),
                                Text('Account No.: —', style: TextStyle(fontSize: fs - 2.5, color: c55)),
                                Text('IFSC Code: —', style: TextStyle(fontSize: fs - 2.5, color: c55)),
                              ]),
                            ])),
                        ])),
                        Container(width: 0.5, color: cBorder),
                        Expanded(flex: 45, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          greyHeader('Terms & Conditions:'),
                          Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            child: Text(_editStoreTerms.isNotEmpty ? _editStoreTerms : 'Thanks for doing business with us!',
                              style: TextStyle(fontSize: fs - 2, color: c55))),
                          Container(height: 0.5, color: cBorder),
                          greyHeader('For: ${_editStoreName.isNotEmpty ? _editStoreName : "Company"}:'),
                          Padding(padding: const EdgeInsets.all(6),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.center, children: [
                              Container(width: 40, height: 34, color: cGrey,
                                child: Center(child: Text('Image', style: TextStyle(fontSize: 7, color: c88)))),
                              const SizedBox(height: 3),
                              Text('Authorized Signatory', style: TextStyle(fontSize: fs - 2, color: c55)),
                            ])),
                        ])),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _settingsDropdownRow(String label, List<String> options, String value, ValueChanged<String?> onChanged) {
    // Guard: DropdownButton asserts if `value` isn't among `options`. Fall back
    // to the first option so a stale value can never red-screen the app.
    final safeValue = options.contains(value) ? value : (options.isNotEmpty ? options.first : null);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(children: [
        SizedBox(
          width: 130,
          child: Text(label, style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF1D1D1F))),
        ),
        Expanded(
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: safeValue,
              items: options.map((o) => DropdownMenuItem(value: o,
                  child: Text(o, style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF1D1D1F))))).toList(),
              onChanged: onChanged,
              alignment: Alignment.centerRight,
              isDense: true,
              style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF1D1D1F)),
            ),
          ),
        ),
      ]),
    );
  }

  // ── Account ──

  /// Profile — the Windows v1.27.0 layout: an identity card on top, then
  /// Business details as labelled rows. Sign Out stays here because the
  /// Account page it used to live on is gone from the sidebar.
  /// Profile — the Windows v1.27.0 design: an identity card, then one card
  /// per business detail, each with a coloured icon and its own bordered
  /// input. Sign Out lives here because the Account page it used to sit on
  /// is gone from the sidebar.
  Widget _profileRow(IconData icon, Color tint, String label,
      TextEditingController controller, ValueChanged<String> onChanged,
      {String? hint, TextInputType? keyboardType, int maxLines = 1}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E5EA)),
      ),
      child: Row(
        crossAxisAlignment:
            maxLines > 1 ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Padding(
            padding: EdgeInsets.only(top: maxLines > 1 ? 10 : 0),
            child: Icon(icon, size: 19, color: tint),
          ),
          const SizedBox(width: 14),
          Expanded(
            flex: 2,
            child: Padding(
              padding: EdgeInsets.only(top: maxLines > 1 ? 10 : 0),
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF1D1D1F))),
            ),
          ),
          const SizedBox(width: 16),
          // Proportional, not a fixed 420: the panel is narrower than that
          // at this window size and the row overflowed by 7px.
          Expanded(
            flex: 3,
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              keyboardType: keyboardType,
              maxLines: maxLines,
              style: GoogleFonts.inter(
                  fontSize: 13.5, color: const Color(0xFF1D1D1F)),
              decoration: InputDecoration(
                isDense: true,
                hintText: hint ?? label,
                hintStyle: GoogleFonts.inter(
                    fontSize: 13.5, color: const Color(0xFFB0B0B8)),
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 11),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: const BorderSide(color: Color(0xFFD8D8DC))),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: const BorderSide(color: Color(0xFFD8D8DC))),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide:
                        const BorderSide(color: AppColors.primary, width: 1.5)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Countries for the Nationality picker, ISO code first as on Windows.
  static const _countries = [
    ('IN', 'India'), ('AE', 'UAE'), ('SA', 'Saudi Arabia'),
    ('QA', 'Qatar'), ('KW', 'Kuwait'), ('OM', 'Oman'), ('BH', 'Bahrain'),
    ('SG', 'Singapore'), ('MY', 'Malaysia'), ('LK', 'Sri Lanka'),
    ('NP', 'Nepal'), ('BD', 'Bangladesh'), ('PK', 'Pakistan'),
    ('GB', 'United Kingdom'), ('US', 'United States'), ('CA', 'Canada'),
    ('AU', 'Australia'), ('NZ', 'New Zealand'), ('ZA', 'South Africa'),
    ('KE', 'Kenya'), ('NG', 'Nigeria'), ('DE', 'Germany'), ('FR', 'France'),
    ('IT', 'Italy'), ('ES', 'Spain'), ('NL', 'Netherlands'),
    ('JP', 'Japan'), ('CN', 'China'), ('BR', 'Brazil'),
  ];

  /// The GST state codes: the first two digits of every GSTIN issued in that
  /// state. Shown beside the name so the code on a bill can be checked.
  static const _gstStates = [
    ('01', 'Jammu & Kashmir'), ('02', 'Himachal Pradesh'), ('03', 'Punjab'),
    ('04', 'Chandigarh'), ('05', 'Uttarakhand'), ('06', 'Haryana'),
    ('07', 'Delhi'), ('08', 'Rajasthan'), ('09', 'Uttar Pradesh'),
    ('10', 'Bihar'), ('11', 'Sikkim'), ('12', 'Arunachal Pradesh'),
    ('13', 'Nagaland'), ('14', 'Manipur'), ('15', 'Mizoram'),
    ('16', 'Tripura'), ('17', 'Meghalaya'), ('18', 'Assam'),
    ('19', 'West Bengal'), ('20', 'Jharkhand'), ('21', 'Odisha'),
    ('22', 'Chhattisgarh'), ('23', 'Madhya Pradesh'), ('24', 'Gujarat'),
    ('26', 'Dadra & Nagar Haveli and Daman & Diu'), ('27', 'Maharashtra'),
    ('29', 'Karnataka'), ('30', 'Goa'), ('31', 'Lakshadweep'),
    ('32', 'Kerala'), ('33', 'Tamil Nadu'), ('34', 'Puducherry'),
    ('35', 'Andaman & Nicobar Islands'), ('36', 'Telangana'),
    ('37', 'Andhra Pradesh'), ('38', 'Ladakh'), ('97', 'Other Territory'),
  ];

  /// A Profile row whose value is picked from a list rather than typed.
  Widget _profilePickerRow(IconData icon, Color tint, String label,
      String value, String hint, List<(String, String)> options,
      ValueChanged<String> onPicked) {
    final code = options
        .where((o) => o.$2.toLowerCase() == value.trim().toLowerCase())
        .map((o) => o.$1)
        .firstOrNull;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E5EA)),
      ),
      child: Row(children: [
        Icon(icon, size: 19, color: tint),
        const SizedBox(width: 14),
        Expanded(
          flex: 2,
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF1D1D1F))),
        ),
        const SizedBox(width: 16),
        Expanded(
          flex: 3,
          child: PopupMenuButton<String>(
            tooltip: '',
            position: PopupMenuPosition.under,
            color: Colors.white,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10)),
            constraints: const BoxConstraints(maxHeight: 360, minWidth: 320),
            onSelected: onPicked,
            itemBuilder: (_) => [
              for (final (c, nm) in options)
                PopupMenuItem<String>(
                  value: nm,
                  height: 40,
                  child: Row(children: [
                    SizedBox(
                      width: 30,
                      child: Text(c,
                          style: GoogleFonts.inter(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textMuted)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(nm,
                          style: GoogleFonts.inter(
                              fontSize: 13,
                              color: const Color(0xFF1D1D1F))),
                    ),
                  ]),
                ),
            ],
            child: Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: const Color(0xFFD8D8DC)),
              ),
              child: Row(children: [
                if (code != null) ...[
                  Text(code,
                      style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textMuted)),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(value.trim().isEmpty ? hint : value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                          fontSize: 13.5,
                          color: value.trim().isEmpty
                              ? const Color(0xFFB0B0B8)
                              : const Color(0xFF1D1D1F))),
                ),
                const Icon(Icons.keyboard_arrow_down_rounded,
                    size: 18, color: Color(0xFF8E8E93)),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _profileSectionTitle(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 18, 0, 12),
        child: Text(text,
            style: GoogleFonts.manrope(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF1D1D1F))),
      );

  Widget _buildSettingsProfile() {
    final email = SupabaseService.currentUser?.email ?? '';
    final name =
        _editStoreName.trim().isEmpty ? 'BillCat' : _editStoreName.trim();
    const blue = Color(0xFF2563EB);
    const teal = Color(0xFF0D9488);
    const violet = Color(0xFF7C3AED);
    const slate = Color(0xFF475569);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Text('Profile',
              style: GoogleFonts.manrope(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF1D1D1F))),
        ),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE5E5EA)),
          ),
          child: Row(children: [
            // Tap to change the shop logo — the same file it prints on bills.
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () async {
                  final r = await FilePicker.platform
                      .pickFiles(type: FileType.image);
                  final picked = r?.files.single.path;
                  if (picked == null) return;
                  final copied =
                      await LocalDbService.copyImageToAppDir(picked);
                  setState(() => _editLogoPath = copied);
                },
                child: Stack(children: [
                  Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(31),
                    ),
                    clipBehavior: Clip.antiAlias,
                    alignment: Alignment.center,
                    child: _editLogoPath.isNotEmpty &&
                            File(_editLogoPath).existsSync()
                        ? Image.file(File(_editLogoPath),
                            width: 62, height: 62, fit: BoxFit.cover)
                        : Text(name[0].toUpperCase(),
                            style: GoogleFonts.manrope(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: Colors.white)),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border:
                            Border.all(color: const Color(0xFFD8D8DC)),
                      ),
                      child: const Icon(Icons.edit_outlined,
                          size: 12, color: Color(0xFF3C3C43)),
                    ),
                  ),
                ]),
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.manrope(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF1D1D1F))),
                  const SizedBox(height: 3),
                  Text(email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                          fontSize: 13.5, color: AppColors.textMuted)),
                ],
              ),
            ),
          ]),
        ),
        _profileSectionTitle('Business details'),
        _profileRow(Icons.storefront_outlined, blue, 'Business name', _pBizCtrl, (v) => _editStoreName = v),
        _profileRow(Icons.person_outline_rounded, slate, 'Owner name', _pOwnerCtrl, (v) => _editOwnerName = v),
        _profilePickerRow(Icons.flag_outlined, violet, 'Nationality',
            _editNationality, 'Select country', _countries,
            (v) => setState(() => _editNationality = v)),
        _profileRow(Icons.phone_outlined, teal, 'Phone number', _pPhoneCtrl, (v) => _editStorePhone = v,
            keyboardType: TextInputType.phone),
        _profileRow(Icons.alternate_email_rounded, blue, 'Email', _pEmailCtrl, (v) => _editStoreEmail = v,
            hint: 'Business email'),
        _profileRow(Icons.location_on_outlined, violet, 'Store address', _pAddrCtrl, (v) => _editStoreAddress = v,
            maxLines: 2),
        _profileRow(Icons.location_city_rounded, slate, 'City', _pCityCtrl, (v) => _editCity = v),
        _profileRow(Icons.markunread_mailbox_outlined, teal, 'Pincode', _pPinCtrl, (v) => _editPincode = v,
            keyboardType: TextInputType.number),
        _profilePickerRow(Icons.map_outlined, blue, 'State', _editStateName,
            'Select state', _gstStates,
            (v) => setState(() => _editStateName = v)),
        _profileRow(Icons.badge_outlined, slate, 'GSTIN', _pGstinCtrl, (v) => _editStoreGstin = v),
      ],
    );
  }


  Widget _settingsDividerLine() =>
      const Divider(height: 1, color: Color(0xFFE5E5EA));

  Widget _buildSettingsAccount() {
    final user = Supabase.instance.client.auth.currentUser;
    final email = user?.email ?? '';
    final name = user?.userMetadata?['full_name'] as String? ?? 'User';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _settingsPageTitle('Account', Icons.person_outline_rounded),
        const SizedBox(height: 24),
        _settingsCard([
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      name.isNotEmpty ? name[0].toUpperCase() : 'U',
                      style: GoogleFonts.manrope(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          style: GoogleFonts.inter(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF1D1D1F))),
                      Text(email,
                          style: GoogleFonts.inter(
                              fontSize: 13, color: const Color(0xFF6E6E73))),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ]),
        const SizedBox(height: 24),
        _settingsCard([
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: _manualCheckForUpdate,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    _isCheckingUpdate
                        ? const SizedBox(width: 18, height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.system_update_alt_rounded,
                            size: 18, color: Color(0xFF1D1D1F)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('Check for Updates',
                          style: GoogleFonts.inter(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: const Color(0xFF1D1D1F))),
                    ),
                    if (_updateInfo != null && !_updateDismissed)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1565C0),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text('v${_updateInfo!.version} available',
                            style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Colors.white)),
                      )
                    else
                      Text('v${_appVersion()}',
                          style: GoogleFonts.inter(
                              fontSize: 13, color: const Color(0xFF6E6E73))),
                  ],
                ),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        _settingsCard([
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () async {
                setState(() => _showSettings = false);
                await Future.delayed(const Duration(milliseconds: 200));
                await Supabase.instance.client.auth.signOut();
                if (mounted) {
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                    (route) => false,
                  );
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    const Icon(Icons.logout_rounded,
                        size: 18, color: Colors.red),
                    const SizedBox(width: 12),
                    Text('Sign Out',
                        style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: Colors.red)),
                  ],
                ),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        Center(
          child: Text('BillCat v${_appVersion()}',
              style: GoogleFonts.inter(
                  fontSize: 12, color: const Color(0xFF6E6E73))),
        ),
      ],
    );
  }

  Widget _buildSettingsSecurity() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _settingsPageTitle('Security', Icons.shield_outlined),
        const SizedBox(height: 24),
        _settingsSectionHeader('STAFF ACCESS CONTROL'),
        const SizedBox(height: 12),
        _settingsCard([
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              const Icon(Icons.admin_panel_settings_outlined, size: 18, color: Color(0xFF1D1D1F)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Enable Staff Mode',
                    style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500, color: const Color(0xFF1D1D1F))),
                const SizedBox(height: 2),
                Text('Hide Dashboard & Reports from staff. A passcode unlocks owner access.',
                    style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF6E6E73))),
              ])),
              Switch(
                value: _ownerLockEnabled,
                activeColor: AppColors.primary,
                onChanged: (val) async {
                  if (val) {
                    // Enabling — require a passcode first
                    if (_ownerPasscode.isEmpty) {
                      _showSetPasscodeDialog(isFirstTime: true, onSet: () async {
                        setState(() { _ownerLockEnabled = true; _isOwnerMode = true; });
                        await LocalDbService.saveSettings({'owner_lock_enabled': '1'});
                        ConnectivityService.instance.syncNow();
                      });
                    } else {
                      setState(() { _ownerLockEnabled = true; _isOwnerMode = true; });
                      await LocalDbService.saveSettings({'owner_lock_enabled': '1'});
                      ConnectivityService.instance.syncNow();
                    }
                  } else {
                    setState(() { _ownerLockEnabled = false; _isOwnerMode = false; });
                    await LocalDbService.saveSettings({'owner_lock_enabled': '0'});
                    ConnectivityService.instance.syncNow();
                  }
                },
              ),
            ]),
          ),
        ]),
        if (_ownerLockEnabled) ...[
          const SizedBox(height: 16),
          _settingsSectionHeader('OWNER PASSCODE'),
          const SizedBox(height: 12),
          _settingsCard([
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => _showSetPasscodeDialog(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(children: [
                    const Icon(Icons.pin_outlined, size: 18, color: Color(0xFF1D1D1F)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(_ownerPasscode.isEmpty ? 'Set Passcode' : 'Change Passcode',
                        style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500, color: const Color(0xFF1D1D1F)))),
                    Text(_ownerPasscode.isEmpty ? 'Not set' : '••••',
                        style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF6E6E73))),
                    const SizedBox(width: 6),
                    const Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFFAAAAAA)),
                  ]),
                ),
              ),
            ),
          ]),
        ],
      ],
    );
  }


  // ── WhatsApp Settings ──
  Widget _buildSettingsWhatsApp() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _settingsPageTitle('WhatsApp', Icons.chat_bubble_outline_rounded),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 16),
          child: Text(
            'Send e-bills to customers on WhatsApp. Works out of the box — no '
            'setup needed.',
            style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF6E6E73)),
          ),
        ),
        _settingsCard([
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Send e-bills via WhatsApp',
                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600,
                          color: _waUseApi ? AppColors.primary : AppColors.textDark)),
                  Text(
                      _waUseApi
                          ? 'ON — sent from BillCat\'s number, with your store name on every message.'
                          : 'OFF — opens WhatsApp with the bill ready to send. Works for any customer.',
                      style: GoogleFonts.inter(fontSize: 11, color: AppColors.textMuted)),
                ],
              )),
              Switch(
                value: _waUseApi,
                onChanged: (v) => setState(() => _waUseApi = v),
                activeTrackColor: AppColors.primary,
                activeThumbColor: Colors.white,
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        if (_waUseApi) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FFF4),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF34C759).withValues(alpha: 0.4)),
            ),
            child: Row(children: [
              const Icon(Icons.check_circle_rounded, size: 16, color: Color(0xFF1AAD56)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                    'Ready — bills send from BillCat\'s number',
                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFF1AAD56))),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          _settingsSectionHeader('CUSTOMER GROUP'),
          const SizedBox(height: 12),
          _settingsCard([
            _settingsTextField(
              'Group Link',
              _editWaGroupLink,
              (v) => _editWaGroupLink = v,
              keyboardType: TextInputType.url,
              hint: 'https://chat.whatsapp.com/...',
            ),
          ]),
          Padding(
            padding: const EdgeInsets.only(left: 2, top: 8),
            child: Text(
              'Paste your shop\'s WhatsApp group invite link. Customers see a '
              'Join Group button on their e-bill. Leave blank to hide it.',
              style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF6E6E73)),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }

  // ── Data Reset ──
  Widget _buildSettingsData() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _settingsPageTitle('Data', Icons.delete_sweep_outlined),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 24),
          child: Text(
            'Permanently delete data from this device and cloud. This cannot be undone.',
            style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF6E6E73)),
          ),
        ),
        _settingsSectionHeader('RESET OPTIONS'),
        const SizedBox(height: 12),
        _resetCard(
          icon: Icons.people_outline_rounded,
          title: 'Customer Data',
          subtitle: 'Delete all customers and credit balances',
          onTap: () => _confirmReset('Customer Data', _resetCustomers),
        ),
        const SizedBox(height: 10),
        _resetCard(
          icon: Icons.receipt_long_outlined,
          title: 'Sales',
          subtitle: 'Delete all transactions and billing history',
          onTap: () => _confirmReset('Sales', _resetSales),
        ),
        const SizedBox(height: 10),
        _resetCard(
          icon: Icons.inventory_2_outlined,
          title: 'Inventory',
          subtitle: 'Delete all products and categories',
          onTap: () => _confirmReset('Inventory', _resetInventory),
        ),
        const SizedBox(height: 24),
        _settingsSectionHeader('DANGER ZONE'),
        const SizedBox(height: 12),
        _resetCard(
          icon: Icons.warning_amber_rounded,
          title: 'Reset All Data',
          subtitle: 'Delete everything — customers, sales, and inventory',
          danger: true,
          onTap: () => _confirmReset('All Data', _resetAll),
        ),
      ],
    );
  }

  Widget _resetCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool danger = false,
  }) {
    final color = danger ? const Color(0xFFFF3B30) : const Color(0xFF1D1D1F);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: danger ? const Color(0xFFFF3B30).withValues(alpha: 0.3) : const Color(0xFFE5E5EA)),
        ),
        child: Row(children: [
          Container(
            width: 36, height: 36,
            decoration: BoxDecoration(
              color: (danger ? const Color(0xFFFF3B30) : AppColors.primary).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 18, color: danger ? const Color(0xFFFF3B30) : AppColors.primary),
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: color)),
            const SizedBox(height: 2),
            Text(subtitle, style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF8E8E93))),
          ])),
          Icon(Icons.chevron_right_rounded, size: 18, color: const Color(0xFFBDBDBD)),
        ]),
      ),
    );
  }

  void _confirmReset(String label, Future<void> Function() action) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Reset $label?', style: GoogleFonts.manrope(fontSize: 17, fontWeight: FontWeight.w700)),
        content: Text(
          'This will permanently delete all $label from this device and cloud. This action cannot be undone.',
          style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF6E6E73), height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: AppColors.primary)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await action();
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text('$label deleted successfully', style: GoogleFonts.inter(color: Colors.white)),
                backgroundColor: const Color(0xFF34C759),
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ));
              _loadDashboardData();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF3B30),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: Text('Delete', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Future<void> _resetCustomers() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    final db = await LocalDbService.db;
    await db.delete('customers');
    if (userId != null) {
      try {
        await Supabase.instance.client.from('customers').delete().eq('user_id', userId);
      } catch (_) {}
    }
  }

  Future<void> _resetSales() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    final db = await LocalDbService.db;
    await db.delete('transactions');
    if (userId != null) {
      try {
        await Supabase.instance.client.from('transactions').delete().eq('user_id', userId);
      } catch (_) {}
    }
  }

  Future<void> _resetInventory() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    final db = await LocalDbService.db;
    await db.delete('products');
    await db.delete('categories');
    if (userId != null) {
      try {
        await Supabase.instance.client.from('products').delete().eq('user_id', userId);
        await Supabase.instance.client.from('categories').delete().eq('user_id', userId);
      } catch (_) {}
    }
    setState(() => _products = List.from(_defaultProducts));
  }

  Future<void> _resetAll() async {
    await _resetCustomers();
    await _resetSales();
    await _resetInventory();
  }

  // ── Settings UI helpers ──

  Widget _settingsPageTitle(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppColors.primary),
        const SizedBox(width: 10),
        Text(title,
            style: GoogleFonts.manrope(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1D1D1F))),
      ],
    );
  }

  Widget _settingsSectionHeader(String text) => Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 6),
        child: Row(children: [
          Text(text,
              style: GoogleFonts.inter(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF8E8E93),
                  letterSpacing: 0.8)),
          const SizedBox(width: 8),
          Expanded(child: Container(height: 0.5, color: const Color(0xFFD8D8DC))),
        ]),
      );

  Widget _settingsCard(List<Widget> children) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE8E8ED), width: 0.5),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, 1)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );

  Widget _settingsDivider() => const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: Divider(height: 1, color: Color(0xFFF2F2F7)),
      );

  Widget _settingsTextField(
    String label,
    String value,
    ValueChanged<String> onChanged, {
    TextInputType? keyboardType,
    int maxLines = 1,
    bool obscureText = false,
    String? hint,
  }) {
    return Container(
      constraints: BoxConstraints(minHeight: maxLines > 1 ? 0 : 46),
      padding: EdgeInsets.symmetric(
          horizontal: 16, vertical: maxLines > 1 ? 12 : 0),
      child: Row(
        crossAxisAlignment:
            maxLines > 1 ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 140,
            child: Text(label,
                style: GoogleFonts.inter(
                    fontSize: 13.5, color: const Color(0xFF3C3C43))),
          ),
          Expanded(
            child: TextFormField(
              initialValue: value,
              onChanged: onChanged,
              keyboardType: keyboardType,
              maxLines: obscureText ? 1 : maxLines,
              obscureText: obscureText,
              style: GoogleFonts.inter(
                  fontSize: 13.5, color: const Color(0xFF1D1D1F)),
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: hint ?? label,
                hintStyle: GoogleFonts.inter(
                    fontSize: 13.5, color: const Color(0xFFC7C7CC)),
                isDense: true,
                contentPadding: maxLines > 1
                    ? const EdgeInsets.symmetric(vertical: 4)
                    : EdgeInsets.zero,
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  String _appVersion() => _currentVersion.isNotEmpty ? _currentVersion : '1.0.0';

  // ── Settings dialog (legacy — kept for reference) ─────────────────────────────────────────────

  void _showSettingsDialog() {
    String storeName = _storeName;
    String storeAddress = _storeAddress;
    String receiptFooter = _receiptFooter;
    String taxLabel = _taxLabel;
    String taxRate = _taxRateDisplay;
    String currencyCode = _currencyCode;
    String currencySymbol = _currencySymbol;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            width: 520,
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.settings_rounded,
                          size: 18, color: AppColors.primary),
                    ),
                    const SizedBox(width: 12),
                    Text('Settings',
                        style: GoogleFonts.manrope(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark)),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded, size: 20),
                      style: IconButton.styleFrom(
                          foregroundColor: AppColors.textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 20),

                // Store info
                _dialogSectionLabel('STORE INFORMATION'),
                const SizedBox(height: 14),
                _dialogField('Store Name', storeName,
                    (v) => setLocal(() => storeName = v)),
                const SizedBox(height: 12),
                _dialogField('Store Address', storeAddress,
                    (v) => setLocal(() => storeAddress = v)),
                const SizedBox(height: 12),
                _dialogField('Receipt Footer', receiptFooter,
                    (v) => setLocal(() => receiptFooter = v)),
                const SizedBox(height: 20),
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 20),

                // Tax config
                _dialogSectionLabel('TAX CONFIGURATION'),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                        child: _dialogField('Tax Label', taxLabel,
                            (v) => setLocal(() => taxLabel = v))),
                    const SizedBox(width: 12),
                    Expanded(
                        child: _dialogField('Tax Rate (%)', taxRate,
                            (v) => setLocal(() => taxRate = v),
                            keyboardType: TextInputType.number)),
                  ],
                ),
                const SizedBox(height: 20),
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 20),

                // Currency
                _dialogSectionLabel('CURRENCY'),
                const SizedBox(height: 14),
                GestureDetector(
                  onTap: () async {
                    final result = await _showCurrencyPicker(ctx, currencyCode);
                    if (result != null) {
                      setLocal(() {
                        currencyCode = result.code;
                        currencySymbol = result.symbol;
                      });
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceVariant,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Text(
                          _currencies.firstWhere((c) => c.code == currencyCode,
                              orElse: () => _currencies.first).flag,
                          style: const TextStyle(fontSize: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('$currencyCode  $currencySymbol',
                                  style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textDark)),
                              Text(_currencies.firstWhere((c) => c.code == currencyCode,
                                  orElse: () => _currencies.first).name,
                                  style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w300, color: AppColors.textMuted)),
                            ],
                          ),
                        ),
                        const Icon(Icons.unfold_more_rounded, size: 18, color: AppColors.textMuted),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 28),

                // Actions
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text('Cancel',
                          style: GoogleFonts.inter(
                              color: AppColors.textMuted,
                              fontWeight: FontWeight.w500)),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () {
                        setState(() {
                          _storeName =
                              storeName.trim().isEmpty ? 'BillCat Store' : storeName.trim();
                          _storeAddress = storeAddress.trim();
                          _receiptFooter = receiptFooter.trim();
                          _taxLabel =
                              taxLabel.trim().isEmpty ? 'VAT' : taxLabel.trim();
                          _taxRateDisplay =
                              taxRate.trim().isEmpty ? '0' : taxRate.trim();
                          _syncTaxRate();
                          _currencyCode = currencyCode;
                          _currencySymbol = currencySymbol;
                        });
                        Navigator.pop(ctx);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 12),
                      ),
                      child: Text('Save Changes',
                          style: GoogleFonts.inter(
                              fontWeight: FontWeight.w600, fontSize: 14)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dialogSectionLabel(String text) => Text(text,
      style: GoogleFonts.inter(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: AppColors.textMuted,
          letterSpacing: 1.0));

  Widget _dialogField(String label, String value, Function(String) onChanged,
      {TextInputType? keyboardType}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.textDark)),
        const SizedBox(height: 6),
        TextFormField(
          initialValue: value,
          onChanged: onChanged,
          keyboardType: keyboardType,
          style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
          decoration: InputDecoration(
            filled: true,
            fillColor: AppColors.surfaceVariant,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.border)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.border)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide:
                    const BorderSide(color: AppColors.primary, width: 1.5)),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            isDense: true,
          ),
        ),
      ],
    );
  }

  // ── Currency picker ──────────────────────────────────────────────────────────

  Future<_Currency?> _showCurrencyPicker(BuildContext ctx, String currentCode) {
    String query = '';
    return showDialog<_Currency>(
      context: ctx,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (dlgCtx, setLocal) {
          final filtered = query.isEmpty
              ? _currencies
              : _currencies.where((c) =>
                  c.name.toLowerCase().contains(query.toLowerCase()) ||
                  c.code.toLowerCase().contains(query.toLowerCase()) ||
                  c.symbol.contains(query)).toList();
          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: SizedBox(
              width: 420,
              height: 560,
              child: Column(
                children: [
                  // Header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 24, 16, 16),
                    child: Row(
                      children: [
                        Text('Select Currency',
                            style: GoogleFonts.manrope(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                        const Spacer(),
                        IconButton(
                          onPressed: () => Navigator.pop(dlgCtx),
                          icon: const Icon(Icons.close_rounded, size: 20),
                          style: IconButton.styleFrom(foregroundColor: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  // Search
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      onChanged: (v) => setLocal(() => query = v),
                      style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                      decoration: InputDecoration(
                        hintText: 'Search currency or code…',
                        hintStyle: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted, fontWeight: FontWeight.w300),
                        prefixIcon: const Icon(Icons.search_rounded, size: 18, color: AppColors.textMuted),
                        filled: true,
                        fillColor: AppColors.surfaceVariant,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
                        contentPadding: const EdgeInsets.symmetric(vertical: 10),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: AppColors.border),
                  // List
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: filtered.length,
                      itemBuilder: (_, i) {
                        final c = filtered[i];
                        final selected = c.code == currentCode;
                        return InkWell(
                          onTap: () => Navigator.pop(dlgCtx, c),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                            color: selected ? AppColors.primary.withValues(alpha: 0.05) : null,
                            child: Row(
                              children: [
                                Text(c.flag, style: const TextStyle(fontSize: 22)),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(c.name,
                                          style: GoogleFonts.inter(fontSize: 13, fontWeight: selected ? FontWeight.w600 : FontWeight.w400, color: AppColors.textDark)),
                                      Text(c.code,
                                          style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w300, color: AppColors.textMuted)),
                                    ],
                                  ),
                                ),
                                Text(c.symbol,
                                    style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: selected ? AppColors.primary : AppColors.textMuted)),
                                if (selected) ...[
                                  const SizedBox(width: 8),
                                  const Icon(Icons.check_circle_rounded, size: 16, color: AppColors.primary),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ── Printer dialog ───────────────────────────────────────────────────────────

  void _showPrinterDialog() async {
    if (!mounted) return;
    // Open dialog immediately — load printers in the background
    List<Printer> systemPrinters = [];

    Printer? selPrinter = _activePrinter;
    bool isPdfExport = _selectedPrinter == 'PDF Export';
    String paper = _paperSize;
    // Map stored paper size to Thermal/Regular
    bool isThermal = !['A4', 'A5'].contains(paper);
    // Thermal defaults to 80mm (3 inch) unless a thermal size is already set.
    if (isThermal && !['2 inch', '3 inch', '4 inch'].contains(paper)) paper = '3 inch';
    bool autoCut = _thermalAutoCut;
    final printerListCtrl = ScrollController();
    // The UPI ID printed as the bill QR, chosen from the saved ones; empty
    // = None (no QR on the bill).
    final upiList = <String>[
      ..._upiIds,
      if (_storeUpiId.trim().isNotEmpty && !_upiIds.contains(_storeUpiId.trim()))
        _storeUpiId.trim(),
    ];
    var chosenUpi = _printUpiQr ? _storeUpiId.trim() : '';
    final addUpiCtrl = TextEditingController();
    var addingUpi = false;

    Widget printerRow(String name, {bool selected = false, required VoidCallback onTap, IconData icon = Icons.print_rounded, (String, bool)? status}) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary.withValues(alpha: 0.05) : AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: selected ? AppColors.primary : AppColors.border),
          ),
          child: Row(children: [
            Icon(
              selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
              size: 18,
              color: selected ? AppColors.primary : AppColors.textMuted,
            ),
            const SizedBox(width: 10),
            Icon(icon, size: 15, color: selected ? AppColors.primary : AppColors.textMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? AppColors.primary : AppColors.textDark)),
            ),
            // What CUPS reports for this queue right now.
            if (status != null) ...[
              const SizedBox(width: 8),
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: status.$2 ? AppColors.success : AppColors.textMuted,
                ),
              ),
              const SizedBox(width: 6),
              Text(status.$1,
                  style: GoogleFonts.inter(
                      fontSize: 11.5, color: AppColors.textMuted)),
            ],
          ]),
        ),
      );
    }

    bool _loadingPrinters = true;
    var printerStates = <String, String>{};

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          if (_loadingPrinters) {
            _loadingPrinters = false;
            Future(() async {
              try {
                final printers = await Printing.listPrinters()
                    .timeout(const Duration(seconds: 5));
                final states = await _cupsPrinterStates();
                if (ctx.mounted) {
                  setLocal(() {
                    systemPrinters = printers;
                    printerStates = states;
                  });
                }
              } catch (_) {
                if (ctx.mounted) setLocal(() {});
              }
            });
          }
          return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            width: 440,
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      width: 36, height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.print_rounded, size: 18, color: AppColors.primary),
                    ),
                    const SizedBox(width: 12),
                    Text('Printer Settings',
                        style: GoogleFonts.manrope(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded, size: 20),
                      style: IconButton.styleFrom(foregroundColor: AppColors.textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 20),

                // Printer list
                _dialogSectionLabel('SELECT PRINTER'),
                const SizedBox(height: 10),

                if (systemPrinters.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(children: [
                      const Icon(Icons.info_outline_rounded, size: 16, color: AppColors.textMuted),
                      const SizedBox(width: 8),
                      Text('No printers found. Add one in System Settings.',
                          style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted)),
                    ]),
                  )
                else
                  // A fixed-height list that scrolls, about three printers
                  // tall: a Mac with many print queues (PDF, Fax, AirPrint…)
                  // used to push Save off the bottom of the window.
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 200),
                    child: Scrollbar(
                      controller: printerListCtrl,
                      thumbVisibility: systemPrinters.length > 3,
                      child: ListView(
                        controller: printerListCtrl,
                        shrinkWrap: true,
                        padding: EdgeInsets.only(
                            right: systemPrinters.length > 3 ? 10 : 0),
                        children: [
                          for (final p in systemPrinters)
                            printerRow(
                              p.name,
                              selected:
                                  !isPdfExport && selPrinter?.url == p.url,
                              icon: Icons.print_rounded,
                              status: _printerStatusLabel(
                                  p.name, printerStates),
                              onTap: () => setLocal(() {
                                selPrinter = p;
                                isPdfExport = false;
                                // Auto-switch to Thermal when the name looks
                                // like an 80mm receipt printer.
                                if (_looksThermal(p.name)) {
                                  isThermal = true;
                                  paper = '3 inch';
                                }
                              }),
                            ),
                        ],
                      ),
                    ),
                  ),

                const SizedBox(height: 20),
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 20),

                // Printer type
                _dialogSectionLabel('PRINTER TYPE'),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: GestureDetector(
                    onTap: () => setLocal(() { isThermal = false; paper = 'A4'; }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: !isThermal ? AppColors.primary : AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: !isThermal ? AppColors.primary : AppColors.border),
                      ),
                      child: Column(children: [
                        Icon(Icons.print_rounded, size: 20, color: !isThermal ? Colors.white : AppColors.textMuted),
                        const SizedBox(height: 6),
                        Text('Regular', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: !isThermal ? Colors.white : AppColors.textMuted)),
                        Text('A4 / A5', style: GoogleFonts.inter(fontSize: 10, color: !isThermal ? Colors.white.withValues(alpha: 0.8) : AppColors.textMuted)),
                      ]),
                    ),
                  )),
                  const SizedBox(width: 10),
                  Expanded(child: GestureDetector(
                    onTap: () => setLocal(() { isThermal = true; paper = ['2 inch','3 inch','4 inch'].contains(paper) ? paper : '3 inch'; }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: isThermal ? AppColors.primary : AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: isThermal ? AppColors.primary : AppColors.border),
                      ),
                      child: Column(children: [
                        Icon(Icons.receipt_long_rounded, size: 20, color: isThermal ? Colors.white : AppColors.textMuted),
                        const SizedBox(height: 6),
                        Text('Thermal', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: isThermal ? Colors.white : AppColors.textMuted)),
                        Text('80mm roll', style: GoogleFonts.inter(fontSize: 10, color: isThermal ? Colors.white.withValues(alpha: 0.8) : AppColors.textMuted)),
                      ]),
                    ),
                  )),
                ]),

                // Thermal-only: paper width + auto-cut (for ESC/POS reliability)
                if (isThermal) ...[
                  const SizedBox(height: 16),
                  _dialogSectionLabel('PAPER WIDTH'),
                  const SizedBox(height: 10),
                  Row(children: [
                    for (final w in const [('2 inch', '58mm'), ('3 inch', '80mm'), ('4 inch', '112mm')]) ...[
                      Expanded(child: GestureDetector(
                        onTap: () => setLocal(() => paper = w.$1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: paper == w.$1 ? AppColors.primary : AppColors.surfaceVariant,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: paper == w.$1 ? AppColors.primary : AppColors.border),
                          ),
                          child: Center(child: Text(w.$2, style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600,
                              color: paper == w.$1 ? Colors.white : AppColors.textMuted))),
                        ),
                      )),
                      if (w.$1 != '4 inch') const SizedBox(width: 8),
                    ],
                  ]),
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: () => setLocal(() => autoCut = !autoCut),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: autoCut ? AppColors.primary : AppColors.border),
                      ),
                      child: Row(children: [
                        Icon(Icons.content_cut_rounded, size: 16, color: autoCut ? AppColors.primary : AppColors.textMuted),
                        const SizedBox(width: 10),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Auto-cut paper', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600,
                              color: autoCut ? AppColors.primary : AppColors.textMuted)),
                          Text('Turn off if your printer has no cutter',
                              style: GoogleFonts.inter(fontSize: 11, color: AppColors.textMuted)),
                        ])),
                        Switch(
                          value: autoCut,
                          onChanged: (v) => setLocal(() => autoCut = v),
                          activeTrackColor: AppColors.primary,
                          activeThumbColor: Colors.white,
                        ),
                      ]),
                    ),
                  ),
                ],

                const SizedBox(height: 24),

                // Actions

                const SizedBox(height: 20),
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 20),

                // Which UPI ID the bill's pay-by-UPI QR uses, picked from the
                // shop's saved IDs; None prints no QR. The receipt already
                // skips the QR when the ID is empty, so nothing in the print
                // pipeline changes.
                _dialogSectionLabel('UPI ID ON BILL'),
                const SizedBox(height: 10),
                Builder(
                  builder: (bctx) {
                    void addTyped() {
                      final id = addUpiCtrl.text.trim();
                      // A UPI ID is name@bank: one @, nothing blank.
                      if (!RegExp(r'^[\w.\-]+@[\w.\-]+$').hasMatch(id)) {
                        _showToast('Enter a UPI ID like name@bank',
                            isError: true);
                        return;
                      }
                      setLocal(() {
                        if (!upiList.contains(id)) upiList.add(id);
                        chosenUpi = id;
                        addingUpi = false;
                        addUpiCtrl.clear();
                      });
                    }

                    if (addingUpi) {
                      return Row(children: [
                        Expanded(
                          child: TextField(
                            controller: addUpiCtrl,
                            autofocus: true,
                            style: GoogleFonts.inter(fontSize: 13),
                            onSubmitted: (_) => addTyped(),
                            decoration:
                                _dlgInputDecor('New UPI ID, e.g. name@bank'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () => setLocal(() => addingUpi = false),
                          child: Text('Cancel',
                              style: GoogleFonts.inter(
                                  fontSize: 13, color: AppColors.textMuted)),
                        ),
                        ElevatedButton(
                          onPressed: addTyped,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                          ),
                          child: Text('Add',
                              style: GoogleFonts.inter(fontSize: 13)),
                        ),
                      ]);
                    }

                    return PopupMenuButton<String>(
                      tooltip: '',
                      position: PopupMenuPosition.under,
                      constraints:
                          const BoxConstraints(minWidth: 360, maxWidth: 360),
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      onSelected: (v) => setLocal(() {
                        if (v == '\u0001add') {
                          addingUpi = true;
                        } else {
                          chosenUpi = v;
                        }
                      }),
                      itemBuilder: (_) => [
                        for (final v in ['', ...upiList])
                          PopupMenuItem<String>(
                            value: v,
                            height: 44,
                            child: Row(children: [
                              Icon(
                                chosenUpi == v
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_unchecked,
                                size: 16,
                                color: chosenUpi == v
                                    ? AppColors.primary
                                    : AppColors.textMuted,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                    v.isEmpty ? 'None — no QR on bill' : v,
                                    style: GoogleFonts.inter(
                                        fontSize: 13,
                                        color: AppColors.textDark)),
                              ),
                              // A saved ID can be removed while not in use.
                              if (v.isNotEmpty && chosenUpi != v)
                                InkWell(
                                  onTap: () {
                                    Navigator.pop(bctx);
                                    setLocal(() => upiList.remove(v));
                                  },
                                  child: const Padding(
                                    padding: EdgeInsets.all(4),
                                    child: Icon(Icons.close_rounded,
                                        size: 15, color: AppColors.textMuted),
                                  ),
                                ),
                            ]),
                          ),
                        PopupMenuItem<String>(
                          value: '\u0001add',
                          height: 44,
                          child: Row(children: [
                            const Icon(Icons.add_rounded,
                                size: 16, color: AppColors.accentBlue),
                            const SizedBox(width: 10),
                            Text('Add UPI ID',
                                style: GoogleFonts.inter(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.accentBlue)),
                          ]),
                        ),
                      ],
                      child: Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(children: [
                          Icon(Icons.qr_code_2_rounded,
                              size: 18,
                              color: chosenUpi.isEmpty
                                  ? AppColors.textMuted
                                  : AppColors.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                                chosenUpi.isEmpty
                                    ? 'None — no QR on bill'
                                    : chosenUpi,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: chosenUpi.isEmpty
                                        ? AppColors.textMuted
                                        : AppColors.textDark)),
                          ),
                          const Icon(Icons.keyboard_arrow_down_rounded,
                              size: 18, color: AppColors.textMuted),
                        ]),
                      ),
                    );
                  },
                ),

                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          // Reflect the dialog's current cutter choice in the test.
                          _thermalAutoCut = autoCut;
                          // Print straight to the printer selected above (in the
                          // chosen Regular/Thermal format); only fall back to the
                          // PDF/Preview path when "PDF Export" is the choice.
                          if (isPdfExport || selPrinter == null) {
                            _printRecord(_testReceipt(), paperSize: paper);
                          } else {
                            _printRecord(_testReceipt(), paperSize: paper,
                                toPrinter: true, printerNameOverride: selPrinter!.name);
                          }
                        },
                        icon: const Icon(Icons.print_outlined, size: 16),
                        label: Text('Print Test Page',
                            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500)),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: const BorderSide(color: AppColors.border),
                          foregroundColor: AppColors.textDark,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          final printerName = isPdfExport
                              ? 'PDF Export'
                              : (selPrinter?.name ?? 'System Default');
                          setState(() {
                            _activePrinter = selPrinter;
                            _selectedPrinter = printerName;
                            _paperSize = paper;
                            _thermalAutoCut = autoCut;
                            _upiIds = List<String>.from(upiList);
                            _storeUpiId = chosenUpi;
                            _printUpiQr = chosenUpi.isNotEmpty;
                          });
                          LocalDbService.saveSettings({
                            'selected_printer': printerName,
                            'paper_size': paper,
                            'thermal_auto_cut': autoCut ? '1' : '0',
                            'store_upi_id': chosenUpi,
                            'print_upi_qr': chosenUpi.isNotEmpty ? '1' : '0',
                            'upi_ids': dart_convert.jsonEncode(upiList),
                          });
                          Navigator.pop(ctx);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: Text('Save',
                            style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 14)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
        },
      ),
    );
  }

  // ── Dialogs ──────────────────────────────────────────────────────────────────

  void _confirmLogout(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16)),
        title: Text('Logout',
            style: GoogleFonts.manrope(
                fontWeight: FontWeight.w700)),
        content: Text('Are you sure you want to logout?',
            style: GoogleFonts.inter(
                color: AppColors.textMuted, fontSize: 14)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel',
                style: GoogleFonts.inter(
                    color: AppColors.textMuted)),
          ),
          ElevatedButton(
            onPressed: () async {
              await LocalDbService.clearAll();
              await SupabaseService.signOut();
              if (!context.mounted) return;
              Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const LoginScreen()),
                  (r) => false);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('Logout',
                style: GoogleFonts.inter(
                    color: Colors.white,
                    fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  void _confirmClear(BuildContext context, CartProvider cart) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16)),
        title: Text('Clear Bill',
            style: GoogleFonts.manrope(
                fontWeight: FontWeight.w700)),
        content: Text('Remove all items from the current bill?',
            style: GoogleFonts.inter(
                color: AppColors.textMuted, fontSize: 14)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancel',
                  style: GoogleFonts.inter(
                      color: AppColors.textMuted))),
          ElevatedButton(
            onPressed: () {
              cart.clearCart();
              _hybridCashCtrl.clear();
              _hybridUpiCtrl.clear();
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('Clear',
                style: GoogleFonts.inter(
                    color: Colors.white,
                    fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  // ── Print helpers ────────────────────────────────────────────────────────────

  TransactionRecord _snapshotCart(CartProvider cart,
          {String? invoiceNumber, String? transactionId, bool gstBilled = true}) => TransactionRecord(
        id: transactionId ?? DateTime.now().millisecondsSinceEpoch.toString(),
        customerName: cart.customerName.isEmpty ? null : cart.customerName,
        customerPhone: cart.customerPhone.isEmpty ? null : cart.customerPhone,
        items: cart.items
            .map((i) => TransactionItem(
                  productId: i.product.id,
                  productName: i.variant != null ? '${i.product.name} (${i.variant!.name})' : i.product.name,
                  price: i.unitPrice,
                  quantity: i.quantity,
                  description: i.product.description,
                ))
            .toList(),
        subtotal: cart.subtotal,
        discountAmount: cart.discountAmount,
        taxAmount: cart.taxAmount,
        total: cart.total,
        // Receipts print this verbatim, so a hybrid bill must carry its
        // split here too — otherwise the customer's copy just says "hybrid".
        paymentMethod: _hybridPaymentLabel(cart) ?? cart.paymentMethod.name,
        createdAt: DateTime.now(),
        invoiceNumber: invoiceNumber,
        gstBilled: gstBilled,
      );

  void _printCurrentBill(CartProvider cart, {String docType = 'Invoice', bool toPrinter = false}) =>
      _printRecord(_snapshotCart(cart), docType: docType, toPrinter: toPrinter);

  void _showPrintBillDialog(CartProvider cart) {
    bool sendToPrinter = _lastPrintToPrinter;
    bool sendWhatsApp = _lastPrintWhatsApp;
    String docType = _lastPrintDocType;
    final phoneCtrl = TextEditingController(text: cart.customerPhone);

    _printBillDialogOpen = true;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          // One path to printing, shared by the button and by Enter, so the
          // two can never drift apart.
          void doPrintConfirm() {
            final txId = _queuedTransactionId.isNotEmpty
                ? _queuedTransactionId
                : Uuid().v4();
            final snapshot = _snapshotCart(cart, transactionId: txId);
            // Remember the choices so the dialog reopens the same way
            _lastPrintDocType = docType;
            _lastPrintToPrinter = sendToPrinter;
            _lastPrintWhatsApp = sendWhatsApp;
            LocalDbService.saveSettings({
              'print_doc_type': docType,
              'print_to_printer': sendToPrinter ? '1' : '0',
              'print_via_whatsapp': sendWhatsApp ? '1' : '0',
            });
            Navigator.pop(ctx);
            if (sendToPrinter) {
              _printCurrentBill(cart, docType: docType, toPrinter: true);
            }
            if (sendWhatsApp) {
              _sendInvoiceViaWhatsApp(snapshot, phoneCtrl.text.trim(),
                  docType: docType);
            }
          }

          // Enter runs the same function, from _handleHardwareKey, which is
          // the only place that can tell the cashier's Enter from the
          // scanner's. Re-pointed each rebuild so it carries the current
          // switches.
          _dialogEnterAction = doPrintConfirm;

          return CallbackShortcuts(
          // Enter never acts from inside the dialog: it is handled once, in
          // _handleHardwareKey, so a scanner's Enter can be refused. Binding
          // it to nothing here keeps a focused control from firing it twice.
          bindings: {
            const SingleActivator(LogicalKeyboardKey.enter): () {},
            const SingleActivator(LogicalKeyboardKey.numpadEnter): () {},
          },
          child: Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            width: 380,
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Container(
                    width: 36, height: 36,
                    decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.picture_as_pdf_rounded, size: 18, color: AppColors.primary),
                  ),
                  const SizedBox(width: 12),
                  Text('Print Bill', style: GoogleFonts.manrope(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, size: 20),
                    style: IconButton.styleFrom(foregroundColor: AppColors.textMuted),
                  ),
                ]),
                const SizedBox(height: 20),
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 16),
                // Document type selector
                Row(children: [
                  Expanded(child: GestureDetector(
                    onTap: () => setLocal(() => docType = 'Invoice'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: docType == 'Invoice' ? AppColors.primary : AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: docType == 'Invoice' ? AppColors.primary : AppColors.border),
                      ),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.receipt_long_rounded, size: 14,
                            color: docType == 'Invoice' ? Colors.white : AppColors.textMuted),
                        const SizedBox(width: 6),
                        Text('Invoice', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600,
                            color: docType == 'Invoice' ? Colors.white : AppColors.textMuted)),
                      ]),
                    ),
                  )),
                  const SizedBox(width: 8),
                  Expanded(child: GestureDetector(
                    onTap: () => setLocal(() => docType = 'Quotation'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: docType == 'Quotation' ? AppColors.primary : AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: docType == 'Quotation' ? AppColors.primary : AppColors.border),
                      ),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.description_outlined, size: 14,
                            color: docType == 'Quotation' ? Colors.white : AppColors.textMuted),
                        const SizedBox(width: 6),
                        Text('Quotation', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600,
                            color: docType == 'Quotation' ? Colors.white : AppColors.textMuted)),
                      ]),
                    ),
                  )),
                ]),
                const SizedBox(height: 12),
                // Printer toggle
                InkWell(
                  onTap: () => setLocal(() => sendToPrinter = !sendToPrinter),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: sendToPrinter
                          ? AppColors.primary.withValues(alpha: 0.08)
                          : AppColors.surfaceVariant,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: sendToPrinter ? AppColors.primary : AppColors.border,
                      ),
                    ),
                    child: Row(children: [
                      Icon(Icons.print_rounded, size: 16,
                          color: sendToPrinter ? AppColors.primary : AppColors.textMuted),
                      const SizedBox(width: 10),
                      Expanded(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Send to Printer',
                              style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600,
                                  color: sendToPrinter ? AppColors.primary : AppColors.textMuted)),
                          Text('Sends directly to default printer',
                              style: GoogleFonts.inter(fontSize: 11, color: AppColors.textMuted)),
                        ],
                      )),
                      Switch(
                        value: sendToPrinter,
                        onChanged: (v) => setLocal(() => sendToPrinter = v),
                        activeTrackColor: AppColors.primary,
                        activeThumbColor: Colors.white,
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: () => setLocal(() => sendWhatsApp = !sendWhatsApp),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: sendWhatsApp
                          ? const Color(0xFF25D366).withValues(alpha: 0.08)
                          : AppColors.surfaceVariant,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: sendWhatsApp ? const Color(0xFF25D366) : AppColors.border,
                      ),
                    ),
                    child: Row(children: [
                      Icon(Icons.chat_bubble_outline_rounded, size: 16,
                          color: sendWhatsApp ? const Color(0xFF1AAD56) : AppColors.textMuted),
                      const SizedBox(width: 10),
                      Expanded(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Send via WhatsApp',
                              style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600,
                                  color: sendWhatsApp ? const Color(0xFF1AAD56) : AppColors.textMuted)),
                          Text('Opens WhatsApp Web with invoice',
                              style: GoogleFonts.inter(fontSize: 11, color: AppColors.textMuted)),
                        ],
                      )),
                      Switch(
                        value: sendWhatsApp,
                        onChanged: (v) => setLocal(() => sendWhatsApp = v),
                        activeTrackColor: const Color(0xFF25D366),
                        activeThumbColor: Colors.white,
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 20),
                Row(children: [
                  Expanded(child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: const BorderSide(color: AppColors.border),
                      foregroundColor: AppColors.textDark,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text('Cancel', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500)),
                  )),
                  const SizedBox(width: 10),
                  // Out of the focus order on purpose: a barcode scanner ends
                  // every scan with Enter, and a focused Confirm would print
                  // and close the bill on that stray keystroke.
                  Expanded(child: ExcludeFocus(child: ElevatedButton.icon(
                    onPressed: () {
                      doPrintConfirm();
                    },
                    icon: sendToPrinter ? const Icon(Icons.print_rounded, size: 15) : const SizedBox.shrink(),
                    label: Text(sendToPrinter ? 'Print' : 'Confirm',
                        style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ))),
                ]),
              ],
            ),
          ),
        ),
        );
        },
      ),
    ).whenComplete(() {
      _printBillDialogOpen = false;
      _dialogEnterAction = null;
    });
  }

  /// Opens the inline Custom Product row in the cart and puts the cursor in
  /// its name field — what the CUSTOM PRODUCT button does, for Shift + '+'.
  void _startCustomProduct() {
    setState(() {
      _addingCustomProduct = true;
      _customQty = 1;
      _customNameCtrl.clear();
      _customPriceCtrl.clear();
    });
    Future.microtask(() => _customNameFocus.requestFocus());
  }

  /// Everything the Confirm Payment button does, so Option+X can run the
  /// identical path without showing the dialog. [paid] is what the customer
  /// handed over; anything short of the total is recorded as credit.
  Future<void> _finalizeCheckout(CartProvider cart,
      {required double paid,
      required bool sendWa,
      bool gstBilled = true}) async {
    final total = cart.total;
    // One series with the Windows till: the next number in INV/<fy>/<seq>,
    // read back from the bills already stored. Not the pre-allocated
    // _queuedInvoiceNo, which cannot know what other devices have issued.
    // A bill not raised under GST takes the separate 'INV/0001' run, so the
    // GST series stays gapless for the return.
    final invNum = gstBilled
        ? await LocalDbService.nextInvoiceNumber()
        : await LocalDbService.nextNonGstInvoiceNumber();
    final txId = _queuedTransactionId.isNotEmpty ? _queuedTransactionId : Uuid().v4();
    final snapshot = _snapshotCart(cart,
        invoiceNumber: invNum, transactionId: txId, gstBilled: gstBilled);
    final phone = cart.customerPhone;
    final creditDue = (total - paid).clamp(0.0, total);
    await cart.checkout(
        invoiceNumber: invNum,
        transactionId: txId,
        gstBilled: gstBilled,
        // Whoever the counter has picked; '' credits the bill to nobody.
        salesperson: _salesperson,
        paymentLabel: _hybridPaymentLabel(cart) ??
            // Part-paid bills: note what was actually collected so the Cash vs
            // Bank box doesn't count the unpaid half as notes in the drawer.
            (creditDue > 0
                ? '${cart.paymentMethod.name} '
                    '(paid ${(total - creditDue).toStringAsFixed(2)}, '
                    'due ${creditDue.toStringAsFixed(2)})'
                : null));
    _hybridCashCtrl.clear();
    _hybridUpiCtrl.clear();
    // Don't leave HYBRID selected for the next customer: an unnoticed empty
    // split would book the whole bill as cash.
    cart.setPaymentMethod(PaymentMethod.cash);
    if (creditDue > 0 && phone.isNotEmpty) {
      await LocalDbService.addCreditToCustomer(phone, creditDue);
    }
    await ConnectivityService.instance.syncNow();
    _refreshQueuedInvoiceNo();
    _customerNameCtrl.clear();
    _customerPhoneCtrl.clear();
    _loadProducts();
    _loadDashboardData();
    if (!context.mounted) return;
    if (creditDue > 0) {
      _showToast('Bill closed · $_currencySymbol${creditDue.toStringAsFixed(2)} credit recorded');
    } else {
      _showToast('Payment successful!');
    }
    if (_autoPrint) {
      await _printRecord(snapshot);
    }
    _autoSavePdf(snapshot);
    if (sendWa) {
      _sendInvoiceViaWhatsApp(snapshot, phone);
    }
  }

  /// Option+X: prints exactly what the Print Bill dialog is set to do, then
  /// confirms the whole bill as paid in full — no Print Bill dialog, no
  /// Confirm Payment dialog.
  Future<void> _printThenCloseBill(CartProvider cart) async {
    final hybridError = _hybridSplitError(cart);
    if (hybridError != null) {
      _showToast(hybridError, isError: true);
      return;
    }
    final txId =
        _queuedTransactionId.isNotEmpty ? _queuedTransactionId : Uuid().v4();
    final snapshot = _snapshotCart(cart, transactionId: txId);
    final docType = _lastPrintDocType;
    // Nothing ticked in Print Bill still prints to the printer — the whole
    // point of the shortcut is to print, and silence would look broken.
    final toPrinter = _lastPrintToPrinter || !_lastPrintWhatsApp;
    if (toPrinter) {
      _printCurrentBill(cart, docType: docType, toPrinter: true);
    }
    if (_lastPrintWhatsApp) {
      _sendInvoiceViaWhatsApp(snapshot, cart.customerPhone.trim(),
          docType: docType);
    }
    // Paid in full: sendWa is false because the print step above already
    // handled WhatsApp if it was selected.
    await _finalizeCheckout(cart, paid: cart.total, sendWa: false);
  }

  void _clearPrintingState() {
    _printSafetyTimer?.cancel();
    _printSafetyTimer = null;
    if (mounted && _isPrinting) setState(() => _isPrinting = false);
  }

  // ── CUPS printing — basic principle: resolve queue → raw bytes → verify ──
  //
  // Every thermal receipt printer speaks ESC/POS, so the one reliable
  // pipeline for all makes is: find a queue that really exists, hand it the
  // raw bytes (bypassing whatever driver the queue happens to have), then
  // confirm the job left the queue — lpr exits 0 even when the printer is
  // unplugged, so success must be verified, not assumed.

  Future<List<String>> _cupsQueues() async {
    try {
      final res = await Process.run(
        '/usr/bin/lpstat',
        ['-e'],
      ).timeout(const Duration(seconds: 5));
      if (res.exitCode != 0) return const [];
      return (res.stdout as String)
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// What CUPS actually reports for each queue, keyed by queue name.
  ///
  /// Read-only. `lpstat -l -p` gives each queue's state line AND its
  /// "Alerts:" line, which is where the truth lives: a queue whose printer
  /// is switched off still reads "is idle", but carries
  /// `Alerts: offline-report`. The printing package's isAvailable only says
  /// the queue exists, which is why everything used to read Ready.
  Future<Map<String, String>> _cupsPrinterStates() async {
    try {
      final res = await Process.run('/usr/bin/lpstat', ['-l', '-p'])
          .timeout(const Duration(seconds: 5));
      if (res.exitCode != 0) return const {};
      final out = <String, String>{};
      String? current;
      for (final raw in (res.stdout as String).split('\n')) {
        if (raw.trim().isEmpty) continue;
        final indented = raw.startsWith('\t') || raw.startsWith(' ');
        if (!indented) {
          final m =
              RegExp(r'^printer\s+(\S+)\s+(.*)$').firstMatch(raw.trim());
          if (m != null) {
            current = m.group(1);
            out[current!] = m.group(2)!.toLowerCase();
          } else {
            current = null;
          }
          continue;
        }
        // Only the alerts matter; the rest of -l is description and defaults.
        final t = raw.trim().toLowerCase();
        if (current != null && t.startsWith('alerts:')) {
          out[current] = '${out[current]} ${t.substring(7).trim()}';
        }
      }
      return out;
    } catch (_) {
      return const {};
    }
  }

  /// Turns a CUPS state line into what the dialog shows.
  /// Returns null when CUPS said nothing about this printer.
  (String, bool)? _printerStatusLabel(
      String displayName, Map<String, String> states) {
    if (states.isEmpty) return null;
    final q = _matchQueue(displayName, states.keys.toList());
    final line = q == null ? null : states[q];
    if (line == null) return null;
    // The alert wins over the queue state: an offline printer's queue still
    // calls itself idle.
    if (line.contains('offline-report') ||
        line.contains('not responding') ||
        line.contains('unable to') ||
        line.contains('waiting for printer')) {
      return ('Not connected', false);
    }
    if (line.contains('media-empty') || line.contains('media-jam')) {
      return ('Check paper', false);
    }
    if (line.contains('disabled') || line.contains('stopped')) {
      return ('Paused', false);
    }
    if (line.contains('now printing')) return ('Printing', true);
    if (line.contains('idle')) return ('Ready', true);
    return ('Unknown', false);
  }

  /// Resolves a printer's display name to its actual CUPS queue name.
  /// CUPS mangles names beyond spaces→underscores (adds Printer_ prefixes,
  /// numeric suffixes, drops hyphens), so a naive replaceAll can miss and
  /// lpr then fails with "No such file or directory".
  String? _matchQueue(String displayName, List<String> queues) {
    String norm(String s) =>
        s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final want = norm(displayName);
    if (want.isEmpty) return null;
    for (final q in queues) {
      if (norm(q) == want) return q;
    }
    for (final q in queues) {
      final nq = norm(q);
      if (nq.isEmpty) continue;
      if (nq.contains(want) || want.contains(nq)) return q;
    }
    return null;
  }

  /// Order of trust: the printer picked in settings, else the system
  /// default, else whatever queue exists — a receipt on the wrong printer
  /// beats no receipt at all on a busy counter.
  Future<String?> _resolveQueue(String target) async {
    final queues = await _cupsQueues();
    if (queues.isEmpty) return null;
    if (target != 'System Default' &&
        target != 'PDF Export' &&
        target.isNotEmpty) {
      final q = _matchQueue(target, queues);
      if (q != null) return q;
    }
    try {
      final res = await Process.run(
        '/usr/bin/lpstat',
        ['-d'],
      ).timeout(const Duration(seconds: 5));
      final out = res.stdout as String;
      final idx = out.indexOf(':');
      if (idx > 0) {
        final def = out.substring(idx + 1).trim();
        if (queues.contains(def)) return def;
      }
    } catch (_) {}
    return queues.first;
  }

  /// Prints [path] on [target]'s queue. Returns null on success, otherwise a
  /// human-readable problem. [raw] bypasses the driver (ESC/POS receipts);
  /// without it the file goes through the driver (PDF layouts).
  Future<String?> _printViaCups(
    String path,
    String target, {
    required bool raw,
  }) async {
    final queue = await _resolveQueue(target);
    if (queue == null) {
      return 'No printers are set up on this Mac (System Settings → Printers)';
    }
    final ProcessResult result;
    try {
      result = await Process.run(
        '/usr/bin/lpr',
        [if (raw) '-l', '-P', queue, path],
      ).timeout(const Duration(seconds: 15));
    } catch (e) {
      return '$e';
    }
    if (result.exitCode != 0) {
      final err = (result.stderr as String).trim();
      return err.isEmpty ? 'lpr failed (exit ${result.exitCode})' : err;
    }
    // Accepted by CUPS is not the same as printed: a job for an unplugged
    // printer queues forever with no error. Verify in the background so the
    // counter isn't blocked. Raw receipts transfer in well under a second,
    // so only they get the check — driver-rendered PDFs can legitimately
    // take longer and would false-alarm.
    if (raw) _warnIfQueueStuck(queue);
    return null;
  }

  /// Fire-and-forget: if [queue] still holds jobs a few seconds after we
  /// queued one, the printer is off or unplugged — surface that instead of
  /// letting receipts pile up silently.
  void _warnIfQueueStuck(String queue) {
    Future(() async {
      await Future.delayed(const Duration(seconds: 4));
      try {
        final check = await Process.run(
          '/usr/bin/lpstat',
          ['-o', queue],
        ).timeout(const Duration(seconds: 5));
        if ((check.stdout as String).trim().isNotEmpty && mounted) {
          _showToast(
            'Receipt sent to "$queue" but the printer is not responding — '
            'check its power and USB cable',
            isError: true,
          );
        }
      } catch (_) {}
    });
  }

  /// Same short link the WhatsApp share uses — the receipt QR opens the
  /// customer's digital invoice.
  String _invoiceLinkFor(TransactionRecord tx) {
    final invoiceNo = tx.id.replaceAll('-', '').substring(0, 6).toLowerCase();
    final rawUid = Supabase.instance.client.auth.currentUser?.id ?? 'unknown';
    final shortUid = rawUid.replaceAll('-', '').substring(0, 6).toLowerCase();
    final branchPadded = _branchNumber.padLeft(2, '0');
    return 'https://billcat.in/invoices/$shortUid$branchPadded$invoiceNo';
  }

  Future<void> _printRecord(TransactionRecord tx, {String? paperSize, String docType = 'Invoice', bool toPrinter = false, String? printerNameOverride}) async {
    _clearPrintingState();
    if (!mounted) return;
    setState(() => _isPrinting = true);
    _printSafetyTimer = Timer(const Duration(seconds: 30), _clearPrintingState);

    final effectivePaper = paperSize ?? _paperSize;
    final bool isThermal = effectivePaper.toLowerCase().contains('inch');

    // Thermal (80mm) printers are ESC/POS. Their CUPS drivers frequently can't
    // rasterise a PDF (some ship a Zebra ZPL driver that garbles it), so send
    // native ESC/POS bytes straight to the queue with `lp -o raw`.
    if (toPrinter && isThermal) {
      try {
        List<int>? logoRaster;
        if (_logoPath.isNotEmpty) {
          try {
            final logoFile = File(_logoPath);
            if (await logoFile.exists()) {
              logoRaster = EscPosReceipt.rasterFromImageBytes(
                await logoFile.readAsBytes(),
              );
            }
          } catch (_) {} // fall back to the block mark
        }
        final bytes = EscPosReceipt(
          cols: EscPosReceipt.colsForPaper(effectivePaper),
          cut: _thermalAutoCut,
        ).build(
          tx,
          storeName: _storeName, storeAddress: _storeAddress,
          storePhone: _storePhone, storeGstin: _storeGstin,
          receiptFooter: _receiptFooter, taxLabel: _taxLabel,
          taxRate: _taxRateDisplay, currencySymbol: _currencySymbol,
          storeTerms: _storeTerms, docType: docType,
          qrLink: _invoiceLinkFor(tx),
          logoRaster: logoRaster,
        );
        final receiptName = tx.invoiceNumber != null
            ? 'Receipt-${tx.invoiceNumber}'
            : 'Receipt-${billNo(tx)}';
        final escFile = File('/tmp/$receiptName.escpos');
        await escFile.writeAsBytes(bytes);
        final target = printerNameOverride ?? _selectedPrinter;
        // lpr -l (literal/raw): bytes go to the printer unfiltered — same
        // effect as `lp -o raw`, but lpr is the binary that the macOS app
        // can actually spawn (lp resolves to "No such file").
        final problem = await _printViaCups(escFile.path, target, raw: true);
        if (problem != null && mounted) {
          _showToast('Could not print: $problem', isError: true);
        }
      } catch (e) {
        if (mounted) _showToast('Could not print: $e', isError: true);
      } finally {
        _clearPrintingState();
      }
      return;
    }

    try {
      final Uint8List pdfBytes = await ReceiptPrinter.buildPdf(
        tx,
        storeName: _storeName, storeAddress: _storeAddress,
        storePhone: _storePhone, storeEmail: _storeEmail,
        storeGstin: _storeGstin, receiptFooter: _receiptFooter,
        taxLabel: _taxLabel, taxRate: _taxRateDisplay,
        currencySymbol: _currencySymbol, paperSize: paperSize ?? _paperSize,
        orientation: _printOrientation, layout: _invoiceLayout,
        storeTerms: _storeTerms, logoPath: _logoPath,
        storeUpiId: _storeUpiId, docType: docType,
      );

      _clearPrintingState();

      final receiptName = tx.invoiceNumber != null
          ? 'Receipt-${tx.invoiceNumber}'
          : 'Receipt-${billNo(tx)}';

      final pdfFile = File('/tmp/$receiptName.pdf');
      await pdfFile.writeAsBytes(pdfBytes);
      if (toPrinter) {
        // lpr sends directly to the selected printer silently — no UI opens.
        // printerNameOverride lets the Printer Settings "Print Test Page" target
        // the printer picked in the dialog before it has been saved.
        final target = printerNameOverride ?? _selectedPrinter;
        final problem = await _printViaCups(pdfFile.path, target, raw: false);
        if (problem != null && mounted) {
          _showToast('Could not print: $problem', isError: true);
        }
      } else {
        final result = await Process.run('/usr/bin/osascript',['-e',
  'tell application "Preview" to activate\n'
  'tell application "Preview" to open POSIX file "${pdfFile.path}"\n'
  'delay 1\n'
  'tell application "System Events" to keystroke "p" using command down',
]);
        if (result.exitCode != 0 && mounted) {
          _showToast('Could not print: ${result.stderr}', isError: true);
        }
      }
    } catch (e) {
      if (mounted) _showToast('Could not open PDF: $e', isError: true);
    } finally {
      _clearPrintingState();
    }
  }

  TransactionRecord _testReceipt() => TransactionRecord(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        customerName: 'Test Customer',
        items: const [
          TransactionItem(productId: '1', productName: 'Sample Product A', price: 250, quantity: 2),
          TransactionItem(productId: '2', productName: 'Sample Product B', price: 180, quantity: 1),
        ],
        subtotal: 680,
        discountAmount: 0,
        taxAmount: 102,
        total: 782,
        paymentMethod: 'cash',
        createdAt: DateTime.now(),
      );

  /// Null when the hybrid cash/UPI split is usable, else why it isn't. A hybrid
  /// bill must carry a split that actually adds up, or the Cash vs Bank report
  /// (and the drawer count behind it) silently goes wrong.
  String? _hybridSplitError(CartProvider cart) {
    if (cart.paymentMethod != PaymentMethod.hybrid) return null;
    final cash = parseAmount(_hybridCashCtrl.text);
    final upi = parseAmount(_hybridUpiCtrl.text);
    final diff = cart.total - (cash + upi);
    if (cash <= 0 && upi <= 0) {
      return 'Enter how much is cash and how much is UPI before closing';
    }
    if (diff.abs() >= 0.01) {
      return diff > 0
          ? '${fmtMoney(_currencySymbol, diff)} of this bill is not '
              'allocated — adjust the cash/UPI split'
          : '${fmtMoney(_currencySymbol, -diff)} more than the bill '
              'total — adjust the cash/UPI split';
    }
    return null;
  }

  void _closeBill(BuildContext context, CartProvider cart) {
    final hybridError = _hybridSplitError(cart);
    if (hybridError != null) {
      _showToast(hybridError, isError: true);
      return;
    }
    bool sendWaAfterClose = false;
    // Flags the bill only: the money is untouched. It decides which invoice
    // series the bill takes and whether it reaches the GST report.
    bool gstBilled = true;
    final hasPhone = cart.customerPhone.isNotEmpty;
    final hasWa = _waUseApi;
    final total = cart.total;
    final paidCtrl = TextEditingController(text: total.toStringAsFixed(2));
    final paidFocus = FocusNode();
    _closeBillDialogOpen = true;

    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final paid = double.tryParse(paidCtrl.text) ?? total;
          final credit = (total - paid).clamp(0.0, total);
          final change = (paid - total).clamp(0.0, double.infinity);
          // One path to closing the bill, so Enter in the Amount Paid box and
          // the Confirm button can never drift apart.
          Future<void> doConfirm() async {
            final paidNow = double.tryParse(paidCtrl.text) ?? total;
            Navigator.pop(ctx);
            await _finalizeCheckout(cart,
                paid: paidNow,
                sendWa: sendWaAfterClose,
                gstBilled: gstBilled);
          }

          // Enter runs this very function, so the key and the button stay
          // one path. Re-pointed on each rebuild so it always carries the
          // switches as they now stand.
          _dialogEnterAction = doConfirm;

          return AlertDialog(
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16)),
          title: Row(children: [
            const Icon(Icons.check_circle_rounded,
                color: AppColors.success, size: 24),
            const SizedBox(width: 8),
            Text('Confirm Payment',
                style: GoogleFonts.manrope(
                    fontWeight: FontWeight.w700)),
          ]),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Total row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Total', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted)),
                  Text(_fmtComma(total), style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 12),
              // Amount Paid field
              Text('Amount Paid', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textMuted, letterSpacing: 1)),
              const SizedBox(height: 6),
              TextField(
                controller: paidCtrl,
                focusNode: paidFocus,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w700),
                decoration: InputDecoration(
                  prefixText: '$_currencySymbol ',
                  prefixStyle: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textMuted),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppColors.primary, width: 2)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                onChanged: (_) => setLocal(() {}),
                // No onSubmitted: Enter is handled once, in
                // _handleHardwareKey, so a scanner's Enter can be told from
                // the cashier's. Submitting here too would confirm twice.
              ),
              if (credit > 0 || change > 0) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: credit > 0 ? const Color(0xFFFFF3E0) : const Color(0xFFE8F5E9),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(credit > 0 ? 'Credit (due)' : 'Change',
                          style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600,
                              color: credit > 0 ? const Color(0xFFE65100) : AppColors.success)),
                      Text(_fmtComma(credit > 0 ? credit : change),
                          style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w800,
                              color: credit > 0 ? const Color(0xFFE65100) : AppColors.success)),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                '${cart.itemCount} item(s)',
                style: GoogleFonts.inter(color: AppColors.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 10),
              // Kept out of the focus walk, so Enter in the amount field
              // still confirms the bill rather than landing on the switch.
              ExcludeFocus(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setLocal(() => gstBilled = !gstBilled),
                  child: Row(children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('GST bill',
                              style: GoogleFonts.inter(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textDark)),
                          Text(
                              gstBilled
                                  ? 'Included in the GST report'
                                  : 'Left out of the GST report · numbered separately',
                              style: GoogleFonts.inter(
                                  fontSize: 11,
                                  color: gstBilled
                                      ? AppColors.textMuted
                                      : const Color(0xFFE5484D))),
                        ],
                      ),
                    ),
                    Transform.scale(
                      scale: 0.75,
                      child: Switch(
                        value: gstBilled,
                        onChanged: (v) => setLocal(() => gstBilled = v),
                        activeTrackColor: AppColors.primary,
                        activeThumbColor: Colors.white,
                        materialTapTargetSize:
                            MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ]),
                ),
              ),
              if (hasPhone && hasWa) ...[
                const SizedBox(height: 14),
                InkWell(
                  onTap: () => setLocal(() => sendWaAfterClose = !sendWaAfterClose),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: sendWaAfterClose
                          ? const Color(0xFF25D366).withValues(alpha: 0.08)
                          : const Color(0xFFF5F5F5),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: sendWaAfterClose
                              ? const Color(0xFF25D366)
                              : const Color(0xFFE0E0E0)),
                    ),
                    child: Row(children: [
                      Icon(Icons.chat_bubble_outline_rounded, size: 15,
                          color: sendWaAfterClose ? const Color(0xFF1AAD56) : AppColors.textMuted),
                      const SizedBox(width: 8),
                      Expanded(child: Text('Send invoice via WhatsApp',
                          style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w500,
                              color: sendWaAfterClose ? const Color(0xFF1AAD56) : AppColors.textMuted))),
                      Switch(
                        value: sendWaAfterClose,
                        onChanged: (v) => setLocal(() => sendWaAfterClose = v),
                        activeTrackColor: const Color(0xFF25D366),
                        activeThumbColor: Colors.white,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ]),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('Cancel',
                    style: GoogleFonts.inter(
                        color: AppColors.textMuted))),
            ExcludeFocus(child: ElevatedButton(
              onPressed: doConfirm,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: Text('Confirm',
                  style: GoogleFonts.inter(
                      color: Colors.white,
                      fontWeight: FontWeight.w600)),
            )),
          ],
        );
        }
      ),
    ).whenComplete(() {
      _closeBillDialogOpen = false;
      _dialogEnterAction = null;
    });
    Future.microtask(() => paidFocus.requestFocus());
  }

  static const _monthFolderNames = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  /// Full month name for the receipts folder. Separate from the short
  /// _monthName used in reports, which must keep its existing output.
  String _monthFolderName(int m) => (m >= 1 && m <= 12)
      ? _monthFolderNames[m - 1]
      : m.toString().padLeft(2, '0');

  /// Strips characters a file path cannot carry. A store name with a slash in
  /// it would otherwise silently create a nested folder, or fail outright.
  String _pathSafe(String s) => s
      .replaceAll(RegExp(r'[/\\:*?"<>|\x00-\x1f]'), '-')
      .trim();

  Future<void> _autoSavePdf(TransactionRecord tx) async {
    if (!_autoSaveReceipts) return;
    try {
      final pdfBytes = await ReceiptPrinter.buildPdf(
        tx,
        storeName: _storeName, storeAddress: _storeAddress,
        storePhone: _storePhone, storeEmail: _storeEmail,
        storeGstin: _storeGstin, receiptFooter: _receiptFooter,
        taxLabel: _taxLabel, taxRate: _taxRateDisplay,
        currencySymbol: _currencySymbol, paperSize: _paperSize,
        orientation: _printOrientation, layout: _invoiceLayout,
        storeTerms: _storeTerms, logoPath: _logoPath,
        storeUpiId: _storeUpiId,
      );
      final home = Platform.environment['HOME'] ?? '';
      final base = _receiptSaveDir.trim().isEmpty
          ? '$home/Documents'
          : _receiptSaveDir.trim();
      // Filed as: <Store> Receipts/YYYY/MM/DD/<invoice no>.pdf — zero-padded so
      // Finder sorts them chronologically rather than 1, 10, 11, 2.
      final safeStore = _pathSafe(_storeName);
      final safeName = safeStore.isEmpty ? 'BillCat' : safeStore;
      final d = tx.createdAt;
      final y = d.year.toString();
      final m = _monthFolderName(d.month);
      // Folders can't contain '/', so the date reads day-month-year with dashes.
      final day = '${d.day.toString().padLeft(2, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-$y';
      final folder = Directory('$base/$safeName Receipts/$y/$m/$day');
      if (!folder.existsSync()) folder.createSync(recursive: true);
      final rawNo = (tx.invoiceNumber?.isNotEmpty ?? false)
          ? tx.invoiceNumber!
          : billNo(tx);
      final invNo = _pathSafe(rawNo);
      await File('${folder.path}/${invNo.isEmpty ? 'Receipt' : invNo}.pdf')
          .writeAsBytes(pdfBytes);
    } catch (_) {}
  }

  String _esc(String? s) => (s ?? '')
      .replaceAll('&', '&amp;').replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;').replaceAll('"', '&quot;');

  String _buildReceiptHtml(TransactionRecord tx, {String docType = 'Invoice'}) {
    final sym = _currencySymbol;
    final invoiceNo = _esc(billNo(tx));
    final date = tx.createdAt;
    final dateStr = '${date.day}/${date.month}/${date.year}';
    final timeStr = '${date.hour.toString().padLeft(2,'0')}:${date.minute.toString().padLeft(2,'0')}';
    final itemRows = tx.items.map((item) {
      final name = _esc(item.productName);
      final qty = item.quantity;
      final price = item.price.toStringAsFixed(2);
      final total = (item.price * item.quantity).toStringAsFixed(2);
      return '<tr><td>$name</td><td class="center">$qty</td><td class="right">$sym$price</td><td class="right">$sym$total</td></tr>';
    }).join();
    final subtotal = tx.subtotal.toStringAsFixed(2);
    final discount = tx.discountAmount;
    final tax = tx.taxAmount;
    final total = tx.total.toStringAsFixed(2);
    final storeName = _esc(_storeName);
    final initial = storeName.isEmpty ? 'B' : storeName[0].toUpperCase();

    return '''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>$docType #$invoiceNo — $storeName</title>
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800&display=swap" rel="stylesheet">
<style>
*{box-sizing:border-box;margin:0;padding:0}
body{font-family:'Inter',sans-serif;background:#f0f4f8;color:#1a1a2e;min-height:100vh;padding:24px 16px}
.card{background:#fff;max-width:540px;margin:0 auto;border-radius:16px;overflow:hidden;box-shadow:0 4px 24px rgba(0,0,0,.08)}
.header{background:#006e25;padding:28px 28px 24px;color:#fff}
.header-top{display:flex;align-items:center;gap:14px;margin-bottom:16px}
.logo{width:52px;height:52px;border-radius:10px;background:rgba(255,255,255,.2);display:flex;align-items:center;justify-content:center;font-size:22px;font-weight:800;color:#fff}
.store-name{font-size:20px;font-weight:700}
.store-sub{font-size:12px;color:rgba(255,255,255,.75);margin-top:2px}
.badge{background:rgba(255,255,255,.18);border-radius:8px;padding:10px 16px;display:flex;justify-content:space-between;align-items:center}
.inv-label{font-size:11px;font-weight:600;color:rgba(255,255,255,.7);text-transform:uppercase;letter-spacing:.6px}
.inv-no{font-size:17px;font-weight:700}
.inv-date{font-size:12px;color:rgba(255,255,255,.8);text-align:right}
.body{padding:24px 28px}
.sec{font-size:10px;font-weight:700;text-transform:uppercase;letter-spacing:.8px;color:#8a9bb0;margin-bottom:8px}
.cust{background:#f7fafc;border-radius:10px;padding:12px 16px;margin-bottom:20px}
.cust-name{font-size:15px;font-weight:600}
.cust-ph{font-size:12px;color:#8a9bb0;margin-top:2px}
table{width:100%;border-collapse:collapse;margin-bottom:4px}
thead tr{border-bottom:1px solid #e8edf2}
thead th{font-size:10px;font-weight:700;text-transform:uppercase;letter-spacing:.6px;color:#8a9bb0;padding:6px 4px;text-align:left}
th.center,td.center{text-align:center}th.right,td.right{text-align:right}
tbody tr{border-bottom:1px solid #f0f4f8}
tbody td{font-size:13px;padding:10px 4px;vertical-align:top}
.totals{margin-top:12px;border-top:1px solid #e8edf2;padding-top:12px}
.row{display:flex;justify-content:space-between;font-size:13px;color:#4a5568;margin-bottom:6px}
.row.grand{font-size:16px;font-weight:700;color:#1a1a2e;margin-top:8px;padding-top:8px;border-top:2px solid #e8edf2}
.paid{display:inline-block;background:#e6f4ea;color:#006e25;font-size:11px;font-weight:700;padding:4px 10px;border-radius:20px;margin-bottom:20px}
.pm{font-size:12px;color:#8a9bb0;margin-bottom:20px}
.divider{height:1px;background:#e8edf2;margin:16px 0}
.powered{margin-top:20px;text-align:center;font-size:11px;color:#b0bec5}
.powered a{color:#006e25;font-weight:600;text-decoration:none}
</style>
</head>
<body>
<div class="card">
  <div class="header">
    <div class="header-top">
      <div class="logo">$initial</div>
      <div><div class="store-name">$storeName</div>${_esc(_storeAddress).isNotEmpty ? '<div class="store-sub">${_esc(_storeAddress)}</div>' : ''}</div>
    </div>
    <div class="badge">
      <div><div class="inv-label">$docType</div><div class="inv-no">#$invoiceNo</div></div>
      <div class="inv-date"><div>$dateStr</div><div>$timeStr</div></div>
    </div>
  </div>
  <div class="body">
    ${tx.customerName?.isNotEmpty == true ? '<div class="sec">Bill To</div><div class="cust"><div class="cust-name">${_esc(tx.customerName)}</div>${tx.customerPhone?.isNotEmpty == true ? '<div class="cust-ph">${_esc(tx.customerPhone)}</div>' : ''}</div>' : ''}
    <div class="sec">Items</div>
    <table>
      <thead><tr><th>Item</th><th class="center">Qty</th><th class="right">Price</th><th class="right">Total</th></tr></thead>
      <tbody>$itemRows</tbody>
    </table>
    <div class="totals">
      <div class="row"><span>Subtotal</span><span>$sym$subtotal</span></div>
      ${discount > 0 ? '<div class="row"><span>Discount</span><span>-$sym${discount.toStringAsFixed(2)}</span></div>' : ''}
      ${tax > 0 ? '<div class="row"><span>$_taxLabel</span><span>$sym${tax.toStringAsFixed(2)}</span></div>' : ''}
      <div class="row grand"><span>Total</span><span>$sym$total</span></div>
    </div>
    <div class="divider"></div>
    <div class="paid">✓ PAID</div>
    <div class="pm">Payment via ${_esc(tx.paymentMethod)}</div>
    <div class="powered">Powered by <a href="https://billcat.in">BillCat</a></div>
  </div>
</div>
</body>
</html>''';
  }

  /// A phone number in the full international form Meta routes on, e.g.
  /// 919600003905. Handles what shopkeepers actually type: "+91 96000 03905",
  /// "096000 03905", "0091-9600003905" and a bare "9600003905".
  ///
  /// Decides on LENGTH, not on a "starts with 91" test — plenty of real Indian
  /// mobiles begin with 91 themselves, and a prefix test would leave those
  /// without their country code.
  String _toInternationalPhone(String raw) {
    final cc = _dialCode.replaceAll(RegExp(r'[^0-9]'), ''); // '+91' -> '91'
    var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    digits = digits.replaceFirst(RegExp(r'^0+'), ''); // 00 prefix / trunk zero
    if (cc.isNotEmpty && digits.length <= 10) digits = cc + digits;
    return digits;
  }

  /// What the WhatsApp caption should say about payment. A quotation isn't
  /// paid at all, and a part-paid bill saying "Paid" is a dispute waiting to
  /// happen — the amount still due is carried in the transaction's payment
  /// label by the checkout that wrote it.
  String _waPaymentStatus(TransactionRecord tx, String docType) {
    if (docType == 'Quotation') return '';
    final due = RegExp(r'due\s+([0-9.]+)').firstMatch(tx.paymentMethod);
    if (due != null) {
      return 'Partly paid — $_currencySymbol${due.group(1)} still due';
    }
    return 'Paid';
  }

  Future<void> _sendInvoiceViaWhatsApp(TransactionRecord tx, String phone, {String docType = 'Invoice'}) async {
    if (phone.isEmpty) {
      _showToast('No customer phone number to send to.', isError: true);
      return;
    }

    // Use tx.id prefix — matches Supabase's id column, website has id-prefix fallback query
    final invoiceNo = tx.id.replaceAll('-', '').substring(0, 6).toLowerCase();

    // Generate link immediately, sync in background
    final rawUid = Supabase.instance.client.auth.currentUser?.id ?? 'unknown';
    final shortUid = rawUid.replaceAll('-', '').substring(0, 6).toLowerCase();
    final branchPadded = _branchNumber.padLeft(2, '0');
    final invoiceLink = 'https://billcat.in/invoices/$shortUid$branchPadded$invoiceNo';
    ConnectivityService.instance.syncNow().ignore();

    // Meta routes on the FULL international number (919600003905). Customers
    // are stored as plain 10-digit numbers, and the service only strips
    // punctuation — so bills went out addressed to "9600003905" and were never
    // delivered. The wa.me fallback below already did this; the API path did
    // not. Length decides, not a prefix test: a real Indian mobile can itself
    // begin "91", so checking the prefix would skip valid numbers.
    final apiPhone = _toInternationalPhone(phone);

    // Always send through BillCat's relay. Any Meta ID/token a shop saved in
    // an older version is ignored: those tokens expire, and a dead one would
    // bypass the relay and fail every bill.
    if (_waUseApi) {
      _showToast('Sending via WhatsApp...');
      try {
        final pdfBytes = await ReceiptPrinter.buildPdf(
          tx,
          storeName: _storeName, storeAddress: _storeAddress,
          storePhone: _storePhone, storeEmail: _storeEmail,
          storeGstin: _storeGstin, receiptFooter: _receiptFooter,
          taxLabel: _taxLabel, taxRate: _taxRateDisplay,
          currencySymbol: _currencySymbol, paperSize: _paperSize,
          orientation: _printOrientation, layout: _invoiceLayout,
          storeTerms: _storeTerms, logoPath: _logoPath,
          storeUpiId: _storeUpiId, docType: docType,
        );
        final svc = _wa.WhatsAppService(phoneNumberId: '', accessToken: '');
        final ok = await svc.sendInvoicePdf(
          toPhone: apiPhone,
          pdfBytes: pdfBytes,
          invoiceNo: invoiceNo,
          storeName: _storeName,
          customerName: tx.customerName ?? '',
          amount: '$_currencySymbol${tx.total.toStringAsFixed(2)}',
          date: '${tx.createdAt.day}/${tx.createdAt.month}/${tx.createdAt.year}',
          docType: docType,
          invoiceLink: invoiceLink,
          paymentStatus: _waPaymentStatus(tx, docType),
          dialCode: _dialCode,
          groupLink: _waGroupLink,
        );
        if (ok) {
          if (mounted) _showToast('Invoice sent via WhatsApp!');
          return;
        }
        // Failed. Don't strand the bill: fall through and open WhatsApp with
        // the link instead. An expired token or an unverified number must
        // never mean the customer simply gets nothing.
        debugPrint('[WA] API send failed, falling back: ${svc.lastError}');
        if (mounted) {
          final why = svc.lastError ?? 'send failed';
          final short = why.length > 80 ? '${why.substring(0, 80)}…' : why;
          _showToast('WhatsApp API failed — opening WhatsApp instead ($short)',
              isError: true);
        }
      } catch (e) {
        debugPrint('[WA] API send threw, falling back: $e');
        if (mounted) {
          _showToast('WhatsApp API failed — opening WhatsApp instead',
              isError: true);
        }
      }
      // deliberately no return: continue to the link method below
    }

    // Fallback: open WhatsApp Web with pre-filled message
    try {
      // Normalize: strip formatting, prepend dial code if no country code present
      String normalized = phone.replaceAll(RegExp(r'[\s\-().]'), '');
      if (!normalized.startsWith('+') && !normalized.startsWith('00')) {
        normalized = _dialCode + normalized.replaceFirst(RegExp(r'^0'), '');
      }
      normalized = normalized.replaceAll('+', '');

      final customerName = (tx.customerName?.isNotEmpty ?? false) ? tx.customerName! : 'Valued Customer';
      final dateStr = '${tx.createdAt.day}/${tx.createdAt.month}/${tx.createdAt.year}';
      final message = Uri.encodeComponent(
        'Hello $customerName,\n\n'
        'Thank you for choosing $_storeName.\n'
        'Your e-bill for $docType #$invoiceNo has been generated successfully.\n\n'
        'Amount: $_currencySymbol${tx.total.toStringAsFixed(2)}\n'
        'Date: $dateStr\n'
        'Payment Status: Paid\n\n'
        'For any queries, feel free to contact us.\n'
        'Thank you for your support!\n\n'
        '— $_storeName'
        '${invoiceLink.isNotEmpty ? '\n\nView your bill: $invoiceLink' : ''}',
      );
      final url = 'https://web.whatsapp.com/send?phone=$normalized&text=$message';
      // Reuse existing WhatsApp Web tab in Chrome if open, else open new tab
      final appleScript = '''
tell application "Google Chrome"
  set didReuse to false
  repeat with w in windows
    set tabIdx to 0
    repeat with t in tabs of w
      set tabIdx to tabIdx + 1
      if (URL of t) starts with "https://web.whatsapp.com" then
        set URL of t to "$url"
        set index of w to 1
        set active tab index of w to tabIdx
        set didReuse to true
        exit repeat
      end if
    end repeat
    if didReuse then exit repeat
  end repeat
  if not didReuse then
    if (count of windows) > 0 then
      tell front window to make new tab with properties {URL:"$url"}
    else
      open location "$url"
    end if
  end if
  activate
end tell
''';
      final result = await Process.run('/usr/bin/osascript',['-e', appleScript]);
      if (result.exitCode != 0) {
        // Fallback if Chrome isn't running
        await Process.run('/usr/bin/open', [url]);
      }

      if (mounted) _showToast('Opening WhatsApp Web...');
    } catch (e) {
      if (mounted) _showToast('Error: $e', isError: true);
    }
  }

  void _showAddCustomerDialog(CartProvider cart) {
    final nameCtrl = TextEditingController(text: _customerNameCtrl.text);
    final phoneCtrl = TextEditingController(text: _customerPhoneCtrl.text);
    final addressCtrl = TextEditingController();
    final phoneFocus = FocusNode();
    final addressFocus = FocusNode();

    Future<void> doSave(BuildContext ctx) async {
      final name = nameCtrl.text.trim();
      if (name.isEmpty) return;
      await LocalDbService.upsertCustomerByPhone(
        name: name,
        phone: phoneCtrl.text.trim().isEmpty ? null : phoneCtrl.text.trim(),
        address: addressCtrl.text.trim().isEmpty ? null : addressCtrl.text.trim(),
      );
      _customerNameCtrl.text = name;
      _customerPhoneCtrl.text = phoneCtrl.text.trim();
      cart.customerName = name;
      cart.customerPhone = phoneCtrl.text.trim();
      if (ConnectivityService.instance.isOnline) {
        ConnectivityService.instance.syncNow();
      }
      if (context.mounted) {
        Navigator.pop(ctx);
        _showToast('Customer saved!');
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header ──────────────────────────────────────────────
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                decoration: const BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                  border: Border(bottom: BorderSide(color: AppColors.border)),
                ),
                child: Row(children: [
                  const Icon(Icons.person_add_rounded, color: AppColors.primary, size: 20),
                  const SizedBox(width: 10),
                  Text('Add Customer', style: GoogleFonts.manrope(
                      fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
                    style: IconButton.styleFrom(minimumSize: const Size(32, 32), padding: EdgeInsets.zero),
                  ),
                ]),
              ),
              // ── Fields ───────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _dlgLabel('CUSTOMER NAME'),
                  const SizedBox(height: 6),
                  TextField(
                    controller: nameCtrl,
                    autofocus: true,
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) {
                      if (phoneCtrl.text.trim().isNotEmpty) {
                        doSave(ctx);
                      } else {
                        phoneFocus.requestFocus();
                      }
                    },
                    style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                    decoration: _dlgInputDecor('e.g. Ravi Kumar'),
                  ),
                  const SizedBox(height: 16),
                  _dlgLabel('PHONE NUMBER'),
                  const SizedBox(height: 6),
                  TextField(
                    controller: phoneCtrl,
                    focusNode: phoneFocus,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => doSave(ctx),
                    style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                    decoration: _dlgInputDecor('e.g. 9876543210'),
                  ),
                  const SizedBox(height: 16),
                  _dlgLabel('ADDRESS (OPTIONAL)'),
                  const SizedBox(height: 6),
                  TextField(
                    controller: addressCtrl,
                    focusNode: addressFocus,
                    maxLines: 2,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => doSave(ctx),
                    style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                    decoration: _dlgInputDecor('Street, city…'),
                  ),
                  const SizedBox(height: 24),
                  // ── Actions ───────────────────────────────────────────
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      ),
                      child: Text('Cancel',
                          style: GoogleFonts.inter(color: AppColors.textMuted, fontWeight: FontWeight.w500)),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () => doSave(ctx),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: Text('Save Customer',
                          style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
                    ),
                  ]),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCustomProductDialog(CartProvider cart) {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16)),
        title: Text('Custom Product',
            style: GoogleFonts.manrope(
                fontWeight: FontWeight.w700)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                    labelText: 'Product Name',
                    border: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(10)))),
            const SizedBox(height: 12),
            TextField(
                controller: priceCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(
                      RegExp(r'[0-9.]'))
                ],
                decoration: InputDecoration(
                    labelText: 'Price',
                    prefixText: '\$',
                    border: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(10)))),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancel',
                  style: GoogleFonts.inter(
                      color: AppColors.textMuted))),
          ElevatedButton(
            onPressed: () {
              final name = nameCtrl.text.trim();
              final price =
                  double.tryParse(priceCtrl.text) ?? 0;
              if (name.isNotEmpty && price > 0) {
                cart.addProduct(Product(
                  id: DateTime.now()
                      .millisecondsSinceEpoch
                      .toString(),
                  name: name,
                  price: price,
                  category: 'Custom',
                  emoji: '📦',
                  sku: 'CUSTOM',
                  stock: 99,
                ));
                Navigator.pop(context);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('Add',
                style: GoogleFonts.inter(
                    color: Colors.white,
                    fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  // ── Bulk Barcode Print View ──────────────────────────────────────────────────

  // Live printer connection status. macOS: parse `lpstat -l -p` and look for the
  // `offline-report` alert CUPS raises when a USB/network printer is unreachable.
  // Returns a map keyed by printer display name → true (online) / false (offline).
  /// Returns each printer's status: 'online', 'paused' (queue disabled/stopped by
  /// the user), or 'offline' (unreachable / not responding). Absent = unknown.
  Future<Map<String, String>> _fetchPrinterStatusMap() async {
    final map = <String, String>{};
    if (!Platform.isMacOS) return map;
    try {
      final res = await Process.run('/usr/bin/lpstat', ['-l', '-p'])
          .timeout(const Duration(seconds: 3));
      final lines = '${res.stdout}'.split('\n');
      String? current;
      String status = 'online';
      void commit() {
        if (current != null) map[current!.replaceAll('_', ' ')] = status;
      }
      bool looksOffline(String s) =>
          s.contains('offline') || s.contains('not responding') ||
          s.contains('connecting') || s.contains('unplugged') ||
          s.contains('rejecting') || s.contains('powered off');
      for (final line in lines) {
        final m = RegExp(r'^printer (\S+) (.+)$').firstMatch(line);
        if (m != null) {
          commit();
          current = m.group(1);
          final rest = (m.group(2) ?? '').toLowerCase();
          if (rest.contains('disabled') || rest.contains('stopped')) {
            status = looksOffline(rest) ? 'offline' : 'paused';
          } else {
            status = 'online'; // idle / processing / enabled
          }
        } else {
          final l = line.trimLeft().toLowerCase();
          if (l.startsWith('alerts:') || l.startsWith('reasons:')) {
            if (looksOffline(l)) {
              status = 'offline';
            } else if (status == 'online' && (l.contains('paused') || l.contains('stopped'))) {
              status = 'paused';
            }
          }
        }
      }
      commit();
    } catch (_) {}
    return map;
  }

  // ── Label printer setup (raw TSPL/ZPL over TCP:9100) ───────────────────────
  Future<void> _showLabelPrinterSetup() {
    var profile = LabelPrinterService.cached;
    final hostCtrl = TextEditingController(text: profile.host);
    final portCtrl = TextEditingController(text: '${profile.port}');
    var usbQueues = <String>[];
    var queuesTried = false;
    return showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
        final isNetwork = profile.transport == LabelTransport.network;
        final isUsb = profile.transport == LabelTransport.usb;
        if (!queuesTried) {
          queuesTried = true;
          LabelPrinterService.listQueues().then((q) {
            if (ctx.mounted) setLocal(() => usbQueues = q);
          });
        }
        InputDecoration dec(String hint) => InputDecoration(
          isDense: true, hintText: hint,
          hintStyle: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted),
          filled: true, fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: const BorderSide(color: AppColors.border)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: const BorderSide(color: AppColors.border)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
        );
        Widget modeChip(String label, IconData icon, bool selected, VoidCallback onTap) => Expanded(
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: selected ? AppColors.primary.withValues(alpha: 0.06) : Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: selected ? AppColors.primary : AppColors.border, width: selected ? 1.6 : 1),
              ),
              child: Column(children: [
                Icon(icon, size: 20, color: selected ? AppColors.primary : AppColors.textMuted),
                const SizedBox(height: 5),
                Text(label, style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: selected ? AppColors.primary : AppColors.textDark)),
              ]),
            ),
          ),
        );
        LabelSpec currentSpec() => LabelSpec(
          labelWmm: _barcodeLabelW, labelHmm: _barcodeLabelH, columns: _barcodePerRow, gapMm: _barcodeGapMm);
        LabelPrinterProfile buildProfile() => profile.copyWith(
          host: hostCtrl.text.trim(),
          port: int.tryParse(portCtrl.text.trim()) ?? 9100,
        );
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: SizedBox(width: 440, child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.settings_ethernet_rounded, size: 20, color: AppColors.primary),
                const SizedBox(width: 10),
                Text('Label Printer Setup', style: GoogleFonts.manrope(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textDark)),
                const Spacer(),
                InkWell(onTap: () => Navigator.pop(ctx), borderRadius: BorderRadius.circular(7),
                  child: Container(width: 26, height: 26, decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(7)),
                    child: const Icon(Icons.close_rounded, size: 14, color: AppColors.textMuted))),
              ]),
              const SizedBox(height: 4),
              Text('Raw mode sends the printer its native language (TSPL/ZPL) — pixel-perfect, no driver needed. Best for GODEX/TSC/TVS.',
                  style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted)),
              const SizedBox(height: 16),
              Row(children: [
                modeChip('System\n(PDF)', Icons.picture_as_pdf_outlined, !isNetwork && !isUsb,
                    () => setLocal(() => profile = profile.copyWith(transport: LabelTransport.pdf))),
                const SizedBox(width: 8),
                modeChip('USB\n(Raw)', Icons.usb_rounded, isUsb,
                    () => setLocal(() => profile = profile.copyWith(transport: LabelTransport.usb))),
                const SizedBox(width: 8),
                modeChip('Network\n(Raw)', Icons.lan_outlined, isNetwork,
                    () => setLocal(() => profile = profile.copyWith(transport: LabelTransport.network))),
              ]),
              if (isNetwork || isUsb) ...[
                const SizedBox(height: 16),
                if (isUsb) ...[
                  Text('USB PRINTER', style: _fieldMiniLabel()),
                  const SizedBox(height: 6),
                  Container(
                    height: 42, padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9), border: Border.all(color: AppColors.border)),
                    child: DropdownButtonHideUnderline(child: DropdownButton<String>(
                      value: usbQueues.contains(profile.queue) ? profile.queue : null,
                      isExpanded: true, isDense: true,
                      hint: Text(usbQueues.isEmpty ? 'Loading printers…' : 'Select your label printer',
                          style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted)),
                      icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: AppColors.textMuted),
                      items: usbQueues.map((q) => DropdownMenuItem(value: q,
                        child: Text(q.replaceAll('_', ' '), style: GoogleFonts.inter(fontSize: 12, color: AppColors.textDark), overflow: TextOverflow.ellipsis))).toList(),
                      onChanged: (v) => setLocal(() => profile = profile.copyWith(queue: v)),
                    )),
                  ),
                ] else ...[
                  Text('PRINTER IP ADDRESS', style: _fieldMiniLabel()),
                  const SizedBox(height: 6),
                  TextField(controller: hostCtrl, style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark), decoration: dec('192.168.1.50')),
                ],
                const SizedBox(height: 12),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (isNetwork) ...[
                    SizedBox(width: 90, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('PORT', style: _fieldMiniLabel()), const SizedBox(height: 6),
                      TextField(controller: portCtrl, keyboardType: TextInputType.number, style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark), decoration: dec('9100')),
                    ])),
                    const SizedBox(width: 12),
                  ],
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('LANGUAGE', style: _fieldMiniLabel()), const SizedBox(height: 6),
                    Container(
                      height: 42, padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9), border: Border.all(color: AppColors.border)),
                      child: DropdownButtonHideUnderline(child: DropdownButton<LabelLanguage>(
                        value: profile.language, isExpanded: true, isDense: true,
                        icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: AppColors.textMuted),
                        items: LabelLanguage.values.map((l) => DropdownMenuItem(value: l,
                          child: Text(l.label, style: GoogleFonts.inter(fontSize: 12, color: AppColors.textDark), overflow: TextOverflow.ellipsis))).toList(),
                        onChanged: (v) => setLocal(() => profile = profile.copyWith(language: v)),
                      )),
                    ),
                  ])),
                  const SizedBox(width: 12),
                  SizedBox(width: 80, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('DPI', style: _fieldMiniLabel()), const SizedBox(height: 6),
                    Container(
                      height: 42, padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9), border: Border.all(color: AppColors.border)),
                      child: DropdownButtonHideUnderline(child: DropdownButton<int>(
                        value: profile.dpi, isExpanded: true, isDense: true,
                        icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: AppColors.textMuted),
                        items: const [203, 300].map((d) => DropdownMenuItem(value: d,
                          child: Text('$d', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textDark)))).toList(),
                        onChanged: (v) => setLocal(() => profile = profile.copyWith(dpi: v)),
                      )),
                    ),
                  ])),
                ]),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(color: const Color(0xFFF0F4FF), borderRadius: BorderRadius.circular(9)),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.info_outline_rounded, size: 15, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(child: Text(isUsb
                        ? 'Uses label Size (${_barcodeLabelW.toStringAsFixed(0)}×${_barcodeLabelH.toStringAsFixed(0)}mm) and Per Row ($_barcodePerRow) from Print Barcodes. Bypasses the printer driver entirely — works even without a Mac driver.'
                        : 'Uses label Size (${_barcodeLabelW.toStringAsFixed(0)}×${_barcodeLabelH.toStringAsFixed(0)}mm) and Per Row ($_barcodePerRow) from Print Barcodes. Give the printer a fixed IP on your router.',
                        style: GoogleFonts.inter(fontSize: 11.5, color: AppColors.primary, height: 1.4))),
                  ]),
                ),
                const SizedBox(height: 14),
                SizedBox(width: double.infinity, child: OutlinedButton.icon(
                  onPressed: () async {
                    final p = buildProfile();
                    if (isUsb && p.queue.isEmpty) { _showToast('Select your USB printer first', isError: true); return; }
                    if (isNetwork && p.host.isEmpty) { _showToast('Enter the printer IP first', isError: true); return; }
                    final dest = isUsb ? p.queue : p.host;
                    try {
                      await LabelPrinterService.printTestLabel(currentSpec(), p);
                      if (mounted) _showToast('Test label sent to $dest');
                    } catch (e) {
                      if (mounted) _showToast('Print failed: $e', isError: true);
                    }
                  },
                  icon: const Icon(Icons.science_outlined, size: 16),
                  label: Text('Print Test Label', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.primary, side: const BorderSide(color: AppColors.primary),
                    padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                )),
              ],
              const SizedBox(height: 18),
              Row(children: [
                Expanded(child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12), side: const BorderSide(color: AppColors.border),
                    foregroundColor: AppColors.textMuted, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  child: Text('Cancel', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500)))),
                const SizedBox(width: 10),
                Expanded(child: ElevatedButton(
                  onPressed: () async {
                    await LabelPrinterService.save(buildProfile());
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    _showToast('Label printer saved');
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white, elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  child: Text('Save', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700)))),
              ]),
            ]),
          )),
        );
      }),
    );
  }

  TextStyle _fieldMiniLabel() => GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textMuted, letterSpacing: 0.6);

  /// Expands products into one printable barcode label per variant (each with
  /// its own SKU, barcode and price); a product without variants yields one.
  List<_BarcodeTarget> _barcodeTargets() {
    final out = <_BarcodeTarget>[];
    for (final p in _products) {
      if (p.variants.isEmpty) {
        out.add(_BarcodeTarget(
          key: p.id, name: p.name, sku: p.sku,
          barcodeValue: p.barcodeNo.isNotEmpty ? p.barcodeNo : p.sku,
          stock: p.stock, price: p.price));
      } else {
        for (final v in p.variants) {
          final vsku = v.sku.isNotEmpty ? v.sku : p.sku;
          out.add(_BarcodeTarget(
            key: '${p.id}::${v.id}', name: '${p.name} ${v.name}', sku: vsku,
            barcodeValue: v.barcodeNo.isNotEmpty ? v.barcodeNo : vsku,
            stock: v.stock, price: v.price));
        }
      }
    }
    return out;
  }

  void _showBulkPrintDialog() {
    final labelWCtrl  = TextEditingController(text: _barcodeLabelW.toStringAsFixed(_barcodeLabelW == _barcodeLabelW.truncateToDouble() ? 0 : 1));
    final labelHCtrl  = TextEditingController(text: _barcodeLabelH.toStringAsFixed(_barcodeLabelH == _barcodeLabelH.truncateToDouble() ? 0 : 1));
    final perRowCtrl  = TextEditingController(text: '$_barcodePerRow');
    final gapCtrl     = TextEditingController(text: _barcodeGapMm.toStringAsFixed(_barcodeGapMm == _barcodeGapMm.truncateToDouble() ? 0 : 1));
    final searchCtrl  = TextEditingController();
    final targets     = _barcodeTargets();
    final qtys        = <String, int>{ for (final t in targets) t.key: t.stock > 0 ? t.stock : 1 };
    final selected    = <String, bool>{};
    var printers      = <String>['System Default'];
    var printerObjects = <Printer>[];
    var printerStatus = <String, String>{}; // name → 'online' | 'paused' | 'offline'
    String printer    = _barcodePrinter;
    String searchQ    = '';
    Timer? statusTimer;

    // Per-label qty controllers, keyed by target (product or variant).
    final qtyCtrlMap = <String, TextEditingController>{
      for (final t in targets) t.key: TextEditingController(text: '${qtys[t.key]}'),
    };

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
        void refreshPrinters() {
          Printing.listPrinters().then((list) async {
            final names = <String>['System Default', ...list.map((p) => p.name)];
            final status = await _fetchPrinterStatusMap();
            if (ctx.mounted) setLocal(() {
              printers = names;
              printerObjects = list;
              printerStatus = status;
              // NOTE: never reassign `printer` here — the status timer calls this
              // every few seconds and doing so would clobber the user's selection.
            });
          });
        }
        if (printers.length <= 1) refreshPrinters();
        statusTimer ??= Timer.periodic(const Duration(seconds: 4), (_) {
          if (ctx.mounted) {
            refreshPrinters();
          } else {
            statusTimer?.cancel();
          }
        });
        final filteredTargets = searchQ.isEmpty
          ? targets
          : targets.where((t) {
              final q = searchQ.toLowerCase();
              return t.name.toLowerCase().contains(q) || t.sku.toLowerCase().contains(q);
            }).toList();
        final total = targets.where((t) => selected[t.key] == true).fold<int>(0, (s, t) => s + (qtys[t.key] ?? 0));

        Future<void> doPrint() async {
          if (!(total > 0 && printerStatus[printer] != 'offline')) return;
          final w = double.tryParse(labelWCtrl.text) ?? _barcodeLabelW;
          final h = double.tryParse(labelHCtrl.text) ?? _barcodeLabelH;
          final perRow = int.tryParse(perRowCtrl.text) ?? _barcodePerRow;
          final gapMm = double.tryParse(gapCtrl.text) ?? _barcodeGapMm;
          Navigator.pop(ctx);
          setState(() { _barcodeLabelW = w; _barcodeLabelH = h; _barcodePerRow = perRow; _barcodeGapMm = gapMm; _barcodePrinter = printer; });
          LabelPrinterService.saveBarcodeSettings({'labelW': w, 'labelH': h, 'perRow': perRow, 'gapMm': gapMm, 'printer': printer});
          final selTargets = targets.where((t) => selected[t.key] == true).toList();
          await _printAllBarcodesWithQty(selTargets, qtys, labelW: w, labelH: h, labelsPerRow: perRow, printerName: printer);
        }

        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.enter): doPrint,
            const SingleActivator(LogicalKeyboardKey.numpadEnter): doPrint,
          },
          child: Focus(
          autofocus: true,
          child: Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 60, vertical: 40),
          child: SizedBox(
            width: 620,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // ── Header ──
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 18, 16),
                child: Row(children: [
                  Text('Print Barcodes', style: GoogleFonts.manrope(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textDark)),
                  const Spacer(),
                  InkWell(
                    onTap: () => Navigator.pop(ctx),
                    borderRadius: BorderRadius.circular(7),
                    child: Container(width: 28, height: 28,
                      decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(7)),
                      child: const Icon(Icons.close_rounded, size: 15, color: AppColors.textMuted)),
                  ),
                ]),
              ),
              // ── Settings bar ──
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(10)),
                child: Row(children: [
                  Text('Size', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.textMuted)),
                  const SizedBox(width: 7),
                  _miniNumField(labelWCtrl, 'W', 60),
                  const SizedBox(width: 5),
                  _miniNumField(labelHCtrl, 'H', 60),
                  const SizedBox(width: 16),
                  Text('Per Row', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.textMuted)),
                  const SizedBox(width: 7),
                  _miniNumField(perRowCtrl, '', 44),
                  const SizedBox(width: 16),
                  Text('Gap', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.textMuted)),
                  const SizedBox(width: 7),
                  _miniNumField(gapCtrl, 'mm', 56),
                  const SizedBox(width: 16),
                  const Icon(Icons.print_outlined, size: 14, color: AppColors.textMuted),
                  const SizedBox(width: 6),
                  Expanded(child: DropdownButtonHideUnderline(child: DropdownButton<String>(
                    value: printers.contains(printer) ? printer : 'System Default',
                    isDense: true, isExpanded: true,
                    icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 14, color: AppColors.textMuted),
                    items: printers.map((n) {
                      Color dotColor;
                      String? statusLabel;
                      if (n == 'System Default') {
                        dotColor = const Color(0xFF8E8E93);
                      } else {
                        switch (printerStatus[n]) {
                          case 'online':
                            dotColor = const Color(0xFF34C759); break;   // green
                          case 'paused':
                            dotColor = const Color(0xFFFF9500); statusLabel = 'paused'; break; // orange
                          case 'offline':
                            dotColor = const Color(0xFFFF3B30); statusLabel = 'offline'; break; // red
                          default:
                            dotColor = const Color(0xFF8E8E93);          // grey / unknown
                        }
                      }
                      return DropdownMenuItem(value: n,
                        child: Row(children: [
                          Container(width: 7, height: 7,
                            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
                          const SizedBox(width: 6),
                          Expanded(child: Text(n, style: GoogleFonts.inter(fontSize: 12, color: AppColors.textDark), overflow: TextOverflow.ellipsis)),
                          if (statusLabel != null) ...[
                            const SizedBox(width: 6),
                            Text(statusLabel, style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w600, color: dotColor)),
                          ],
                        ]));
                    }).toList(),
                    onChanged: (v) => setLocal(() => printer = v ?? 'System Default'),
                    style: GoogleFonts.inter(fontSize: 12, color: AppColors.textDark),
                  ))),
                  const SizedBox(width: 6),
                  Tooltip(
                    message: 'Raw label printer setup (USB / network)',
                    child: InkWell(
                      onTap: () async { await _showLabelPrinterSetup(); setLocal(() {}); },
                      borderRadius: BorderRadius.circular(7),
                      child: Container(
                        width: 30, height: 30,
                        decoration: BoxDecoration(
                          color: LabelPrinterService.cached.isRaw ? AppColors.primary.withValues(alpha: 0.1) : Colors.white,
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: LabelPrinterService.cached.isRaw ? AppColors.primary : AppColors.border),
                        ),
                        child: Icon(Icons.settings_ethernet_rounded, size: 15,
                            color: LabelPrinterService.cached.isRaw ? AppColors.primary : AppColors.textMuted),
                      ),
                    ),
                  ),
                ]),
              ),
              // ── Search bar ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Container(
                  height: 38,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(children: [
                    const SizedBox(width: 10),
                    const Icon(Icons.search_rounded, size: 16, color: AppColors.textMuted),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(
                      controller: searchCtrl,
                      onChanged: (v) => setLocal(() => searchQ = v),
                      style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                      decoration: InputDecoration(
                        isDense: true, border: InputBorder.none,
                        hintText: 'Search products…',
                        hintStyle: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted),
                        contentPadding: EdgeInsets.zero,
                      ),
                    )),
                    if (searchQ.isNotEmpty) InkWell(
                      onTap: () { searchCtrl.clear(); setLocal(() => searchQ = ''); },
                      borderRadius: BorderRadius.circular(12),
                      child: const Padding(padding: EdgeInsets.all(6),
                        child: Icon(Icons.close_rounded, size: 14, color: AppColors.textMuted)),
                    ),
                    const SizedBox(width: 6),
                  ]),
                ),
              ),
              // ── Products grid ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: filteredTargets.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.search_off_rounded, size: 32, color: AppColors.textMuted.withValues(alpha: 0.4)),
                          const SizedBox(height: 8),
                          Text('No products found', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted)),
                        ])),
                      )
                    : GridView.builder(
                        shrinkWrap: true,
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          childAspectRatio: 1.3,
                        ),
                        itemCount: filteredTargets.length,
                        itemBuilder: (_, i) {
                          final t = filteredTargets[i];
                          final isSelected = selected[t.key] == true;
                          final qty = qtys[t.key] ?? 1;
                          final qtyCtrl = qtyCtrlMap[t.key] ??= TextEditingController(text: '$qty');
                          return GestureDetector(
                            onTap: () {
                              setLocal(() {
                                if (isSelected) {
                                  selected[t.key] = false;
                                } else {
                                  selected[t.key] = true;
                                  if (!qtys.containsKey(t.key)) {
                                    qtys[t.key] = t.stock > 0 ? t.stock : 1;
                                    qtyCtrlMap[t.key]?.text = '${qtys[t.key]}';
                                  }
                                }
                              });
                            },
                            child: Stack(children: [
                              Container(
                                decoration: BoxDecoration(
                                  color: isSelected ? AppColors.primary.withValues(alpha: 0.04) : Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isSelected ? AppColors.primary : AppColors.border,
                                    width: isSelected ? 2 : 1,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Padding(
                                      padding: const EdgeInsets.only(right: 14),
                                      child: Text(t.name,
                                        style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600,
                                          color: isSelected ? AppColors.primary : AppColors.textDark),
                                        maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ),
                                    const SizedBox(height: 5),
                                    Container(
                                      width: double.infinity, height: 30,
                                      decoration: BoxDecoration(color: const Color(0xFFF5F5F5), borderRadius: BorderRadius.circular(5)),
                                      child: CustomPaint(painter: _BarcodePainter(t.barcodeValue))),
                                    const SizedBox(height: 4),
                                    Row(children: [
                                      Expanded(child: Text(t.sku, style: GoogleFonts.inter(fontSize: 9, color: AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                      Text('$_currencySymbol${t.price.toStringAsFixed(2)}', style: GoogleFonts.inter(fontSize: 9, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                                    ]),
                                    const Spacer(),
                                    if (isSelected) Container(
                                      height: 28,
                                      decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(7)),
                                      child: Row(children: [
                                        InkWell(
                                          onTap: qty > 1 ? () { setLocal(() => qtys[t.key] = qty - 1); qtyCtrl.text = '${qty - 1}'; } : null,
                                          borderRadius: const BorderRadius.horizontal(left: Radius.circular(6)),
                                          child: Container(width: 26, height: 28, alignment: Alignment.center,
                                            child: Icon(Icons.remove_rounded, size: 11, color: qty > 1 ? AppColors.textDark : AppColors.textMuted))),
                                        Container(width: 1, height: 16, color: AppColors.border),
                                        Expanded(child: TextFormField(
                                          controller: qtyCtrl,
                                          keyboardType: TextInputType.number,
                                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                          textAlign: TextAlign.center,
                                          style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textDark),
                                          decoration: const InputDecoration(isDense: true, border: InputBorder.none, contentPadding: EdgeInsets.zero),
                                          onChanged: (v) { final n = int.tryParse(v); if (n != null && n > 0) setLocal(() => qtys[t.key] = n); },
                                        )),
                                        Container(width: 1, height: 16, color: AppColors.border),
                                        InkWell(
                                          onTap: () { setLocal(() => qtys[t.key] = qty + 1); qtyCtrl.text = '${qty + 1}'; },
                                          borderRadius: const BorderRadius.horizontal(right: Radius.circular(6)),
                                          child: Container(width: 26, height: 28, alignment: Alignment.center,
                                            child: const Icon(Icons.add_rounded, size: 11, color: AppColors.textDark))),
                                      ]),
                                    ) else Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text('${t.stock} in stock',
                                        style: GoogleFonts.inter(fontSize: 9, color: AppColors.textMuted)),
                                    ),
                                  ]),
                                ),
                              ),
                              if (isSelected) Positioned(
                                top: 6, right: 6,
                                child: Container(
                                  width: 18, height: 18,
                                  decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                                  child: const Icon(Icons.check_rounded, size: 12, color: Colors.white),
                                ),
                              ),
                            ]),
                          );
                        },
                      ),
                ),
              ),
              const SizedBox(height: 4),
              // ── Footer ──
              Builder(builder: (_) {
              final isDefault = printer == 'System Default';
              final stat = printerStatus[printer];
              final isOffline = stat == 'offline';
              final isPaused = stat == 'paused';
              // System Default falls back to the OS default printer; only block
              // when there's nothing to print or the chosen printer is offline.
              final canPrint = total > 0 && !isOffline;
              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: Row(children: [
                  Flexible(child: Text(
                      isOffline
                          ? '$printer is offline — connect it to print'
                          : isPaused
                              ? '$printer is paused — resume it to print (job will queue)'
                              : isDefault
                                  ? '$total label${total != 1 ? 's' : ''} → system default printer'
                                  : '$total label${total != 1 ? 's' : ''} to print',
                      style: GoogleFonts.inter(fontSize: 12,
                          color: isOffline ? const Color(0xFFFF3B30)
                              : isPaused ? const Color(0xFFFF9500) : AppColors.textMuted),
                      overflow: TextOverflow.ellipsis)),
                  const Spacer(),
                  OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                      side: const BorderSide(color: AppColors.border),
                      foregroundColor: AppColors.textMuted,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text('Cancel', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500)),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: !canPrint ? null : doPrint,
                    icon: const Icon(Icons.print_rounded, size: 15),
                    label: Text('Print $total Label${total != 1 ? 's' : ''}',
                        style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary, foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                      elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ]),
              );
              }),
            ]),
          ),
          ),
          ),
        );
      }),
    ).then((_) => statusTimer?.cancel());
  }

  Widget _miniNumField(TextEditingController ctrl, String suffix, double width) => Container(
    width: width,
    height: 30,
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(7), border: Border.all(color: AppColors.border)),
    child: Row(children: [
      Expanded(child: TextFormField(
        controller: ctrl, keyboardType: TextInputType.number, textAlign: TextAlign.center,
        style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textDark),
        decoration: const InputDecoration(isDense: true, border: InputBorder.none, contentPadding: EdgeInsets.symmetric(vertical: 6, horizontal: 4)),
      )),
      if (suffix.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 5),
        child: Text(suffix, style: GoogleFonts.inter(fontSize: 10, color: AppColors.textMuted))),
    ]),
  );

  Future<void> _printAllBarcodesWithQty(List<_BarcodeTarget> targets, Map<String, int> qtys,
      {double labelW = 58, double labelH = 30, int labelsPerRow = 1, String? printerName}) async {
    if (targets.isEmpty) return;

    // Raw path: if a network label printer is configured, send TSPL/ZPL straight
    // to it over TCP:9100 — pixel-perfect, no driver, no preview needed.
    final profile = LabelPrinterService.cached;
    if (profile.isRaw) {
      final dest = profile.isUsb ? profile.queue : profile.host;
      final items = <LabelItem>[
        for (final t in targets)
          LabelItem(
            barcodeValue: t.barcodeValue,
            name: t.name,
            price: '$_currencySymbol${t.price.toStringAsFixed(2)}',
            count: qtys[t.key] ?? 1,
          ),
      ];
      final spec = LabelSpec(labelWmm: labelW, labelHmm: labelH, columns: labelsPerRow, gapMm: _barcodeGapMm);
      // Better a warning than a roll of labels that won't scan at the counter.
      final warn = LabelPrinterService.fitWarning(items, spec, profile.dpi);
      try {
        await LabelPrinterService.printBatch(items, spec, profile);
        if (mounted) {
          _showToast(warn == null ? 'Sent to $dest' : 'Sent to $dest — $warn');
        }
      } catch (e) {
        if (mounted) _showToast('Printer $dest failed: $e', isError: true);
      }
      return;
    }

    final regularData = await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');
    final boldData    = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
    final regular = pw.Font.ttf(regularData);
    final bold    = pw.Font.ttf(boldData);

    final doc = pw.Document();
    // labelW x labelH = ONE sticker. A multi-across roll has a die-cut GAP
    // between columns, so the page must be perRow stickers PLUS those gaps —
    // that is the real liner width (e.g. 3 × 35mm + 2 × 2mm = 109mm). Assuming
    // zero gap makes every column after the first land short of its sticker,
    // and the error accumulates across the row.
    // Paper width is derived from the stock, not typed: one sticker's width ×
    // how many sit across. 30mm × 3 = 90mm. Gap is the VERTICAL gap between
    // rows (the printer's sensor mark) and takes no part in the width.
    const gapMm = 0.0;
    const marginMm = 0.0;
    final gap = gapMm * PdfPageFormat.mm;
    final margin = marginMm * PdfPageFormat.mm;
    final cellW = labelW * PdfPageFormat.mm;
    final cellH = labelH * PdfPageFormat.mm;
    final pageW = labelsPerRow * cellW;
    final pageH = cellH;
    final pageFormat = PdfPageFormat(pageW, pageH);
    final pad = 0.5 * PdfPageFormat.mm;

    // Collect all labels across all products in order
    final allLabels = <pw.Widget>[];
    for (final t in targets) {
      final count = qtys[t.key] ?? 1;
      final barcodeVal = t.barcodeValue;
      String svgStr;
      try {
        svgStr = bc.Barcode.ean13().toSvg(barcodeVal, width: 200, height: 80, drawText: false);
      } catch (_) {
        svgStr = bc.Barcode.code128().toSvg(barcodeVal, width: 200, height: 80, drawText: false);
      }
      // Quiet zone scaled to the sticker instead of a flat 5mm, which ate a
      // third of a 30mm label and left the bars too fine to scan.
      final innerPad =
          (cellW * 0.06).clamp(1.5 * PdfPageFormat.mm, 4.0 * PdfPageFormat.mm);
      pw.Widget labelCell() => pw.Container(
        width: cellW, height: cellH,
        padding: pw.EdgeInsets.symmetric(horizontal: innerPad, vertical: 1.5 * PdfPageFormat.mm),
        child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
          pw.SvgImage(svg: svgStr, width: (cellW - innerPad * 2), height: (cellH - 2 * PdfPageFormat.mm) * 0.62),
          // maxLines:1 — a long name would otherwise wrap and push the price
          // off the bottom of the sticker onto the die-cut gap.
          pw.Text(t.name, maxLines: 1, style: pw.TextStyle(font: bold, fontSize: 4.5, letterSpacing: 0.4), textAlign: pw.TextAlign.center),
          pw.Text('$_currencySymbol${t.price.toStringAsFixed(2)}', style: pw.TextStyle(font: bold, fontSize: 4.5), textAlign: pw.TextAlign.center),
        ]),
      );
      for (int i = 0; i < count; i++) allLabels.add(labelCell());
    }

    for (int start = 0; start < allLabels.length; start += labelsPerRow) {
      final rowCells = allLabels.sublist(start, (start + labelsPerRow).clamp(0, allLabels.length));
      doc.addPage(pw.Page(
        pageFormat: pageFormat,
        margin: pw.EdgeInsets.symmetric(horizontal: margin),
        build: (_) {
          final cells = <pw.Widget>[];
          for (int i = 0; i < rowCells.length; i++) {
            if (i > 0) cells.add(pw.SizedBox(width: gap));
            cells.add(rowCells[i]);
          }
          return pw.Row(children: cells);
        },
      ));
    }

    final bytes = await doc.save();
    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Container(
          width: 400,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Text('Print Preview',
                    style: GoogleFonts.manrope(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded, size: 20),
                  style: IconButton.styleFrom(foregroundColor: AppColors.textMuted),
                ),
              ]),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: double.infinity,
                  height: 260,
                  child: PdfPreview(
                    build: (_) async => bytes,
                    canChangePageFormat: false,
                    canChangeOrientation: false,
                    canDebug: false,
                    allowPrinting: false,
                    allowSharing: false,
                    scrollViewDecoration: const BoxDecoration(color: Color(0xFFF5F5F5)),
                    pdfPreviewPageDecoration: BoxDecoration(
                      color: Colors.white,
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 6, offset: const Offset(0, 2))],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: const BorderSide(color: AppColors.border),
                    foregroundColor: AppColors.textDark,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: Text('Cancel', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500)),
                )),
                const SizedBox(width: 10),
                Expanded(child: ElevatedButton.icon(
                  onPressed: () async {
                    // System Default resolves to the OS default printer in _printPdfBytes.
                    final targetPrinter = printerName ?? 'System Default';
                    Navigator.pop(ctx);
                    final sheetW = marginMm * 2 + labelsPerRow * labelW + (labelsPerRow - 1) * gapMm;
                    final sheetH = labelH;
                    await _printPdfBytes(
                      bytes: bytes,
                      printerName: targetPrinter,
                      widthPt: sheetW / 25.4 * 72,
                      heightPt: sheetH / 25.4 * 72,
                    );
                  },
                  icon: const Icon(Icons.print_rounded, size: 15),
                  label: Text('Print', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary, foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                )),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  // ── Inventory View ───────────────────────────────────────────────────────────

  Widget _buildInventoryView() {
    final lowStock   = _products.where((p) => p.stock > 0 && p.stock < 10).length;
    final outOfStock = _products.where((p) => p.stock == 0).length;

    final filtered = _products.where((p) {
      final matchCat = _inventoryCategoryFilter == 'All' || p.category == _inventoryCategoryFilter;
      if (!matchCat) return false;
      if (_inventorySearchQuery.isEmpty) return true;
      final q = _inventorySearchQuery.toLowerCase();
      return p.name.toLowerCase().contains(q) ||
          p.sku.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q) ||
          p.barcodeNo.contains(q);
    }).toList();

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Inventory', style: GoogleFonts.manrope(
                  fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.textDark)),
              const SizedBox(height: 2),
              Text('${_products.length} products in catalogue',
                  style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted)),
            ]),
            const Spacer(),
            // Stats + Print Barcodes row
            Container(
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _statCell('${_products.length}', 'TOTAL', AppColors.textDark, first: true),
                _statDivider(),
                _statCell('$lowStock', 'LOW STOCK', const Color(0xFFF59E0B)),
                _statDivider(),
                _statCell('$outOfStock', 'OUT OF STOCK', AppColors.error, last: true),
              ]),
            ),
          ]),
          const SizedBox(height: 18),
          // Search bar
          Container(
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: TextField(
              onChanged: (v) => setState(() => _inventorySearchQuery = v),
              style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
              decoration: InputDecoration(
                hintText: 'Search by name, SKU or category...',
                hintStyle: GoogleFonts.inter(color: AppColors.textMuted, fontSize: 13),
                prefixIcon: const Icon(Icons.search_rounded,
                    color: AppColors.textMuted, size: 18),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Category chips row
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              _inventoryCategoryChip('All'),
              ..._userCategories.map((cat) => Padding(
                padding: const EdgeInsets.only(left: 8),
                child: _inventoryCategoryChip(cat, editable: true),
              )),
            ]),
          ),
          const SizedBox(height: 16),
          // Product grid
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.only(bottom: 16),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 210,
                childAspectRatio: 0.82,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
              ),
              itemCount: filtered.length + 1,
              itemBuilder: (_, i) {
                if (i == 0) return _addProductCard();
                return _inventoryCard(filtered[i - 1]);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _inventoryCategoryChip(String label, {bool editable = false}) {
    final selected = _inventoryCategoryFilter == label;
    return _InventoryCatChip(
      label: label,
      selected: selected,
      editable: editable,
      onTap: () => setState(() => _inventoryCategoryFilter = label),
      onEdit: () => _showEditCategoryDialog(label),
    );
  }


  void _showEditCategoryDialog(String category) {
    final ctrl = TextEditingController(text: category);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text('Edit Category', style: GoogleFonts.manrope(
            fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textDark)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
          decoration: InputDecoration(
            hintText: 'Category name',
            hintStyle: GoogleFonts.inter(color: AppColors.textMuted, fontSize: 13),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.border)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await LocalDbService.deleteCategory(category);
              final affected = _products.where((p) => p.category == category).toList();
              for (final p in affected) {
                final updated = Product(id: p.id, name: p.name, price: p.price,
                    buyingPrice: p.buyingPrice, taxPercent: p.taxPercent,
                    category: '', emoji: p.emoji, sku: p.sku, stock: p.stock,
                    description: p.description);
                await LocalDbService.updateProduct(updated);
              }
              setState(() {
                _userCategories.remove(category);
                for (int i = 0; i < _products.length; i++) {
                  if (_products[i].category == category) {
                    _products[i] = Product(id: _products[i].id, name: _products[i].name,
                        price: _products[i].price, buyingPrice: _products[i].buyingPrice,
                        taxPercent: _products[i].taxPercent, category: '',
                        emoji: _products[i].emoji, sku: _products[i].sku, stock: _products[i].stock,
                        description: _products[i].description);
                  }
                }
                if (_inventoryCategoryFilter == category) _inventoryCategoryFilter = 'All';
              });
              ConnectivityService.instance.syncNow();
            },
            child: Text('Delete', style: GoogleFonts.inter(
                color: AppColors.error, fontWeight: FontWeight.w500)),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx),
              child: Text('Cancel', style: GoogleFonts.inter(color: AppColors.textMuted))),
          ElevatedButton(
            onPressed: () async {
              final newName = ctrl.text.trim();
              if (newName.isEmpty || newName == category) {
                Navigator.pop(ctx);
                return;
              }
              Navigator.pop(ctx);
              await LocalDbService.renameCategory(category, newName);
              final affected = _products.where((p) => p.category == category).toList();
              for (final p in affected) {
                final updated = Product(id: p.id, name: p.name, price: p.price,
                    buyingPrice: p.buyingPrice, taxPercent: p.taxPercent,
                    category: newName, emoji: p.emoji, sku: p.sku, stock: p.stock,
                    description: p.description);
                await LocalDbService.updateProduct(updated);
              }
              setState(() {
                final idx = _userCategories.indexOf(category);
                if (idx != -1) _userCategories[idx] = newName;
                for (int i = 0; i < _products.length; i++) {
                  if (_products[i].category == category) {
                    _products[i] = Product(id: _products[i].id, name: _products[i].name,
                        price: _products[i].price, buyingPrice: _products[i].buyingPrice,
                        taxPercent: _products[i].taxPercent, category: newName,
                        emoji: _products[i].emoji, sku: _products[i].sku, stock: _products[i].stock,
                        description: _products[i].description);
                  }
                }
                if (_inventoryCategoryFilter == category) _inventoryCategoryFilter = newName;
              });
              ConnectivityService.instance.syncNow();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary, foregroundColor: Colors.white,
              elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
            child: Text('Rename', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Widget _statCell(String value, String label, Color color, {bool first = false, bool last = false}) {
    return Padding(
      padding: EdgeInsets.only(left: first ? 20 : 16, right: last ? 20 : 16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value,
              style: GoogleFonts.manrope(fontSize: 17, fontWeight: FontWeight.w700, color: color)),
          const SizedBox(height: 1),
          Text(label,
              style: GoogleFonts.inter(fontSize: 9, color: AppColors.textMuted, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
        ],
      ),
    );
  }

  Widget _statDivider() => Container(width: 1, height: 24, color: AppColors.border);

  Widget _colHeader(String text) => Text(text,
      style: GoogleFonts.inter(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: AppColors.textMuted,
          letterSpacing: 0.8));

  Widget _addProductCard() {
    return GestureDetector(
      onTap: _showAddProductDialog,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border, width: 1.5),
          boxShadow: [BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 6, offset: const Offset(0, 2))],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 48, height: 48,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.07),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.add_rounded,
                  color: AppColors.primary, size: 24),
            ),
            const SizedBox(height: 12),
            Text('Add Product',
                style: GoogleFonts.manrope(fontSize: 13,
                    fontWeight: FontWeight.w700, color: AppColors.primary)),
            const SizedBox(height: 4),
            Text('Tap to add new item',
                style: GoogleFonts.inter(fontSize: 11, color: AppColors.textMuted)),
          ],
        ),
      ),
    );
  }

  /// Price shown on an inventory card. A product whose pricing lives on its
  /// variants keeps price 0 on the base row, so showing p.price would read
  /// "₹0.00" for a perfectly priced product — show the variants' range instead.
  /// Display only: no stored price is read differently or changed anywhere else.
  String _cardPriceLabel(Product p) {
    if (p.price > 0 || p.variants.isEmpty) return _fmtComma(p.price);
    final prices = p.variants.map((v) => v.price).where((x) => x > 0).toList()..sort();
    if (prices.isEmpty) return _fmtComma(p.price);
    if (prices.first == prices.last) return _fmtComma(prices.first);
    return '${_fmtComma(prices.first)} – ${_fmtComma(prices.last)}';
  }

  Widget _inventoryCard(Product p) {
    // The badge carries the stock count itself, shaded by status: red = out,
    // amber = low, green = healthy. Same thresholds as before.
    final statusLabel = '${p.stock} ${p.unit}';
    final (statusColor, statusBg) = p.stock == 0
        ? (AppColors.error, AppColors.error.withValues(alpha: 0.12))
        : p.stock < 10
            ? (const Color(0xFFF59E0B), const Color(0xFFF59E0B).withValues(alpha: 0.12))
            : (AppColors.success, AppColors.success.withValues(alpha: 0.12));
    final topRank = _topProductsToday.indexWhere((t) => t.$1 == p.name);
    final topMedal = topRank == 0 ? '🥇' : topRank == 1 ? '🥈' : topRank == 2 ? '🥉' : null;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
        boxShadow: [BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6, offset: const Offset(0, 2))],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 44, height: 44,
                child: p.emoji.startsWith('/')
                    ? Image.file(File(p.emoji), fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _MediumInitialsBox(name: p.name, radius: 10))
                    : _MediumInitialsBox(name: p.name, radius: 10),
              ),
            ),
            const Spacer(),
            PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.more_vert_rounded,
                  size: 16, color: AppColors.textMuted),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              color: Colors.white,
              itemBuilder: (_) => [
                PopupMenuItem(value: 'edit', height: 38,
                    child: Row(children: [
                      const Icon(Icons.edit_outlined, size: 14, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Text('Edit', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark)),
                    ])),
                PopupMenuItem(value: 'stock', height: 38,
                    child: Row(children: [
                      const Icon(Icons.add_box_outlined, size: 14, color: AppColors.accentBlue),
                      const SizedBox(width: 8),
                      Text('Update Stock', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark)),
                    ])),
                PopupMenuItem(value: 'delete', height: 38,
                    child: Row(children: [
                      const Icon(Icons.delete_outline_rounded, size: 14, color: AppColors.error),
                      const SizedBox(width: 8),
                      Text('Delete', style: GoogleFonts.inter(fontSize: 13, color: AppColors.error)),
                    ])),
              ],
              onSelected: (v) async {
                if (v == 'edit') {
                  _showEditProductDialog(p);
                } else if (v == 'stock') {
                  _showUpdateStockDialog(p);
                } else if (v == 'delete') {
                  _confirmDeleteProduct(p);
                }
              },
            ),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                  color: statusBg, borderRadius: BorderRadius.circular(100)),
              child: Text(statusLabel, style: GoogleFonts.inter(
                  fontSize: 10, fontWeight: FontWeight.w700,
                  color: statusColor, letterSpacing: 0.2)),
            ),
            if (topMedal != null) ...[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF8E1),
                  borderRadius: BorderRadius.circular(100),
                  border: Border.all(color: const Color(0xFFFFD54F), width: 0.8),
                ),
                child: Text('$topMedal Top', style: GoogleFonts.inter(
                    fontSize: 9, fontWeight: FontWeight.w700,
                    color: const Color(0xFF9E7D00), letterSpacing: 0.2)),
              ),
            ],
          ]),
          const SizedBox(height: 10),
          Text(p.name,
              maxLines: 2, overflow: TextOverflow.ellipsis,
              style: GoogleFonts.manrope(fontSize: 13,
                  fontWeight: FontWeight.w700, color: AppColors.textDark)),
          const SizedBox(height: 3),
          Text(p.sku, style: GoogleFonts.inter(
              fontSize: 11, color: AppColors.textMuted)),
          const Spacer(),
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.accentBlue.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(p.category, style: GoogleFonts.inter(
                  fontSize: 10, fontWeight: FontWeight.w600,
                  color: AppColors.accentBlue)),
            ),
          ]),
          const SizedBox(height: 10),
          // Full amount across the whole card width — the stock count moved up
          // into the status badge, so nothing competes for room here. FittedBox
          // shrinks the text rather than ellipsising it, so the price is never
          // cut off.
          Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(_cardPriceLabel(p), maxLines: 1,
                  style: GoogleFonts.manrope(fontSize: 14,
                      fontWeight: FontWeight.w800, color: AppColors.textDark)),
            ),
          ),
        ],
      ),
    );
  }

  // ── Edit / Delete Product ─────────────────────────────────────────────────────

  void _showPrintBarcodeDialog(Product p) {
    int qty = p.stock > 0 ? p.stock : 1;
    int labelsPerRow = _barcodePerRow;
    final labelWCtrl = TextEditingController(text: _barcodeLabelW.toStringAsFixed(_barcodeLabelW == _barcodeLabelW.truncateToDouble() ? 0 : 1));
    final labelHCtrl = TextEditingController(text: _barcodeLabelH.toStringAsFixed(_barcodeLabelH == _barcodeLabelH.truncateToDouble() ? 0 : 1));
    final qtyCtrl = TextEditingController(text: '$qty');
    final perRowCtrl = TextEditingController(text: '$labelsPerRow');
    final gapCtrl = TextEditingController(text: _barcodeGapMm.toStringAsFixed(_barcodeGapMm == _barcodeGapMm.truncateToDouble() ? 0 : 1));
    List<String> availablePrinters = ['System Default'];
    String selectedDialogPrinter = _barcodePrinter;

    // helper for clean stepper
    Widget _stepper({required TextEditingController ctrl, required int val, required VoidCallback onDec, required VoidCallback onInc, required ValueChanged<String> onChange}) =>
      Container(
        decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          InkWell(onTap: onDec, borderRadius: const BorderRadius.horizontal(left: Radius.circular(9)),
            child: Container(width: 34, height: 38, alignment: Alignment.center,
              child: Icon(Icons.remove_rounded, size: 15, color: val > 1 ? AppColors.textDark : AppColors.textMuted))),
          Container(width: 1, height: 24, color: AppColors.border),
          SizedBox(width: 52, height: 38, child: Center(child: TextFormField(
            controller: ctrl, keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textDark),
            decoration: const InputDecoration(isDense: true, border: InputBorder.none, contentPadding: EdgeInsets.zero),
            onChanged: onChange,
          ))),
          Container(width: 1, height: 24, color: AppColors.border),
          InkWell(onTap: onInc, borderRadius: const BorderRadius.horizontal(right: Radius.circular(9)),
            child: Container(width: 34, height: 38, alignment: Alignment.center,
              child: const Icon(Icons.add_rounded, size: 15, color: AppColors.textDark))),
        ]),
      );

    Widget _field(String label, TextEditingController ctrl) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.textMuted)),
        const SizedBox(height: 5),
        TextFormField(
          controller: ctrl, keyboardType: TextInputType.number,
          style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.textDark),
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            filled: true, fillColor: AppColors.surfaceVariant,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
          ),
        ),
      ],
    );

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          if (availablePrinters.length <= 1) {
            Printing.listPrinters().then((list) {
              final names = <String>['System Default', ...list.map((p) => p.name)];
              if (ctx.mounted) setLocal(() {
                availablePrinters = names;
                if (names.contains(_barcodePrinter)) selectedDialogPrinter = _barcodePrinter;
              });
            });
          }
          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            elevation: 0,
            child: Container(
            width: 360,
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(children: [
                  Text('Print Barcode', style: GoogleFonts.manrope(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textDark)),
                  const Spacer(),
                  InkWell(
                    onTap: () => Navigator.pop(ctx),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      width: 30, height: 30,
                      decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(8)),
                      child: const Icon(Icons.close_rounded, size: 16, color: AppColors.textMuted),
                    ),
                  ),
                ]),
                const SizedBox(height: 16),
                // Barcode preview
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  decoration: BoxDecoration(color: const Color(0xFFF7F7F7), borderRadius: BorderRadius.circular(12)),
                  child: Center(
                    child: Container(
                      width: 210,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white, borderRadius: BorderRadius.circular(8),
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 12, offset: const Offset(0, 3))],
                      ),
                      child: Column(children: [
                        Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(fontSize: 9, fontWeight: FontWeight.w600, color: Colors.black87)),
                        const SizedBox(height: 6),
                        SizedBox(height: 48, width: double.infinity, child: CustomPaint(painter: _BarcodePainter(p.sku))),
                        const SizedBox(height: 4),
                        Text(p.sku, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.black, letterSpacing: 1.5, fontFamily: 'Courier')),
                        Text('$_currencySymbol${p.price.toStringAsFixed(2)}',
                            style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.black87)),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                // Quantity + Per Row
                Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Quantity', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.textMuted)),
                    const SizedBox(height: 5),
                    _stepper(
                      ctrl: qtyCtrl, val: qty,
                      onDec: qty > 1 ? () => setLocal(() { qty--; qtyCtrl.text = '$qty'; }) : () {},
                      onInc: () => setLocal(() { qty++; qtyCtrl.text = '$qty'; }),
                      onChange: (v) { final n = int.tryParse(v); if (n != null && n > 0) setLocal(() => qty = n); },
                    ),
                  ])),
                  const SizedBox(width: 12),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Per Row', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.textMuted)),
                    const SizedBox(height: 5),
                    _stepper(
                      ctrl: perRowCtrl, val: labelsPerRow,
                      onDec: labelsPerRow > 1 ? () => setLocal(() { labelsPerRow--; perRowCtrl.text = '$labelsPerRow'; }) : () {},
                      onInc: () => setLocal(() { labelsPerRow++; perRowCtrl.text = '$labelsPerRow'; }),
                      onChange: (v) { final n = int.tryParse(v); if (n != null && n >= 1) setLocal(() => labelsPerRow = n); },
                    ),
                  ]),
                ]),
                const SizedBox(height: 14),
                // Label size
                Row(children: [
                  Expanded(child: _field('Width (mm)', labelWCtrl)),
                  const SizedBox(width: 10),
                  Expanded(child: _field('Height (mm)', labelHCtrl)),
                  const SizedBox(width: 10),
                  Expanded(child: _field('Gap (mm)', gapCtrl)),
                ]),
                const SizedBox(height: 8),
                // Paper width is derived, never typed: width × per row.
                Builder(builder: (_) {
                  final w = double.tryParse(labelWCtrl.text) ?? _barcodeLabelW;
                  final n = int.tryParse(perRowCtrl.text) ?? labelsPerRow;
                  final total = w * n;
                  return Text(
                    'Paper width: ${w.toStringAsFixed(w == w.truncateToDouble() ? 0 : 1)}mm × $n '
                    '= ${total.toStringAsFixed(total == total.truncateToDouble() ? 0 : 1)}mm',
                    style: GoogleFonts.inter(fontSize: 11, color: AppColors.textMuted),
                  );
                }),
                const SizedBox(height: 14),
                // Printer — styled like a segmented/filled selector
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Printer', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.textMuted)),
                  const SizedBox(height: 5),
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceVariant,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border, width: 1),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: ButtonTheme(
                        alignedDropdown: true,
                        child: DropdownButton<String>(
                          value: availablePrinters.contains(selectedDialogPrinter) ? selectedDialogPrinter : 'System Default',
                          isExpanded: true,
                          items: availablePrinters.map((name) => DropdownMenuItem(
                            value: name,
                            child: Row(children: [
                              Icon(
                                name == 'System Default' ? Icons.print_outlined : Icons.print_rounded,
                                size: 14,
                                color: name == selectedDialogPrinter ? AppColors.primary : AppColors.textMuted,
                              ),
                              const SizedBox(width: 8),
                              Expanded(child: Text(name,
                                style: GoogleFonts.inter(fontSize: 13,
                                  color: name == selectedDialogPrinter ? AppColors.primary : AppColors.textDark,
                                  fontWeight: name == selectedDialogPrinter ? FontWeight.w600 : FontWeight.w400),
                                overflow: TextOverflow.ellipsis)),
                            ]),
                          )).toList(),
                          onChanged: (v) => setLocal(() => selectedDialogPrinter = v ?? 'System Default'),
                          style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                          isDense: true,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppColors.textMuted),
                          selectedItemBuilder: (ctx) => availablePrinters.map((name) => Align(
                            alignment: Alignment.centerLeft,
                            child: Text(name, style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark, fontWeight: FontWeight.w500), overflow: TextOverflow.ellipsis),
                          )).toList(),
                        ),
                      ),
                    ),
                  ),
                ]),
                const SizedBox(height: 20),
                // Buttons
                Row(children: [
                  Expanded(child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      side: const BorderSide(color: AppColors.border),
                      foregroundColor: AppColors.textMuted,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text('Cancel', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500)),
                  )),
                  const SizedBox(width: 10),
                  Expanded(child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      // Fall back to the saved label size, not to 58×30 — a
                      // blank field must not silently print at the default
                      // size on stock that is a different width.
                      final w = double.tryParse(labelWCtrl.text) ?? _barcodeLabelW;
                      final h = double.tryParse(labelHCtrl.text) ?? _barcodeLabelH;
                      final finalQty = int.tryParse(qtyCtrl.text) ?? qty;
                      final finalPerRow = int.tryParse(perRowCtrl.text) ?? labelsPerRow;
                      final finalGap = double.tryParse(gapCtrl.text) ?? _barcodeGapMm;
                      // Persist last-used barcode settings
                      setState(() {
                        _barcodeLabelW = w;
                        _barcodeLabelH = h;
                        _barcodePerRow = finalPerRow;
                        _barcodeGapMm = finalGap;
                        _barcodePrinter = selectedDialogPrinter;
                      });
                      LabelPrinterService.saveBarcodeSettings({
                        'labelW': w, 'labelH': h, 'perRow': finalPerRow, 'gapMm': finalGap,
                        'printer': selectedDialogPrinter,
                      });
                      _printBarcode(p, quantity: finalQty, labelW: w, labelH: h, labelsPerRow: finalPerRow, printerName: selectedDialogPrinter);
                    },
                    icon: const Icon(Icons.print_rounded, size: 15),
                    label: Text('Print ${int.tryParse(qtyCtrl.text) ?? qty} Label${(int.tryParse(qtyCtrl.text) ?? qty) > 1 ? 's' : ''}',
                        style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  )),
                ]),
              ],
            ),
          ),
        );
        },
      ),
    );
  }

  Future<void> _printBarcode(Product p, {int quantity = 1, double labelW = 58, double labelH = 30, int labelsPerRow = 1, String? printerName}) async {
    final barcodeVal = p.barcodeNo.isNotEmpty ? p.barcodeNo : p.sku;
    String svgStr;
    try {
      svgStr = bc.Barcode.ean13().toSvg(barcodeVal, width: 200, height: 60, drawText: false);
    } catch (_) {
      svgStr = bc.Barcode.code128().toSvg(barcodeVal, width: 200, height: 60, drawText: false);
    }

    final regularData = await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');
    final boldData    = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
    final regular = pw.Font.ttf(regularData);
    final bold    = pw.Font.ttf(boldData);

    final doc = pw.Document();
    // labelW x labelH = ONE sticker; the page is perRow stickers PLUS the
    // die-cut gaps between them, which is the real liner width.
    // Paper width is derived from the stock, not typed: one sticker's width ×
    // how many sit across. 30mm × 3 = 90mm. Gap is the VERTICAL gap between
    // rows (the printer's sensor mark) and takes no part in the width.
    const gapMm = 0.0;
    const marginMm = 0.0;
    final gap = gapMm * PdfPageFormat.mm;
    final margin = marginMm * PdfPageFormat.mm;
    final cellW = labelW * PdfPageFormat.mm;
    final cellH = labelH * PdfPageFormat.mm;
    final pageW = labelsPerRow * cellW;
    final pageH = cellH;
    final pageFormat = PdfPageFormat(pageW, pageH);

    // Quiet zone scaled to the sticker (see the bulk print path).
    final pad =
        (cellW * 0.06).clamp(1.5 * PdfPageFormat.mm, 4.0 * PdfPageFormat.mm);
    pw.Widget labelCell() => pw.Container(
      width: cellW,
      height: cellH,
      padding: pw.EdgeInsets.symmetric(horizontal: pad, vertical: 1.5 * PdfPageFormat.mm),
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        children: [
          pw.SvgImage(svg: svgStr, width: cellW - pad * 2, height: (cellH - 2 * PdfPageFormat.mm) * 0.62),
          // maxLines:1 — see _printAllBarcodesWithQty.
          pw.Text(p.name, maxLines: 1, style: pw.TextStyle(font: bold, fontSize: 4.5, letterSpacing: 0.4), textAlign: pw.TextAlign.center),
          pw.Text('$_currencySymbol${p.price.toStringAsFixed(2)}', style: pw.TextStyle(font: bold, fontSize: 4.5), textAlign: pw.TextAlign.center),
        ],
      ),
    );

    int printed = 0;
    while (printed < quantity) {
      final n = ((quantity - printed) < labelsPerRow) ? (quantity - printed) : labelsPerRow;
      doc.addPage(pw.Page(
        pageFormat: pageFormat,
        margin: pw.EdgeInsets.symmetric(horizontal: margin),
        build: (_) {
          final cells = <pw.Widget>[];
          for (int i = 0; i < n; i++) {
            if (i > 0) cells.add(pw.SizedBox(width: gap));
            cells.add(labelCell());
          }
          return pw.Row(children: cells);
        },
      ));
      printed += n;
    }

    final bytes = await doc.save();
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Container(
          width: 400,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Text('Print Preview',
                    style: GoogleFonts.manrope(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded, size: 20),
                  style: IconButton.styleFrom(foregroundColor: AppColors.textMuted),
                ),
              ]),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: double.infinity,
                  height: 260,
                  child: PdfPreview(
                    build: (_) async => bytes,
                    canChangePageFormat: false,
                    canChangeOrientation: false,
                    canDebug: false,
                    allowPrinting: false,
                    allowSharing: false,
                    scrollViewDecoration: const BoxDecoration(color: Color(0xFFF5F5F5)),
                    pdfPreviewPageDecoration: BoxDecoration(
                      color: Colors.white,
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 6, offset: const Offset(0, 2))],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: const BorderSide(color: AppColors.border),
                    foregroundColor: AppColors.textDark,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: Text('Cancel', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500)),
                )),
                const SizedBox(width: 10),
                Expanded(child: ElevatedButton.icon(
                  onPressed: () async {
                    // System Default resolves to the OS default printer in _printPdfBytes.
                    final targetPrinter = printerName ?? 'System Default';
                    Navigator.pop(ctx);
                    // Sheet dimensions must match the page the PDF was BUILT
                    // with (margin/gap above) — declaring a different paper
                    // size makes the driver rescale and shift every column.
                    final sheetW = marginMm * 2 + labelsPerRow * labelW + (labelsPerRow - 1) * gapMm;
                    final sheetH = labelH;
                    await _printPdfBytes(
                      bytes: bytes,
                      printerName: targetPrinter,
                      widthPt: sheetW / 25.4 * 72,
                      heightPt: sheetH / 25.4 * 72,
                    );
                  },
                  icon: const Icon(Icons.print_rounded, size: 15),
                  label: Text('Print', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                )),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _registerMacOSPaperSize(double wMm, double hMm) async {
    final wPt = wMm * 72.0 / 25.4;
    final hPt = hMm * 72.0 / 25.4;
    final key = 'BillCat_${wMm.round()}x${hMm.round()}';
    final displayName = '${wMm.round()} x ${hMm.round()} mm';

    // Clean up wrong entry from previous attempt, then write correct format
    // macOS custom papers use: id, name, width, height, top/bottom/left/right, custom, printer
    // Must use `defaults write` so cfprefsd picks it up immediately (PlistBuddy bypasses cache)
    await Process.run('/usr/bin/defaults',['delete', 'com.apple.print.custompapers', '0']);
    await Process.run('/usr/bin/defaults',['write', 'com.apple.print.custompapers', key,
      '{custom = 1; id = "$key"; name = "$displayName"; width = $wPt; height = $hPt; top = 0; bottom = 0; left = 0; right = 0; printer = "";}']);
  }

  Future<void> _printAllBarcodes(List<Product> products) async {
    if (products.isEmpty) return;

    final regularData = await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');
    final boldData    = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
    final regular = pw.Font.ttf(regularData);
    final bold    = pw.Font.ttf(boldData);

    final doc = pw.Document();
    final lw = 58 * PdfPageFormat.mm;
    final lh = 30 * PdfPageFormat.mm;
    // Use A4 so printer receives standard paper size
    const pageFormat = PdfPageFormat.a4;
    const pageMargin = 8.0 * PdfPageFormat.mm;
    final cols = ((pageFormat.width - pageMargin * 2) / lw).floor().clamp(1, 999);
    final rowsPerPage = ((pageFormat.height - pageMargin * 2) / lh).floor().clamp(1, 999);

    final allLabels = <pw.Widget>[];
    for (final p in products) {
      final barcodeVal = p.barcodeNo.isNotEmpty ? p.barcodeNo : p.sku;
      String svgStr;
      try {
        svgStr = bc.Barcode.ean13().toSvg(barcodeVal, width: 200, height: 80, drawText: false);
      } catch (_) {
        svgStr = bc.Barcode.code128().toSvg(barcodeVal, width: 200, height: 80, drawText: false);
      }
      allLabels.add(pw.Container(
        width: lw, height: lh,
        padding: pw.EdgeInsets.symmetric(horizontal: 5 * PdfPageFormat.mm, vertical: 1.5 * PdfPageFormat.mm),
        child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
          pw.SvgImage(svg: svgStr, width: lw - 10 * PdfPageFormat.mm, height: 17 * PdfPageFormat.mm),
          pw.SizedBox(height: 1 * PdfPageFormat.mm),
          pw.Text(p.sku, style: pw.TextStyle(font: bold, fontSize: 7), textAlign: pw.TextAlign.center),
          pw.Text(p.name, maxLines: 1, style: pw.TextStyle(font: regular, fontSize: 6), textAlign: pw.TextAlign.center),
          pw.Text('$_currencySymbol${p.price.toStringAsFixed(2)}', style: pw.TextStyle(font: bold, fontSize: 7), textAlign: pw.TextAlign.center),
        ]),
      ));
    }

    final labelsPerPage = cols * rowsPerPage;
    for (int start = 0; start < allLabels.length; start += labelsPerPage) {
      final chunk = allLabels.sublist(start, (start + labelsPerPage).clamp(0, allLabels.length));
      doc.addPage(pw.Page(
        pageFormat: pageFormat,
        margin: const pw.EdgeInsets.all(pageMargin),
        build: (_) {
          final rows = <pw.Widget>[];
          for (int r = 0; r * cols < chunk.length; r++) {
            final rowCells = chunk.skip(r * cols).take(cols).toList();
            rows.add(pw.Row(children: rowCells));
          }
          return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: rows);
        },
      ));
    }

    final bytes = await doc.save();
    // System Default resolves to the OS default printer in _printPdfBytes.
    final sheetW3 = 2.0 * 2 + _barcodePerRow * _barcodeLabelW + (_barcodePerRow - 1) * 0.5;
    final sheetH3 = _barcodeLabelH;
    await _printPdfBytes(
      bytes: bytes,
      printerName: _barcodePrinter,
      widthPt: sheetW3 / 25.4 * 72,
      heightPt: sheetH3 / 25.4 * 72,
    );
  }

  /// Prints already-rendered PDF [bytes] to a named printer using the OS print
  /// system (CUPS on macOS / Windows spooler) via the printing package — avoids
  /// shelling out to `lpr`, which fails inside restricted app environments.
  Future<void> _printPdfBytes({
    required Uint8List bytes,
    required String printerName,
    Printer? printerObj,
    double? widthPt,
    double? heightPt,
    String jobName = 'BillCat Labels',
  }) async {
    try {
      Printer? target = printerObj;
      if (target == null) {
        final list = await Printing.listPrinters();
        if (printerName.isEmpty || printerName == 'System Default') {
          // Fall back to the OS default printer, or the only printer available.
          for (final p in list) { if (p.isDefault) { target = p; break; } }
          if (target == null && list.length == 1) target = list.first;
        } else {
          for (final p in list) { if (p.name == printerName) { target = p; break; } }
          // Saved printer no longer on this machine → fall back to default.
          if (target == null) {
            for (final p in list) { if (p.isDefault) { target = p; break; } }
          }
        }
      }
      if (target == null) {
        if (mounted) _showToast('No printer available — add one in System Settings', isError: true);
        return;
      }
      final fmt = (widthPt != null && heightPt != null && widthPt > 0 && heightPt > 0)
          ? PdfPageFormat(widthPt, heightPt)
          : PdfPageFormat.a4;
      // usePrinterSettings:true → the printer uses its OWN configured label
      // media, which is what every driver reliably renders. Forcing a custom
      // page size (false) makes many drivers accept the job but print nothing.
      // Exact app-controlled sizing (multi-across) is handled by the raw
      // TSPL/ZPL network path instead.
      final ok = await Printing.directPrintPdf(
        printer: target,
        onLayout: (_) async => bytes,
        name: jobName,
        format: fmt,
        usePrinterSettings: true,
      );
      if (!mounted) return;
      _showToast(ok ? 'Sent to $printerName' : 'Print was cancelled', isError: !ok);
    } catch (e) {
      if (mounted) _showToast('Print failed: $e', isError: true);
    }
  }

  /// Adds incoming stock to [p] and records it against a dealer. Only ever adds
  /// — the existing quantity is never overwritten, so a mistyped figure can't
  /// wipe real stock. Editing a quantity outright is still done in Edit Product.
  void _showUpdateStockDialog(Product p) {
    final addCtrls = <String, TextEditingController>{
      for (final v in p.variants) v.id: TextEditingController(),
    };
    final baseCtrl = TextEditingController();
    final costCtrl = TextEditingController(
        text: p.buyingPrice > 0 ? p.buyingPrice.toStringAsFixed(2) : '');
    String dealer = p.supplier;

    int addedFor(String id) => int.tryParse(addCtrls[id]!.text.trim()) ?? 0;
    int addedBase() => int.tryParse(baseCtrl.text.trim()) ?? 0;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
        final totalAdded = p.variants.isEmpty
            ? addedBase()
            : p.variants.fold<int>(0, (s, v) => s + addedFor(v.id));
        final cost = double.tryParse(costCtrl.text) ?? 0;
        final dealerNames = [for (final d in _reportDealers) d.name];
        if (dealer.isNotEmpty && !dealerNames.contains(dealer)) {
          dealerNames.insert(0, dealer);
        }
        return Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: SizedBox(
            width: 440,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(
                    width: 34, height: 34,
                    decoration: BoxDecoration(
                        color: AppColors.accentBlue.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(9)),
                    child: const Icon(Icons.add_box_outlined, size: 18, color: AppColors.accentBlue),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Update Stock', style: GoogleFonts.manrope(
                        fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textDark)),
                    Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted)),
                  ])),
                  GestureDetector(
                    onTap: () => Navigator.pop(ctx),
                    child: const Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
                  ),
                ]),
                const SizedBox(height: 20),
                Row(children: [
                  Expanded(child: Text('IN STOCK NOW', style: _dealerColHead())),
                  SizedBox(width: 80, child: Text('ADD', textAlign: TextAlign.center, style: _dealerColHead())),
                  SizedBox(width: 56, child: Text('NEW', textAlign: TextAlign.right, style: _dealerColHead())),
                ]),
                const SizedBox(height: 4),
                const Divider(height: 1, color: AppColors.border),
                if (p.variants.isEmpty)
                  _stockAddRow(p.unit, p.stock, baseCtrl, addedBase(), setLocal)
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: SingleChildScrollView(
                      child: Column(children: [
                        for (final v in p.variants)
                          _stockAddRow(v.name, v.stock, addCtrls[v.id]!, addedFor(v.id), setLocal),
                      ]),
                    ),
                  ),
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 16),
                _dlgLabel('DEALER / SUPPLIER'),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  value: dealer.isEmpty ? null : dealer,
                  isExpanded: true,
                  items: [
                    for (final n in dealerNames)
                      DropdownMenuItem(value: n, child: Text(n, maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark))),
                    DropdownMenuItem(value: '__add_dealer__',
                        child: Row(children: [
                          const Icon(Icons.add_rounded, size: 14, color: AppColors.accentBlue),
                          const SizedBox(width: 6),
                          Text('Add Dealer', style: GoogleFonts.inter(
                              fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.accentBlue)),
                        ])),
                  ],
                  onChanged: (v) async {
                    if (v == '__add_dealer__') {
                      final added = await _showQuickAddDealerDialog(ctx);
                      if (added != null && added.isNotEmpty) {
                        setLocal(() => dealer = added);
                      }
                    } else if (v != null) {
                      setLocal(() => dealer = v);
                    }
                  },
                  decoration: _dlgInputDecor('Select dealer'),
                  style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                  dropdownColor: Colors.white,
                ),
                const SizedBox(height: 14),
                _dlgLabel('BUYING PRICE ($_currencySymbol) PER UNIT'),
                const SizedBox(height: 6),
                TextField(
                  controller: costCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  onChanged: (_) => setLocal(() {}),
                  style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                  decoration: _dlgInputDecor('0.00'),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text('$totalAdded ${p.unit} × ${_fmtComma(cost)}',
                        style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted)),
                    Text(_fmtComma(cost * totalAdded), style: GoogleFonts.manrope(
                        fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.textDark)),
                  ]),
                ),
                const SizedBox(height: 20),
                Row(children: [
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text('Cancel', style: GoogleFonts.inter(
                        fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textMuted)),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: totalAdded <= 0
                        ? null
                        : () async {
                            Navigator.pop(ctx);
                            await _applyStockUpdate(p,
                                baseAdd: addedBase(),
                                variantAdds: {
                                  for (final v in p.variants) v.id: addedFor(v.id)
                                },
                                dealerName: dealer,
                                unitCost: cost);
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.border,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    ),
                    child: Text('Add Stock', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
                ]),
              ]),
            ),
          ),
        );
      }),
    );
  }

  Widget _stockAddRow(String label, int current, TextEditingController ctrl,
      int added, StateSetter setLocal) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.textDark)),
          Text('$current now', style: GoogleFonts.inter(fontSize: 10.5, color: AppColors.textMuted)),
        ])),
        SizedBox(
          width: 80,
          child: TextField(
            controller: ctrl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textAlign: TextAlign.center,
            onChanged: (_) => setLocal(() {}),
            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textDark),
            decoration: InputDecoration(
              isDense: true,
              hintText: '0',
              hintStyle: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted),
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              filled: true,
              fillColor: AppColors.surfaceVariant,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
            ),
          ),
        ),
        SizedBox(
          width: 56,
          child: Text('${current + added}', textAlign: TextAlign.right,
              style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700,
                  color: added > 0 ? AppColors.success : AppColors.textMuted)),
        ),
      ]),
    );
  }

  /// Writes the new quantities and files the incoming stock against the dealer.
  Future<void> _applyStockUpdate(Product p,
      {required int baseAdd,
      required Map<String, int> variantAdds,
      required String dealerName,
      required double unitCost}) async {
    final newVariants = [
      for (final v in p.variants) v.copyWith(stock: v.stock + (variantAdds[v.id] ?? 0)),
    ];
    final added = p.variants.isEmpty
        ? baseAdd
        : variantAdds.values.fold<int>(0, (s, n) => s + n);
    if (added <= 0) return;
    final updated = p.variants.isEmpty
        ? p.copyWith(stock: p.stock + baseAdd)
        : p.copyWith(
            stock: newVariants.fold<int>(0, (s, v) => s + v.stock),
            variants: newVariants);
    await LocalDbService.updateProduct(updated);

    // File it against the dealer, mirroring how Add Product records a purchase.
    final matches = _reportDealers
        .where((d) => d.name.toLowerCase() == dealerName.trim().toLowerCase())
        .toList();
    if (matches.isNotEmpty && unitCost > 0) {
      final dealer = matches.first;
      final now = DateTime.now();
      final lines = p.variants.isEmpty
          ? [(p.name, baseAdd)]
          : [
              for (final v in p.variants)
                if ((variantAdds[v.id] ?? 0) > 0) ('${p.name} · ${v.name}', variantAdds[v.id]!)
            ];
      for (final (label, qty) in lines) {
        await LocalDbService.insertDealerPurchase(DealerPurchase(
          id: const Uuid().v4(),
          dealerId: dealer.id,
          dealerName: dealer.name,
          productId: p.id,
          productName: label,
          qty: qty,
          unitCost: unitCost,
          amount: unitCost * qty,
          source: 'product',
          purchaseDate: now,
          createdAt: now,
        ));
      }
      await LocalDbService.recordDealerPurchase(
          dealer.id, unitCost * added, unitCost * added);
      await _loadReportDealers();
    }
    ConnectivityService.instance.syncNow();
    _loadProducts();
    _loadDashboardData();
    if (mounted) _showToast('$added ${p.unit} added to ${p.name}');
  }

  void _confirmDeleteProduct(Product p) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text('Delete "${p.name}"?', style: GoogleFonts.manrope(
            fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textDark)),
        content: Text('This will permanently remove the product from your inventory.',
            style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context),
              child: Text('Cancel', style: GoogleFonts.inter(color: AppColors.textMuted))),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await LocalDbService.deleteProduct(p.id);
              ConnectivityService.instance.syncNow();
              setState(() => _products.removeWhere((x) => x.id == p.id));
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error, foregroundColor: Colors.white,
              elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
            child: Text('Delete', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  // ── Variants editor (shared by Add + Edit product dialogs) ────────────────

  /// Compact variant dropdown shown next to the Product Name field.
  /// Value -1 = Default (base product); 0..n select a variant; -2 = add new.
  Widget _variantDropdown({
    required List<_VariantDraft> drafts,
    required int selVar,
    required void Function(int) onSelect,
    required StateSetter setLocal,
  }) {
    // No "Default" row: the base product is the rest state (box shows an
    // "Add variant" button); when a variant is selected the box becomes an
    // editable name field so it can be renamed in place. The suffix menu
    // switches between existing variants and adds new ones.
    final bool variantSelected = selVar >= 0 && selVar < drafts.length;

    void addVariant() {
      setLocal(() {
        drafts.add(_VariantDraft());
        _variantNameEditing = true; // a brand-new variant opens ready to type
        onSelect(drafts.length - 1);
      });
      // Focus the box so the user types the new variant's name right here.
      WidgetsBinding.instance.addPostFrameCallback((_) => _variantNameFocus.requestFocus());
    }

    // Dropdown-style menu (the ▾) to switch variants or add another.
    Widget variantsMenu() => PopupMenuButton<int>(
      tooltip: 'Variants',
      padding: EdgeInsets.zero,
      color: Colors.white,
      icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppColors.textMuted),
      onSelected: (v) {
        if (v == -2) {
          addVariant();
        } else {
          _variantNameEditing = false; // switching variants leaves edit mode
          onSelect(v);
        }
      },
      itemBuilder: (_) => [
        ...List.generate(drafts.length, (i) {
          final nm = drafts[i].name.text.trim().isEmpty ? 'Variant ${i + 1}' : drafts[i].name.text.trim();
          return PopupMenuItem(value: i, child: Text(nm, overflow: TextOverflow.ellipsis, style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark)));
        }),
        if (drafts.isNotEmpty) const PopupMenuDivider(),
        PopupMenuItem(value: -2, child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.add_rounded, size: 14, color: AppColors.accentBlue),
          const SizedBox(width: 6),
          Text('Add variant', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.accentBlue)),
        ])),
      ],
    );

    if (variantSelected) {
      final nameCtrl = drafts[selVar].name;
      final placeholder = 'Variant ${selVar + 1}';

      // "+" adds another variant without going through the ▾ menu.
      Widget addBtn() => Padding(
        padding: const EdgeInsets.only(left: 8, right: 2),
        child: InkWell(
          onTap: addVariant,
          borderRadius: BorderRadius.circular(6),
          child: const Padding(
            padding: EdgeInsets.all(3),
            child: Icon(Icons.add_rounded, size: 16, color: AppColors.accentBlue),
          ),
        ),
      );

      if (_variantNameEditing) {
        // Typing renames the selected variant live.
        return TextField(
          controller: nameCtrl,
          focusNode: _variantNameFocus,
          style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
          onChanged: (_) => setLocal(() {}),
          onSubmitted: (_) => setLocal(() => _variantNameEditing = false),
          onTapOutside: (_) {
            if (_variantNameEditing) setLocal(() => _variantNameEditing = false);
          },
          decoration: _dlgInputDecor(placeholder).copyWith(
            prefixIcon: addBtn(),
            prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
            suffixIcon: variantsMenu(),
            suffixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          ),
        );
      }

      // Rest state: plain text. Tapping the name switches to editing.
      final shown = nameCtrl.text.trim();
      return InputDecorator(
        decoration: _dlgInputDecor('').copyWith(
          prefixIcon: addBtn(),
          prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
          suffixIcon: variantsMenu(),
          suffixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 34),
        ),
        child: InkWell(
          onTap: () {
            setLocal(() => _variantNameEditing = true);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _variantNameFocus.requestFocus();
              // Select all so a rename can just be typed over.
              nameCtrl.selection = TextSelection(
                  baseOffset: 0, extentOffset: nameCtrl.text.length);
            });
          },
          child: SizedBox(
            width: double.infinity,
            child: Text(
              shown.isEmpty ? placeholder : shown,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: shown.isEmpty ? AppColors.textMuted : AppColors.textDark,
              ),
            ),
          ),
        ),
      );
    }

    // Base product: an "Add variant" button (plus the menu if variants exist
    // elsewhere to switch back to them).
    return InkWell(
      onTap: addVariant,
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: _dlgInputDecor('').copyWith(
          suffixIcon: drafts.isEmpty ? null : variantsMenu(),
          suffixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 34),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.add_rounded, size: 14, color: AppColors.accentBlue),
          const SizedBox(width: 6),
          Flexible(child: Text('Add variant', overflow: TextOverflow.ellipsis, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.accentBlue))),
        ]),
      ),
    );
  }

  /// The "Price & stock below apply to this variant · Remove" line.
  /// (Renaming happens inline in the VARIANT box, so there's no Rename link.)
  Widget _variantEditNote({
    required List<_VariantDraft> drafts,
    required int selVar,
    required void Function(int) onSelect,
    required StateSetter setLocal,
  }) {
    if (selVar < 0 || selVar >= drafts.length) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(children: [
        Expanded(child: Text('Price & stock below apply to this variant',
            style: GoogleFonts.inter(fontSize: 11, color: AppColors.textMuted))),
        GestureDetector(
          onTap: () => setLocal(() {
            drafts.removeAt(selVar);
            onSelect(-1);
          }),
          child: Text('Remove', style: GoogleFonts.inter(fontSize: 11.5, fontWeight: FontWeight.w600, color: const Color(0xFFFF3B30))),
        ),
      ]),
    );
  }

  /// Dealer/Supplier + Purchase Date fields shown on the product form.
  Widget _supplierAndDateRow({
    required TextEditingController supplierCtrl,
    required DateTime? purchaseDate,
    required void Function(DateTime?) onPickDate,
    FocusNode? supplierFocus,
    VoidCallback? onSupplierSubmitted,
  }) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _dlgLabel('DEALER / SUPPLIER'),
      const SizedBox(height: 6),
      // Picked from the dealers already saved under Reports → Dealers.
      // supplierCtrl stays the single source of truth so every caller (and the
      // product's `supplier` string) keeps working unchanged.
      StatefulBuilder(builder: (fctx, setField) {
        final current = supplierCtrl.text.trim();
        // Deduplicated: two dealers saved under the same name would give the
        // dropdown two items matching `value`, which trips its assertion.
        final names = <String>{for (final d in _reportDealers) d.name}.toList();
        // A supplier typed before this became a dropdown must still show.
        if (current.isNotEmpty && !names.contains(current)) names.insert(0, current);
        return DropdownButtonFormField<String>(
          value: current.isEmpty ? null : current,
          focusNode: supplierFocus,
          isExpanded: true,
          items: [
            if (current.isNotEmpty)
              DropdownMenuItem(value: '__none__',
                  child: Text('No dealer',
                      style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted))),
            ...names.map((n) => DropdownMenuItem(value: n,
                child: Text(n, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark)))),
            DropdownMenuItem(value: '__add_dealer__',
                child: Row(children: [
                  const Icon(Icons.add_rounded, size: 14, color: AppColors.accentBlue),
                  const SizedBox(width: 6),
                  Text('Add Dealer', style: GoogleFonts.inter(
                      fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.accentBlue)),
                ])),
          ],
          onChanged: (v) async {
            if (v == '__add_dealer__') {
              final added = await _showQuickAddDealerDialog(fctx);
              if (added != null && added.isNotEmpty) {
                supplierCtrl.text = added;
                setField(() {});
                onSupplierSubmitted?.call();
              }
            } else if (v == '__none__') {
              supplierCtrl.text = '';
              setField(() {});
            } else if (v != null) {
              supplierCtrl.text = v;
              setField(() {});
              onSupplierSubmitted?.call();
            }
          },
          decoration: _dlgInputDecor('Select dealer'),
          style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
          dropdownColor: Colors.white,
        );
      }),
      const SizedBox(height: 16),
      _dlgLabel('PURCHASE DATE'),
      const SizedBox(height: 6),
      Builder(builder: (ctx) => GestureDetector(
        onTap: () async {
          final now = DateTime.now();
          final picked = await showDatePicker(
            context: ctx,
            initialDate: purchaseDate ?? now,
            firstDate: DateTime(now.year - 5),
            lastDate: DateTime(now.year + 1),
          );
          if (picked != null) onPickDate(picked);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(children: [
            const Icon(Icons.calendar_today_outlined, size: 15, color: AppColors.textMuted),
            const SizedBox(width: 10),
            Text(purchaseDate != null ? _fmtDate(purchaseDate) : 'Select purchase date',
                style: GoogleFonts.inter(fontSize: 13, color: purchaseDate != null ? AppColors.textDark : AppColors.textMuted)),
            const Spacer(),
            if (purchaseDate != null)
              GestureDetector(
                onTap: () => onPickDate(null),
                child: const Icon(Icons.close_rounded, size: 15, color: AppColors.textMuted),
              ),
          ]),
        ),
      )),
    ]);
  }

  /// Convert drafts → variants, deriving SKU/barcode from the parent when blank.
  List<ProductVariant> _buildVariantsFromDrafts(
      List<_VariantDraft> drafts, String parentSku, double parentPrice) {
    final out = <ProductVariant>[];
    for (final d in drafts) {
      final vname = d.name.text.trim();
      if (vname.isEmpty) continue;
      final vsku = d.sku.text.trim();
      out.add(ProductVariant(
        id: d.id.isNotEmpty ? d.id : 'v${DateTime.now().microsecondsSinceEpoch}${out.length}',
        name: vname,
        price: double.tryParse(d.price.text) ?? parentPrice,
        stock: int.tryParse(d.stock.text) ?? 0,
        sku: vsku.isNotEmpty ? vsku : (parentSku.isNotEmpty ? '$parentSku-$vname' : vname),
        barcodeNo: d.barcodeNo,
      ));
    }
    return out;
  }

  void _showEditProductDialog(Product p) {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: p.name);
    final skuCtrl = TextEditingController(text: p.sku);
    final priceCtrl = TextEditingController(text: p.price.toStringAsFixed(2));
    final buyingPriceCtrl = TextEditingController(text: p.buyingPrice > 0 ? p.buyingPrice.toStringAsFixed(2) : '');
    final taxPercentCtrl = TextEditingController(text: p.taxPercent > 0 ? p.taxPercent.toStringAsFixed(2) : '');
    final stockCtrl = TextEditingController(text: '${p.stock}');
    List<String> tags = p.description.isNotEmpty
        ? p.description.split(RegExp(r'[,\n]')).map((t) => t.trim()).where((t) => t.isNotEmpty).toList()
        : [];
    final tagInputCtrl = TextEditingController();
    final tagFocusNode = FocusNode();
    bool isAddingTag = false;
    String emoji = p.emoji;
    String category = _userCategories.contains(p.category) ? p.category : (_userCategories..add(p.category)).last;
    String unit = kProductUnits.contains(p.unit) ? p.unit : 'pcs';
    final barcodeNoCtrl = TextEditingController(text: p.barcodeNo);
    final supplierCtrl = TextEditingController(text: p.supplier);
    // Fall back to today ("date of adding") when the product has no date set.
    DateTime? purchaseDate = p.purchaseDate ?? DateTime.now();
    final variantDrafts = p.variants.map(_VariantDraft.fromVariant).toList();
    // Show the first saved variant on open so existing variants are visible
    // (there's no "Default" row now); -1 = base product when there are none.
    int selVar = variantDrafts.isNotEmpty ? 0 : -1;
    _variantNameEditing = false; // every open starts in read mode

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
        final activeVar = (selVar >= 0 && selVar < variantDrafts.length) ? variantDrafts[selVar] : null;
        final priceController = activeVar?.price ?? priceCtrl;
        final stockController = activeVar?.stock ?? stockCtrl;
        final skuController = activeVar?.sku ?? skuCtrl;
        return Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
                  decoration: const BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                    border: Border(bottom: BorderSide(color: AppColors.border)),
                  ),
                  child: Row(children: [
                    const Icon(Icons.edit_outlined, color: AppColors.primary, size: 20),
                    const SizedBox(width: 10),
                    Text('Edit Product', style: GoogleFonts.manrope(
                        fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
                      style: IconButton.styleFrom(minimumSize: const Size(32,32), padding: EdgeInsets.zero),
                    ),
                  ]),
                ),
                Flexible(
                  child: SingleChildScrollView(
                  padding: const EdgeInsets.all(28),
                  child: Form(
                    key: formKey,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _dlgLabel('IMAGE'),
                          const SizedBox(height: 6),
                          GestureDetector(
                            onTap: () async {
                              final r = await FilePicker.platform.pickFiles(type: FileType.image);
                              if (r?.files.single.path != null) {
                                final copied = await LocalDbService.copyImageToAppDir(r!.files.single.path!);
                                setLocal(() => emoji = copied);
                              }
                            },
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                width: 64, height: 64,
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceVariant,
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: emoji.startsWith('/')
                                    ? Image.file(File(emoji), fit: BoxFit.cover,
                                        width: 64, height: 64,
                                        errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_outlined, color: AppColors.textMuted)))
                                    : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                        emoji.isNotEmpty
                                            ? Text(emoji, style: const TextStyle(fontSize: 24))
                                            : Icon(Icons.add_photo_alternate_outlined,
                                                color: AppColors.textMuted, size: 22),
                                        if (emoji.isEmpty) ...[
                                          const SizedBox(height: 3),
                                          Text('Photo', style: GoogleFonts.inter(fontSize: 9, color: AppColors.textMuted)),
                                        ]
                                      ]),
                              ),
                            ),
                          ),
                        ]),
                        const SizedBox(width: 14),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Expanded(flex: 2, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              _dlgLabel('PRODUCT NAME'),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: nameCtrl,
                                textInputAction: TextInputAction.next,
                                onFieldSubmitted: (_) => FocusScope.of(ctx).nextFocus(),
                                validator: (v) => v != null && v.trim().isNotEmpty ? null : 'Required',
                                style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                                decoration: _dlgInputDecor('e.g. Wireless Keyboard'),
                              ),
                            ])),
                            const SizedBox(width: 14),
                            SizedBox(width: 150, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              _dlgLabel('VARIANT'),
                              const SizedBox(height: 6),
                              _variantDropdown(drafts: variantDrafts, selVar: selVar, onSelect: (v) => setLocal(() => selVar = v), setLocal: setLocal),
                            ])),
                          ]),
                          _variantEditNote(drafts: variantDrafts, selVar: selVar, onSelect: (v) => setLocal(() => selVar = v), setLocal: setLocal),
                        ])),
                      ]),
                      const SizedBox(height: 16),
                      Row(children: [
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _dlgLabel('SKU'),
                          const SizedBox(height: 6),
                          TextFormField(controller: skuController,
                              textInputAction: TextInputAction.next,
                              onFieldSubmitted: (_) => FocusScope.of(ctx).nextFocus(),
                              style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                              decoration: _dlgInputDecor('e.g. WK-00123')),
                        ])),
                        const SizedBox(width: 14),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _dlgLabel('CATEGORY'),
                          const SizedBox(height: 6),
                          DropdownButtonFormField<String>(
                            value: category.isEmpty ? null : category,
                            items: [
                              ..._userCategories.map((c) => DropdownMenuItem(value: c,
                                  child: Text(c, style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark)))),
                              DropdownMenuItem(value: '__add__',
                                  child: Row(children: [
                                    const Icon(Icons.add_rounded, size: 14, color: AppColors.accentBlue),
                                    const SizedBox(width: 6),
                                    Text('Add Category', style: GoogleFonts.inter(
                                        fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.accentBlue)),
                                  ])),
                            ],
                            onChanged: (v) async {
                              if (v == '__add__') {
                                final newCat = await _showAddCategoryDialog(ctx);
                                if (newCat != null && newCat.isNotEmpty) {
                                  if (!_userCategories.contains(newCat)) {
                                    await LocalDbService.saveCategory(newCat);
                                    ConnectivityService.instance.syncNow();
                                    setState(() => _userCategories.add(newCat));
                                  }
                                  setLocal(() => category = newCat);
                                }
                              } else if (v != null) setLocal(() => category = v);
                            },
                            decoration: _dlgInputDecor('Category'),
                            style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                            dropdownColor: Colors.white,
                          ),
                        ])),
                      ]),
                      const SizedBox(height: 16),
                      _supplierAndDateRow(
                        supplierCtrl: supplierCtrl,
                        purchaseDate: purchaseDate,
                        onPickDate: (d) => setLocal(() => purchaseDate = d),
                      ),
                      const SizedBox(height: 16),
                      Row(children: [
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _dlgLabel(activeVar != null ? 'VARIANT PRICE ($_currencySymbol)' : 'SELLING PRICE ($_currencySymbol)'),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: priceController,
                            textInputAction: TextInputAction.next,
                            onFieldSubmitted: (_) => FocusScope.of(ctx).nextFocus(),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                            validator: (v) => activeVar != null || (v != null && v.isNotEmpty && double.tryParse(v) != null) ? null : 'Required',
                            style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                            decoration: _dlgInputDecor('0.00'),
                          ),
                        ])),
                        const SizedBox(width: 14),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _dlgLabel(activeVar != null ? 'VARIANT STOCK' : 'STOCK QTY'),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: stockController,
                            textInputAction: TextInputAction.next,
                            onFieldSubmitted: (_) => FocusScope.of(ctx).nextFocus(),
                            enabled: activeVar != null || variantDrafts.isEmpty,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            validator: (v) => activeVar != null || variantDrafts.isNotEmpty || (v != null && v.isNotEmpty) ? null : 'Required',
                            style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                            decoration: _dlgInputDecor(activeVar == null && variantDrafts.isNotEmpty ? 'Auto (sum of variants)' : '0'),
                          ),
                        ])),
                        const SizedBox(width: 14),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _dlgLabel('UNIT'),
                          const SizedBox(height: 6),
                          _unitDropdown(unit, (v) => setLocal(() => unit = v)),
                        ])),
                      ]),
                      const SizedBox(height: 16),
                      Row(children: [
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _dlgLabel('BUYING PRICE ($_currencySymbol)'),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: buyingPriceCtrl,
                            textInputAction: TextInputAction.next,
                            onFieldSubmitted: (_) => FocusScope.of(ctx).nextFocus(),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                            style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                            decoration: _dlgInputDecor('0.00'),
                          ),
                        ])),
                        const SizedBox(width: 14),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _dlgLabel('TAX (%)'),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: taxPercentCtrl,
                            textInputAction: TextInputAction.done,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                            style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                            decoration: _dlgInputDecor('0.00'),
                          ),
                        ])),
                      ]),
                      const SizedBox(height: 16),
                      _dlgLabel('TAGS'),
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          ...List.generate(tags.length, (i) {
                            const tagColors = [
                              Color(0xFF6366F1), Color(0xFF10B981), Color(0xFFF59E0B),
                              Color(0xFFEF4444), Color(0xFF3B82F6), Color(0xFFEC4899),
                              Color(0xFF8B5CF6), Color(0xFF14B8A6), Color(0xFFF97316),
                            ];
                            final c = tagColors[i % tagColors.length];
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: c.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: c.withValues(alpha: 0.4)),
                              ),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Text(tags[i], style: GoogleFonts.inter(fontSize: 12, color: c, fontWeight: FontWeight.w600)),
                                const SizedBox(width: 5),
                                GestureDetector(
                                  onTap: () => setLocal(() => tags.removeAt(i)),
                                  child: Icon(Icons.close_rounded, size: 13, color: c),
                                ),
                              ]),
                            );
                          }),
                          if (isAddingTag)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceVariant,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: AppColors.primary.withValues(alpha: 0.5)),
                              ),
                              child: SizedBox(
                                width: 160,
                                child: TextField(
                                  controller: tagInputCtrl,
                                  focusNode: tagFocusNode,
                                  style: GoogleFonts.inter(fontSize: 12, color: AppColors.textDark),
                                  decoration: InputDecoration(
                                    hintText: 'Type tag…',
                                    hintStyle: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted),
                                    border: InputBorder.none,
                                    isDense: true,
                                    contentPadding: EdgeInsets.zero,
                                  ),
                                  onSubmitted: (v) {
                                    final t = v.trim();
                                    if (t.isNotEmpty && !tags.contains(t)) tags.add(t);
                                    tagInputCtrl.clear();
                                    setLocal(() => isAddingTag = false);
                                  },
                                ),
                              ),
                            )
                          else
                            GestureDetector(
                              onTap: () { setLocal(() => isAddingTag = true); Future.delayed(const Duration(milliseconds: 50), () => tagFocusNode.requestFocus()); },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceVariant,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: AppColors.border, style: BorderStyle.solid),
                                ),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  const Icon(Icons.add_rounded, size: 13, color: AppColors.textMuted),
                                  const SizedBox(width: 4),
                                  Text('Add tag', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted, fontWeight: FontWeight.w500)),
                                ]),
                              ),
                            ),
                        ]),
                      ),
                    ]),
                  ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
                  decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: AppColors.border))),
                  child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    TextButton(onPressed: () => Navigator.pop(ctx),
                        child: Text('Cancel', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted, fontWeight: FontWeight.w500))),
                    const SizedBox(width: 12),
                    ElevatedButton(
                      onPressed: () async {
                        if (!formKey.currentState!.validate()) return;
                        final newBarcodeNo = barcodeNoCtrl.text.trim().isNotEmpty
                          ? barcodeNoCtrl.text.trim()
                          : await LocalDbService.getNextBarcodeNo();
                        final basePrice = double.tryParse(priceCtrl.text) ?? 0;
                        final baseSku = skuCtrl.text.trim().isEmpty ? p.sku : skuCtrl.text.trim();
                        final variants = _buildVariantsFromDrafts(variantDrafts, baseSku, basePrice);
                        // With variants, total stock is the sum of variant stocks.
                        final effectiveStock = variants.isNotEmpty
                            ? variants.fold<int>(0, (s, v) => s + v.stock)
                            : (int.tryParse(stockCtrl.text) ?? 0);
                        final updated = Product(
                          id: p.id,
                          name: nameCtrl.text.trim(),
                          price: basePrice,
                          buyingPrice: double.tryParse(buyingPriceCtrl.text) ?? 0.0,
                          taxPercent: double.tryParse(taxPercentCtrl.text) ?? 0.0,
                          category: category,
                          emoji: emoji,
                          sku: baseSku,
                          stock: effectiveStock,
                          description: tags.join(', '),
                          unit: unit,
                          barcodeNo: newBarcodeNo,
                          supplier: supplierCtrl.text.trim(),
                          purchaseDate: purchaseDate,
                          variants: variants,
                        );
                        await LocalDbService.updateProduct(updated);
                        ConnectivityService.instance.syncNow();
                        if (!ctx.mounted) return;
                        setState(() {
                          final idx = _products.indexWhere((x) => x.id == p.id);
                          if (idx != -1) _products[idx] = updated;
                        });
                        Navigator.pop(ctx);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary, foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        elevation: 0,
                      ),
                      child: Text('Update Changes', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600)),
                    ),
                  ]),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  // ── Bulk Add Products ─────────────────────────────────────────────────────────

  /// Standard GST slabs offered per row. Purely a picker — the rate is stored
  /// on the product exactly as chosen and no tax maths happens here.
  static const List<double> _kBulkGstSlabs = [0, 5, 12, 18, 28];

  void _showBulkAddDialog() {
    _drainBulkDisposals();
    final firstCategory = _userCategories.isNotEmpty ? _userCategories.first : '';
    // Reopening picks the draft back up; only a first open seeds blank rows.
    if (_bulkRows.isEmpty) {
      _bulkRows.addAll([
        for (var i = 0; i < 3; i++) _BulkAddRow(category: firstCategory),
      ]);
      _bulkPurchaseDate = DateTime.now();
    }
    final rows = _bulkRows;
    final dealerCtrl = _bulkDealerCtrl;
    final invoiceCtrl = _bulkInvoiceCtrl;
    DateTime? purchaseDate = _bulkPurchaseDate;
    bool saving = false;
    // Whether this batch counts toward Reports -> GST. On by default: a
    // purchase from a dealer normally carries claimable input GST.
    bool inGstReport = true;
    // Set the first time Add Product is pressed with something missing: the
    // red outlines are a pointer to what the refused save needed, so an
    // untouched sheet must open unmarked.
    bool triedSave = false;
    final addRowsCtrl = TextEditingController(text: '1');
    // Taxable value as printed on the supplier's GST invoice, typed once for
    // the whole bill.
    final taxableCtrl = TextEditingController();
    // Set once anything reaches the database: those rows are products now, so
    // the draft must not come back the next time the sheet is opened.
    bool savedAny = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
        final filled = rows.where((r) => r.name.text.trim().isNotEmpty).toList();
        // A GST bill needs the supplier on record; these only prompt, they do
        // not block the save.
        final lacksDealer = inGstReport && dealerCtrl.text.trim().isEmpty;
        final lacksInvoice = inGstReport && invoiceCtrl.text.trim().isEmpty;
        // Taxable value of the batch: what the stock is worth at selling price,
        // shown only as a running total for the GST report. Nothing is derived
        // from it and no tax is added or removed.
        // What the batch is worth before tax, derived from the GST-inclusive
        // buying prices. Used only as the hint while nothing has been typed:
        // the supplier's invoice is the authority, so a typed figure wins.
        final derivedTaxable = filled.fold<double>(0, (sum, r) {
          final cost = double.tryParse(r.buying.text.trim()) ?? 0;
          final gross = cost * r.totalStock;
          return sum + gross / (1 + r.gst / 100);
        });
        final typedTaxable = double.tryParse(taxableCtrl.text.trim()) ?? 0;
        // Flagged only when there is genuinely nothing to book. A figure
        // derived from the buying prices is a real value, so the box must not
        // be marked missing while it is showing one.
        final lacksTaxable =
            inGstReport && typedTaxable <= 0 && derivedTaxable <= 0;
        final needDealer = triedSave && lacksDealer;
        final needInvoice = triedSave && lacksInvoice;
        final needTaxable = triedSave && lacksTaxable;

        Future<void> submit() async {
          if (saving) return;
          if (filled.isEmpty) {
            _showToast('Fill in at least one row', isError: true);
            return;
          }
          if (inGstReport) {
            final missing = [
              if (lacksDealer) 'dealer name',
              if (lacksInvoice) 'supplier invoice no.',
              if (lacksTaxable) 'taxable value',
            ];
            if (missing.isNotEmpty) {
              // No toast: the fields themselves turn red, which says the same
              // thing without a message to dismiss.
              setLocal(() => triedSave = true);
              return;
            }
          }
          // Resolve every SKU up front so a clash aborts before anything is
          // written. A SKU typed by hand must be unique; an auto one bumps.
          final taken = <String>{for (final p in _products) p.sku};
          final resolved = <String>[];
          for (final r in filled) {
            final typed = r.sku.text.trim().toUpperCase();
            if (typed.isNotEmpty) {
              if (taken.contains(typed)) {
                _showToast('Row ${rows.indexOf(r) + 1}: SKU "$typed" already exists',
                    isError: true);
                return;
              }
              taken.add(typed);
              resolved.add(typed);
              continue;
            }
            var candidate = _generateUniqueSku(r.name.text.trim());
            if (taken.contains(candidate)) {
              final m = RegExp(r'^(.*?)(\d+)$').firstMatch(candidate);
              final prefix = m != null ? m.group(1)! : candidate;
              var n = m != null ? int.parse(m.group(2)!) : 1;
              do {
                n++;
                candidate = '$prefix${n.toString().padLeft(2, '0')}';
              } while (taken.contains(candidate));
            }
            taken.add(candidate);
            resolved.add(candidate);
          }

          setLocal(() => saving = true);
          final supplier = dealerCtrl.text.trim();
          final invoiceNo = invoiceCtrl.text.trim();
          final created = <Product>[];
          // Denominator for splitting a typed taxable value across the bill.
          final batchGross = filled.fold<double>(
              0,
              (sum, r) =>
                  sum +
                  (double.tryParse(r.buying.text.trim()) ?? 0) * r.totalStock);
          try {
            for (var i = 0; i < filled.length; i++) {
              final r = filled[i];
              final sku = resolved[i];
              final basePrice = double.tryParse(r.price.text.trim()) ?? 0;
              // The row's own VARIANT cell is variant one and takes the row's
              // price and stock; any extra variants carry their own.
              final variants = <ProductVariant>[];
              final firstVariant = r.variant.text.trim();
              if (firstVariant.isNotEmpty) {
                variants.add(ProductVariant(
                  id: 'v${DateTime.now().microsecondsSinceEpoch}0',
                  name: firstVariant,
                  price: basePrice,
                  stock: int.tryParse(r.stock.text.trim()) ?? 0,
                  sku: '$sku-$firstVariant',
                ));
              }
              variants.addAll(_buildVariantsFromDrafts(r.extraVariants, sku, basePrice));
              final effectiveStock = variants.isNotEmpty
                  ? variants.fold<int>(0, (s, v) => s + v.stock)
                  : (int.tryParse(r.stock.text.trim()) ?? 0);
              final product = Product(
                id: const Uuid().v4(),
                name: r.name.text.trim(),
                price: basePrice,
                buyingPrice: double.tryParse(r.buying.text.trim()) ?? 0.0,
                taxPercent: r.gst,
                hsn: r.hsn.text.trim(),
                category: r.category,
                emoji: '',
                sku: sku,
                stock: effectiveStock,
                unit: 'pcs',
                // Read one at a time: each insert moves the max the next read sees.
                barcodeNo: await LocalDbService.getNextBarcodeNo(),
                supplier: supplier,
                purchaseDate: purchaseDate,
                variants: variants,
              );
              await LocalDbService.insertProduct(product);
              created.add(product);
            }
            for (final p in created) {
              // Each product takes the share of the typed taxable value that
              // matches its share of the bill, so the stored values add back
              // up to exactly what was entered.
              final gross = p.buyingPrice * p.stock;
              final share = (typedTaxable > 0 && batchGross > 0)
                  ? typedTaxable * (gross / batchGross)
                  : 0.0;
              await _recordProductPurchase(p,
                  invoiceNo: invoiceNo,
                  inGstReport: inGstReport,
                  taxableValue: share);
            }
          } catch (e) {
            // Keep whatever did save rather than leaving the grid stuck behind
            // a disabled Cancel: commit those, close, and say what was missed.
            ConnectivityService.instance.syncNow();
            if (!ctx.mounted) return;
            if (created.isNotEmpty) setState(() => _products.addAll(created));
            savedAny = created.isNotEmpty;
            Navigator.pop(ctx);
            _showToast(
                'Saved ${created.length} of ${filled.length} — $e', isError: true);
            return;
          }
          ConnectivityService.instance.syncNow();
          if (!ctx.mounted) return;
          setState(() => _products.addAll(created));
          savedAny = true;
          Navigator.pop(ctx);
          _showToast(created.length == 1
              ? '${created.first.name} added to inventory'
              : '${created.length} products added to inventory');
        }

        // ── Grid cell builders ────────────────────────────────────────────────
        Widget gridField(
          TextEditingController c,
          String hint, {
          TextAlign align = TextAlign.left,
          bool number = false,
          void Function(String)? onChanged,
        }) =>
            TextField(
              controller: c,
              textAlign: align,
              enabled: !saving,
              keyboardType: number
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : TextInputType.text,
              // keyboardType alone filters nothing on desktop: without this a
              // typed word lands in a price or quantity and silently parses
              // as zero.
              inputFormatters: number ? _kDecimalOnly : null,
              // Enter walks the grid like Tab does: across a row, then on to
              // the next one, so a batch can be typed without the mouse.
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => FocusScope.of(ctx).nextFocus(),
              style: GoogleFonts.inter(fontSize: 12.5, color: AppColors.textDark),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: GoogleFonts.inter(
                    fontSize: 12.5,
                    color: AppColors.textMuted.withValues(alpha: 0.45)),
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
              ),
              onChanged: onChanged,
            );

        Widget headCell(String text, double width, {TextAlign align = TextAlign.left}) =>
            SizedBox(
              width: width,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(text,
                    textAlign: align,
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textMuted,
                      letterSpacing: 0.8,
                    )),
              ),
            );

        return Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: SizedBox(
            width: 1180,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header ────────────────────────────────────────────────────
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
                  decoration: const BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                    border: Border(bottom: BorderSide(color: AppColors.border)),
                  ),
                  child: Row(children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(Icons.playlist_add_rounded,
                          color: Colors.white, size: 19),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Bulk Add Products',
                            style: GoogleFonts.manrope(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark,
                            )),
                        const SizedBox(height: 2),
                        Text('One row per line of stock · use + on a row to add its variants',
                            style: GoogleFonts.inter(
                                fontSize: 12, color: AppColors.textMuted)),
                      ],
                    ),
                    const Spacer(),
                    // Empties the whole grid back to three blank rows. The
                    // dealer, invoice no. and date above are left alone — they
                    // describe the batch, not the products.
                    TextButton.icon(
                      onPressed: (saving || rows.every((r) => r.isEmpty))
                          ? null
                          : () => setLocal(() {
                                for (final r in rows) {
                                  r.dispose();
                                }
                                rows
                                  ..clear()
                                  ..addAll([
                                    for (var i = 0; i < 3; i++)
                                      _BulkAddRow(category: firstCategory),
                                  ]);
                              }),
                      icon: const Icon(Icons.refresh_rounded, size: 15),
                      label: Text('Clear products',
                          style: GoogleFonts.inter(
                              fontSize: 12.5, fontWeight: FontWeight.w600)),
                      style: TextButton.styleFrom(
                          foregroundColor: AppColors.textMuted,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          minimumSize: const Size(0, 32)),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      onPressed: saving ? null : () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded,
                          size: 18, color: AppColors.textMuted),
                      style: IconButton.styleFrom(
                          minimumSize: const Size(32, 32), padding: EdgeInsets.zero),
                    ),
                  ]),
                ),

                // ── Applies to all rows ───────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 20, 28, 4),
                  child: Row(children: [
                    SizedBox(
                      width: 150,
                      child: _dlgLabel('APPLIES TO ALL ROWS'),
                    ),
                    const SizedBox(width: 12),
                    // Dealer — type to filter the dealers already on file;
                    // a name that is not on the list is kept as typed.
                    Expanded(
                      child: Builder(builder: (fctx) {
                        final names = <String>{
                          for (final d in _reportDealers) d.name
                        }.toList()
                          ..sort((a, b) =>
                              a.toLowerCase().compareTo(b.toLowerCase()));
                        return LayoutBuilder(builder: (_, box) {
                          return RawAutocomplete<String>(
                            textEditingController: dealerCtrl,
                            focusNode: _bulkDealerFocus,
                            optionsBuilder: (v) {
                              final q = v.text.trim().toLowerCase();
                              final matches = (q.isEmpty
                                      ? names
                                      : names.where((n) =>
                                          n.toLowerCase().contains(q)))
                                  .toList();
                              // A name matching nothing is exactly when you
                              // want to add a dealer, so keep the popup open
                              // with only that row in it.
                              return matches.isEmpty
                                  ? const [_kAddDealerOnly]
                                  : matches;
                            },
                            onSelected: (_) => setLocal(() {}),
                            fieldViewBuilder:
                                (_, ctrl, node, onFieldSubmitted) => TextField(
                              controller: ctrl,
                              focusNode: node,
                              enabled: !saving,
                              onChanged: (_) => setLocal(() {}),
                              onSubmitted: (_) => onFieldSubmitted(),
                              style: GoogleFonts.inter(
                                  fontSize: 13, color: AppColors.textDark),
                              decoration: _dlgInputDecor(inGstReport
                                      ? 'Enter dealer name'
                                      : 'Select or type dealer')
                                  .copyWith(
                                enabledBorder:
                                    needDealer ? _dlgNeededBorder : null,
                                // Keeps the old dropdown's affordance: the
                                // list opens on focus, so the caret just
                                // takes focus, and gives it up to close.
                                // ExcludeFocus: a focusable button here takes
                                // the focus off the field on click, closing
                                // the very list it is meant to open.
                                suffixIcon: ExcludeFocus(
                                    child: IconButton(
                                  tooltip: 'Show dealers',
                                  onPressed: saving
                                      ? null
                                      : () {
                                          if (_bulkDealerFocus.hasFocus) {
                                            _bulkDealerFocus.unfocus();
                                          } else {
                                            _bulkDealerFocus.requestFocus();
                                            // RawAutocomplete rebuilds its
                                            // list only when the controller
                                            // notifies, so focus alone leaves
                                            // it empty. Touching the text and
                                            // putting it straight back is a
                                            // real change, which triggers it.
                                            final t = dealerCtrl.text;
                                            dealerCtrl.text = '$t ';
                                            dealerCtrl.text = t;
                                          }
                                          setLocal(() {});
                                        },
                                  icon: const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 18,
                                      color: AppColors.textMuted),
                                  style: IconButton.styleFrom(
                                      minimumSize: const Size(28, 28),
                                      padding: EdgeInsets.zero),
                                )),
                                suffixIconConstraints: const BoxConstraints(
                                    minWidth: 34, minHeight: 28),
                              ),
                            ),
                            optionsViewBuilder: (_, onSelected, options) =>
                                Align(
                              alignment: Alignment.topLeft,
                              child: Material(
                                elevation: 4,
                                borderRadius: BorderRadius.circular(10),
                                color: Colors.white,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                      maxHeight: 220, maxWidth: box.maxWidth),
                                  child: Builder(builder: (_) {
                                    final dealers = (options.length == 1 &&
                                            options.first == _kAddDealerOnly)
                                        ? const <String>[]
                                        : options.toList();
                                    return ListView.builder(
                                      padding: EdgeInsets.zero,
                                      shrinkWrap: true,
                                      itemCount: dealers.length + 1,
                                      itemBuilder: (_, i) {
                                        if (i == 0) {
                                          // Its own tap handler, never
                                          // onSelected: this row is an action,
                                          // not a name to put in the field.
                                          return InkWell(
                                            onTap: () async {
                                              _bulkDealerFocus.unfocus();
                                              final added =
                                                  await _showQuickAddDealerDialog(
                                                      fctx);
                                              if (added != null &&
                                                  added.isNotEmpty) {
                                                dealerCtrl.text = added;
                                              }
                                              setLocal(() {});
                                            },
                                            child: Container(
                                              padding: const EdgeInsets
                                                  .symmetric(
                                                  horizontal: 14,
                                                  vertical: 10),
                                              decoration: const BoxDecoration(
                                                border: Border(
                                                    bottom: BorderSide(
                                                        color: AppColors
                                                            .border)),
                                              ),
                                              child: Row(children: [
                                                const Icon(Icons.add_rounded,
                                                    size: 15,
                                                    color: AppColors
                                                        .accentBlue),
                                                const SizedBox(width: 8),
                                                Text('Add new dealer',
                                                    style: GoogleFonts.inter(
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: AppColors
                                                            .accentBlue)),
                                              ]),
                                            ),
                                          );
                                        }
                                        final o = dealers[i - 1];
                                        return InkWell(
                                          onTap: () => onSelected(o),
                                          child: Padding(
                                            padding:
                                                const EdgeInsets.symmetric(
                                                    horizontal: 14,
                                                    vertical: 10),
                                            child: Text(o,
                                                maxLines: 1,
                                                overflow:
                                                    TextOverflow.ellipsis,
                                                style: GoogleFonts.inter(
                                                    fontSize: 13,
                                                    color:
                                                        AppColors.textDark)),
                                          ),
                                        );
                                      },
                                    );
                                  }),
                                ),
                              ),
                            ),
                          );
                        });
                      }),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: invoiceCtrl,
                        enabled: !saving,
                        onChanged: (_) => setLocal(() {}),
                        textInputAction: TextInputAction.next,
                        onSubmitted: (_) => FocusScope.of(ctx).nextFocus(),
                        style: GoogleFonts.inter(
                            fontSize: 13, color: AppColors.textDark),
                        decoration: _dlgInputDecor(inGstReport
                                ? 'Enter supplier invoice no.'
                                : 'Supplier invoice no.')
                            .copyWith(
                          enabledBorder: needInvoice ? _dlgNeededBorder : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Builder(builder: (dctx) => GestureDetector(
                        onTap: saving
                            ? null
                            : () async {
                                final now = DateTime.now();
                                final picked = await showDatePicker(
                                  context: dctx,
                                  initialDate: purchaseDate ?? now,
                                  firstDate: DateTime(now.year - 5),
                                  lastDate: DateTime(now.year + 1),
                                );
                                if (picked != null) setLocal(() => purchaseDate = picked);
                              },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 13),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceVariant,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(children: [
                            const Icon(Icons.calendar_today_outlined,
                                size: 15, color: AppColors.textMuted),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                  purchaseDate != null
                                      ? _fmtDate(purchaseDate!)
                                      : 'Purchase date',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                      fontSize: 13,
                                      color: purchaseDate != null
                                          ? AppColors.textDark
                                          : AppColors.textMuted)),
                            ),
                            if (purchaseDate != null)
                              GestureDetector(
                                onTap: saving
                                    ? null
                                    : () => setLocal(() => purchaseDate = null),
                                child: const Icon(Icons.close_rounded,
                                    size: 15, color: AppColors.textMuted),
                              ),
                          ]),
                        ),
                      )),
                    ),
                    const SizedBox(width: 12),
                    // A GST bill is one whose input tax is claimable, so it
                    // needs the dealer and their invoice number on record.
                    // Off, the batch is still saved — it just stays out of
                    // Reports -> GST.
                    Container(
                      padding: const EdgeInsets.only(left: 12, right: 4),
                      height: 46,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text('GST Bill',
                            style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textDark)),
                        const SizedBox(width: 6),
                        Switch(
                          value: inGstReport,
                          onChanged: saving
                              ? null
                              : (v) => setLocal(() => inGstReport = v),
                          activeTrackColor: const Color(0xFF34C759),
                          activeThumbColor: Colors.white,
                        ),
                      ]),
                    ),
                  ]),
                ),

                // ── Grid ──────────────────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 16, 28, 0),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.border),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(children: [
                      // Column headings
                      Container(
                        height: 38,
                        decoration: const BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius:
                              BorderRadius.vertical(top: Radius.circular(11)),
                          border: Border(
                              bottom: BorderSide(color: AppColors.border)),
                        ),
                        child: Row(children: [
                          headCell('', 34),
                          Expanded(flex: 3, child: headCell('PRODUCT NAME', 200)),
                          Expanded(flex: 2, child: headCell('VARIANT', 140)),
                          headCell('SKU', 92),
                          headCell('HSN', 86),
                          headCell('CATEGORY', 140),
                          headCell('PRICE', 78, align: TextAlign.right),
                          headCell('GST', 72),
                          headCell('STOCK', 70, align: TextAlign.right),
                          headCell('BUYING', 84, align: TextAlign.right),
                          headCell('', 68),
                        ]),
                      ),
                      // Rows
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 340),
                        child: SingleChildScrollView(
                          child: Column(children: [
                            for (var i = 0; i < rows.length; i++)
                              _bulkAddRowWidget(
                                index: i,
                                row: rows[i],
                                rows: rows,
                                saving: saving,
                                setLocal: setLocal,
                                gridField: gridField,
                              ),
                            // Add row, in the quantity typed beside it
                            Container(
                              height: 44,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              alignment: Alignment.centerLeft,
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                InkWell(
                                  onTap: saving
                                      ? null
                                      : () => setLocal(() {
                                            final n = int.tryParse(
                                                    addRowsCtrl.text.trim()) ??
                                                1;
                                            for (var i = 0;
                                                i < n.clamp(1, 50);
                                                i++) {
                                              rows.add(_BulkAddRow(
                                                  category: firstCategory));
                                            }
                                          }),
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    const Icon(Icons.add_rounded,
                                        size: 16, color: AppColors.accentBlue),
                                    const SizedBox(width: 6),
                                    Text('Add Row',
                                        style: GoogleFonts.inter(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.accentBlue)),
                                  ]),
                                ),
                                const SizedBox(width: 10),
                                SizedBox(
                                  width: 46,
                                  height: 28,
                                  child: TextField(
                                    controller: addRowsCtrl,
                                    enabled: !saving,
                                    textAlign: TextAlign.center,
                                    // Zero padding alone leaves the digit
                                    // riding high in a fixed-height field;
                                    // this is what actually centres it.
                                    textAlignVertical: TextAlignVertical.center,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly
                                    ],
                                    style: GoogleFonts.inter(
                                        fontSize: 12.5,
                                        color: AppColors.textDark),
                                    decoration: InputDecoration(
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                              horizontal: 6),
                                      filled: true,
                                      fillColor: AppColors.surfaceVariant,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(6),
                                        borderSide: BorderSide.none,
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(6),
                                        borderSide: BorderSide.none,
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(6),
                                        borderSide: const BorderSide(
                                            color: AppColors.border),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text('rows',
                                    style: GoogleFonts.inter(
                                        fontSize: 12.5,
                                        color: AppColors.textMuted)),
                              ]),
                            ),
                          ]),
                        ),
                      ),
                    ]),
                  ),
                ),

                // ── Footer ────────────────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 18, 28, 22),
                  child: Row(children: [
                    Text(
                        filled.isEmpty
                            ? 'Fill in a row to continue'
                            : '${filled.length} of ${rows.length} rows ready · '
                                '${filled.length} ${filled.length == 1 ? 'product' : 'products'}',
                        style: GoogleFonts.inter(
                            fontSize: 12.5, color: AppColors.textMuted)),
                    const SizedBox(width: 16),
                    // Mirrors the GST Bill switch above: what Reports -> GST
                    // will book for this batch, or a prompt while it is a GST
                    // bill with nothing to book yet.
                    Builder(
                      builder: (_) {
                        // Matches the save gate: red only while neither a
                        // typed nor a derived figure exists.
                        final needValue = needTaxable;
                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceVariant,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: needValue
                                    ? const Color(0xFFE5484D)
                                    : AppColors.border),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text('GST REPORT  ₹ ',
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textMuted,
                                  letterSpacing: 0.8,
                                )),
                            if (!inGstReport)
                              Text('excluded',
                                  style: GoogleFonts.inter(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textMuted))
                            else
                              SizedBox(
                                width: 110,
                                height: 20,
                                child: TextField(
                                  controller: taxableCtrl,
                                  enabled: !saving,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: _kDecimalOnly,
                                  onChanged: (_) => setLocal(() {}),
                                  style: GoogleFonts.inter(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textDark,
                                  ),
                                  decoration: InputDecoration(
                                    isDense: true,
                                    contentPadding: EdgeInsets.zero,
                                    border: InputBorder.none,
                                    // The derived figure is the hint, so
                                    // leaving it blank still books something
                                    // sensible.
                                    hintText: derivedTaxable > 0
                                        ? derivedTaxable.toStringAsFixed(2)
                                        : 'enter taxable value',
                                    hintStyle: GoogleFonts.inter(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: needValue
                                          ? const Color(0xFFE5484D)
                                          : AppColors.textMuted,
                                    ),
                                  ),
                                ),
                              ),
                          ]),
                        );
                      },
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: saving ? null : () => Navigator.pop(ctx),
                      child: Text('Cancel',
                          style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textMuted)),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton(
                      // The GST fields only warn: the button stays live and
                      // submit() says what is missing, rather than going dead
                      // with no explanation.
                      onPressed: (saving || filled.isEmpty) ? null : submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        disabledBackgroundColor: AppColors.border,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 22, vertical: 16),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9)),
                        elevation: 0,
                      ),
                      child: saving
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : Text('Add Product',
                              style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white)),
                    ),
                  ]),
                ),
              ],
            ),
          ),
        );
      }),
    ).then((_) {
      // Queued, not disposed: this runs while the sheet is still animating
      // out and its fields are still reading these. An untouched grid is
      // dropped so the next open starts clean rather than restoring blanks.
      _bulkPendingDispose.add(addRowsCtrl.dispose);
      _bulkPendingDispose.add(taxableCtrl.dispose);
      _bulkPurchaseDate = purchaseDate;
      if (savedAny) {
        _clearBulkDraft();
        return;
      }
      if (_bulkRows.every((r) => r.isEmpty) &&
          dealerCtrl.text.trim().isEmpty &&
          invoiceCtrl.text.trim().isEmpty) {
        _clearBulkDraft();
      }
    });
  }

  /// Drops the Bulk Add draft and frees its controllers. Called once a batch
  /// is saved — those rows are products now — and when an untouched grid is
  /// closed.
  /// Frees whatever the last closed Bulk Add sheet left behind. Safe to call
  /// only when that sheet is gone for good.
  void _drainBulkDisposals() {
    for (final d in _bulkPendingDispose) {
      d();
    }
    _bulkPendingDispose.clear();
  }

  void _clearBulkDraft() {
    for (final r in _bulkRows) {
      _bulkPendingDispose.add(r.dispose);
    }
    _bulkRows.clear();
    _bulkDealerCtrl.clear();
    _bulkInvoiceCtrl.clear();
    _bulkPurchaseDate = null;
  }

  /// One line of the bulk grid, plus any extra variant lines hanging off it.
  Widget _bulkAddRowWidget({
    required int index,
    required _BulkAddRow row,
    required List<_BulkAddRow> rows,
    required bool saving,
    required void Function(void Function()) setLocal,
    required Widget Function(TextEditingController, String,
            {TextAlign align, bool number, void Function(String)? onChanged})
        gridField,
  }) {
    return Column(children: [
      Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Row(children: [
          SizedBox(
            width: 34,
            child: Text('${index + 1}',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textMuted)),
          ),
          Expanded(
            flex: 3,
            child: gridField(row.name, 'e.g. Wireless Mouse',
                onChanged: (_) => setLocal(() {})),
          ),
          Expanded(flex: 2, child: gridField(row.variant, 'e.g. Large')),
          SizedBox(width: 92, child: gridField(row.sku, 'auto')),
          SizedBox(width: 86, child: gridField(row.hsn, 'e.g. 8517')),
          // Category
          SizedBox(
            width: 140,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: DropdownButton<String>(
                value: _userCategories.contains(row.category) ? row.category : null,
                isExpanded: true,
                underline: const SizedBox.shrink(),
                icon: const Icon(Icons.keyboard_arrow_down_rounded,
                    size: 16, color: AppColors.textMuted),
                hint: Text('Category',
                    style: GoogleFonts.inter(
                        fontSize: 12.5,
                        color: AppColors.textMuted.withValues(alpha: 0.45))),
                items: _userCategories
                    .map((c) => DropdownMenuItem(
                        value: c,
                        child: Text(c,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                                fontSize: 12.5, color: AppColors.textDark))))
                    .toList(),
                onChanged: saving
                    ? null
                    : (v) => setLocal(() => row.category = v ?? row.category),
                dropdownColor: Colors.white,
              ),
            ),
          ),
          SizedBox(
            width: 78,
            child: gridField(row.price, '0.00',
                align: TextAlign.right,
                number: true,
                onChanged: (_) => setLocal(() {})),
          ),
          // GST slab
          SizedBox(
            width: 72,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: DropdownButton<double>(
                value: row.gst,
                isExpanded: true,
                underline: const SizedBox.shrink(),
                icon: const Icon(Icons.keyboard_arrow_down_rounded,
                    size: 16, color: AppColors.textMuted),
                items: _kBulkGstSlabs
                    .map((g) => DropdownMenuItem(
                        value: g,
                        child: Text('${g.toStringAsFixed(0)}%',
                            style: GoogleFonts.inter(
                                fontSize: 12.5, color: AppColors.textDark))))
                    .toList(),
                onChanged:
                    saving ? null : (v) => setLocal(() => row.gst = v ?? row.gst),
                dropdownColor: Colors.white,
              ),
            ),
          ),
          SizedBox(
            width: 70,
            child: gridField(row.stock, '0',
                align: TextAlign.right,
                number: true,
                onChanged: (_) => setLocal(() {})),
          ),
          SizedBox(
            width: 84,
            child: gridField(row.buying, '0.00',
                align: TextAlign.right,
                number: true,
                onChanged: (_) => setLocal(() {})),
          ),
          // Row actions
          SizedBox(
            width: 68,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(
                tooltip: 'Add a variant of this product',
                onPressed: saving
                    ? null
                    : () => setLocal(() => row.extraVariants.add(_VariantDraft())),
                icon: const Icon(Icons.add_rounded,
                    size: 16, color: AppColors.textMuted),
                style: IconButton.styleFrom(
                    minimumSize: const Size(28, 28), padding: EdgeInsets.zero),
              ),
              IconButton(
                tooltip: 'Remove this row',
                onPressed: (saving || rows.length <= 1)
                    ? null
                    : () => setLocal(() {
                          rows.removeAt(index).dispose();
                        }),
                icon: const Icon(Icons.close_rounded,
                    size: 16, color: AppColors.textMuted),
                style: IconButton.styleFrom(
                    minimumSize: const Size(28, 28), padding: EdgeInsets.zero),
              ),
            ]),
          ),
        ]),
      ),
      // Extra variants of this row
      for (var v = 0; v < row.extraVariants.length; v++)
        Container(
          decoration: const BoxDecoration(
            color: AppColors.surfaceVariant,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: Row(children: [
            const SizedBox(width: 34),
            const SizedBox(width: 24),
            Icon(Icons.subdirectory_arrow_right_rounded,
                size: 14, color: AppColors.textMuted.withValues(alpha: 0.6)),
            Expanded(
                flex: 3,
                child: gridField(row.extraVariants[v].name, 'variant name')),
            SizedBox(
                width: 92, child: gridField(row.extraVariants[v].sku, 'auto')),
            SizedBox(
              width: 78,
              child: gridField(row.extraVariants[v].price, 'price',
                  align: TextAlign.right, number: true),
            ),
            SizedBox(
              width: 70,
              child: gridField(row.extraVariants[v].stock, '0',
                  align: TextAlign.right,
                  number: true,
                  onChanged: (_) => setLocal(() {})),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'Remove this variant',
              onPressed:
                  saving ? null : () => setLocal(() => row.extraVariants.removeAt(v)),
              icon: const Icon(Icons.close_rounded,
                  size: 15, color: AppColors.textMuted),
              style: IconButton.styleFrom(
                  minimumSize: const Size(28, 28), padding: EdgeInsets.zero),
            ),
            const SizedBox(width: 20),
          ]),
        ),
    ]);
  }

  // ── Add Product Dialog ────────────────────────────────────────────────────────

  String _generateUniqueSku(String name, {String? excludeId}) {
    final words = name.trim().split(RegExp(r'\s+'));
    String prefix = '';
    for (final w in words) {
      final clean = w.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toUpperCase();
      if (clean.isNotEmpty) {
        prefix += clean.length > 2 ? clean.substring(0, 2) : clean;
      }
      if (prefix.length >= 4) break;
    }
    if (prefix.isEmpty) prefix = 'ITEM';
    prefix = prefix.substring(0, prefix.length.clamp(1, 6));
    final existing = _products
        .where((p) => excludeId == null || p.id != excludeId)
        .map((p) => p.sku)
        .toSet();
    int num = 1;
    while (existing.contains('$prefix${num.toString().padLeft(2, '0')}')) {
      num++;
    }
    return '$prefix${num.toString().padLeft(2, '0')}';
  }

  void _showAddProductDialog() {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final skuCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final buyingPriceCtrl = TextEditingController();
    final taxPercentCtrl = TextEditingController();
    final stockCtrl = TextEditingController();
    List<String> tags = [];
    final tagInputCtrl = TextEditingController();
    final tagFocusNode = FocusNode();
    bool isAddingTag = false;
    String emoji = '';
    String category = _userCategories.isNotEmpty ? _userCategories.first : '';
    String unit = 'pcs';
    String barcodeNo = '';
    final supplierCtrl = TextEditingController();
    DateTime? purchaseDate = DateTime.now();
    bool skuAutoMode = true;
    final variantDrafts = <_VariantDraft>[];
    int selVar = -1; // -1 = base product; else index into variantDrafts
    _variantNameEditing = false; // every open starts in read mode
    // Explicit focus chain so Enter walks only the text fields (skips dropdowns,
    // the date picker and the action buttons).
    final nameFocus = FocusNode();
    final skuFocus = FocusNode();
    final supplierFocus = FocusNode();
    final priceFocus = FocusNode();
    final stockFocus = FocusNode();
    final buyingFocus = FocusNode();
    final taxFocus = FocusNode();
    LocalDbService.getNextBarcodeNo().then((n) { barcodeNo = n; });

    nameCtrl.addListener(() {
      if (skuAutoMode && nameCtrl.text.isNotEmpty) {
        skuCtrl.text = _generateUniqueSku(nameCtrl.text);
      }
    });
    skuCtrl.addListener(() {
      // If user manually edits SKU, stop auto-generating
      final expected = nameCtrl.text.isNotEmpty ? _generateUniqueSku(nameCtrl.text) : '';
      if (skuCtrl.text != expected) skuAutoMode = false;
    });

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
        final activeVar = (selVar >= 0 && selVar < variantDrafts.length) ? variantDrafts[selVar] : null;
        final priceController = activeVar?.price ?? priceCtrl;
        final stockController = activeVar?.stock ?? stockCtrl;
        final skuController = activeVar?.sku ?? skuCtrl;
        Future<void> submitProduct() async {
          if (!formKey.currentState!.validate()) return;
          final sku = skuCtrl.text.trim().isEmpty
              ? _generateUniqueSku(nameCtrl.text.trim())
              : skuCtrl.text.trim().toUpperCase();
          if (_products.any((p) => p.sku == sku)) {
            _showToast('SKU "$sku" already exists', isError: true);
            return;
          }
          final basePrice = double.tryParse(priceCtrl.text) ?? 0;
          final variants = _buildVariantsFromDrafts(variantDrafts, sku, basePrice);
          final effectiveStock = variants.isNotEmpty
              ? variants.fold<int>(0, (s, v) => s + v.stock)
              : (int.tryParse(stockCtrl.text) ?? 0);
          final newProduct = Product(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            name: nameCtrl.text.trim(),
            price: basePrice,
            buyingPrice: double.tryParse(buyingPriceCtrl.text) ?? 0.0,
            taxPercent: double.tryParse(taxPercentCtrl.text) ?? 0.0,
            category: category,
            emoji: emoji,
            sku: sku,
            stock: effectiveStock,
            description: tags.join(', '),
            unit: unit,
            barcodeNo: barcodeNo.isEmpty
                ? await LocalDbService.getNextBarcodeNo()
                : barcodeNo,
            supplier: supplierCtrl.text.trim(),
            purchaseDate: purchaseDate,
            variants: variants,
          );
          await LocalDbService.insertProduct(newProduct);
          await _recordProductPurchase(newProduct);
          ConnectivityService.instance.syncNow();
          if (!ctx.mounted) return;
          setState(() => _products.add(newProduct));
          Navigator.pop(ctx);
          _showToast('${newProduct.name} added to inventory');
        }
        return Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 28, vertical: 20),
                  decoration: const BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(16)),
                    border: Border(
                        bottom: BorderSide(color: AppColors.border)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.add_box_rounded,
                          color: AppColors.primary, size: 20),
                      const SizedBox(width: 10),
                      Text('Add New Product',
                          style: GoogleFonts.manrope(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark,
                          )),
                      const Spacer(),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded,
                            size: 18, color: AppColors.textMuted),
                        style: IconButton.styleFrom(
                            minimumSize: const Size(32, 32),
                            padding: EdgeInsets.zero),
                      ),
                    ],
                  ),
                ),
                // Form
                Flexible(
                  child: SingleChildScrollView(
                  padding: const EdgeInsets.all(28),
                  child: Form(
                    key: formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Emoji + Name row
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Image picker
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _dlgLabel('IMAGE'),
                                const SizedBox(height: 6),
                                GestureDetector(
                                  onTap: () async {
                                    final r = await FilePicker.platform.pickFiles(
                                        type: FileType.image);
                                    if (r?.files.single.path != null) {
                                      final copied = await LocalDbService.copyImageToAppDir(r!.files.single.path!);
                                      setLocal(() => emoji = copied);
                                    }
                                  },
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Container(
                                      width: 64,
                                      height: 64,
                                      decoration: BoxDecoration(
                                        color: AppColors.surfaceVariant,
                                        border: Border.all(color: AppColors.border),
                                      ),
                                      child: emoji.startsWith('/')
                                          ? Image.file(File(emoji), fit: BoxFit.cover,
                                              width: 64, height: 64,
                                              errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_outlined, color: AppColors.textMuted)))
                                          : Column(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                Icon(Icons.add_photo_alternate_outlined,
                                                    color: AppColors.textMuted, size: 22),
                                                const SizedBox(height: 3),
                                                Text('Photo', style: GoogleFonts.inter(
                                                    fontSize: 9, color: AppColors.textMuted)),
                                              ],
                                            ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(width: 14),
                            // Name + Variant
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Expanded(flex: 2, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      _dlgLabel('PRODUCT NAME'),
                                      const SizedBox(height: 6),
                                      TextFormField(
                                        controller: nameCtrl,
                                        focusNode: nameFocus,
                                        textInputAction: TextInputAction.next,
                                        onFieldSubmitted: (_) => skuFocus.requestFocus(),
                                        validator: (v) =>
                                            v != null && v.trim().isNotEmpty ? null : 'Required',
                                        style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                                        decoration: _dlgInputDecor('e.g. Wireless Keyboard'),
                                      ),
                                    ])),
                                    const SizedBox(width: 14),
                                    SizedBox(width: 150, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      _dlgLabel('VARIANT'),
                                      const SizedBox(height: 6),
                                      _variantDropdown(drafts: variantDrafts, selVar: selVar, onSelect: (v) => setLocal(() => selVar = v), setLocal: setLocal),
                                    ])),
                                  ]),
                                  _variantEditNote(drafts: variantDrafts, selVar: selVar, onSelect: (v) => setLocal(() => selVar = v), setLocal: setLocal),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        // SKU + Category row
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  _dlgLabel('SKU'),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: skuController,
                                    focusNode: skuFocus,
                                    textInputAction: TextInputAction.next,
                                    onFieldSubmitted: (_) => supplierFocus.requestFocus(),
                                    style: GoogleFonts.inter(
                                        fontSize: 13,
                                        color: AppColors.textDark),
                                    decoration:
                                        _dlgInputDecor('e.g. WK-00123'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  _dlgLabel('CATEGORY'),
                                  const SizedBox(height: 6),
                                  DropdownButtonFormField<String>(
                                    value: category.isEmpty ? null : category,
                                    items: [
                                      ..._userCategories.map((c) =>
                                          DropdownMenuItem(value: c,
                                              child: Text(c, style: GoogleFonts.inter(
                                                  fontSize: 13, color: AppColors.textDark)))),
                                      DropdownMenuItem(
                                        value: '__add__',
                                        child: Row(children: [
                                          const Icon(Icons.add_rounded, size: 14, color: AppColors.accentBlue),
                                          const SizedBox(width: 6),
                                          Text('Add Category', style: GoogleFonts.inter(
                                              fontSize: 13, fontWeight: FontWeight.w600,
                                              color: AppColors.accentBlue)),
                                        ]),
                                      ),
                                    ],
                                    onChanged: (v) async {
                                      if (v == '__add__') {
                                        final newCat = await _showAddCategoryDialog(ctx);
                                        if (newCat != null && newCat.isNotEmpty) {
                                          if (!_userCategories.contains(newCat)) {
                                            await LocalDbService.saveCategory(newCat);
                                            ConnectivityService.instance.syncNow();
                                            setState(() => _userCategories.add(newCat));
                                          }
                                          setLocal(() => category = newCat);
                                        }
                                      } else if (v != null) {
                                        setLocal(() => category = v);
                                      }
                                    },
                                    decoration: _dlgInputDecor('Category'),
                                    style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                                    dropdownColor: Colors.white,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _supplierAndDateRow(
                          supplierCtrl: supplierCtrl,
                          purchaseDate: purchaseDate,
                          onPickDate: (d) => setLocal(() => purchaseDate = d),
                          supplierFocus: supplierFocus,
                          onSupplierSubmitted: () => priceFocus.requestFocus(),
                        ),
                        const SizedBox(height: 16),
                        // Price + Stock row
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _dlgLabel(activeVar != null ? 'VARIANT PRICE ($_currencySymbol)' : 'SELLING PRICE ($_currencySymbol)'),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: priceController,
                                    focusNode: priceFocus,
                                    textInputAction: TextInputAction.next,
                                    onFieldSubmitted: (_) => stockFocus.requestFocus(),
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                                    validator: (v) {
                                      if (activeVar != null) return null;
                                      if (v == null || v.isEmpty) return 'Required';
                                      if (double.tryParse(v) == null) return 'Invalid number';
                                      return null;
                                    },
                                    style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                                    decoration: _dlgInputDecor('0.00'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _dlgLabel(activeVar != null ? 'VARIANT STOCK' : 'STOCK QTY'),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: stockController,
                                    focusNode: stockFocus,
                                    textInputAction: TextInputAction.next,
                                    onFieldSubmitted: (_) => buyingFocus.requestFocus(),
                                    enabled: activeVar != null || variantDrafts.isEmpty,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                    validator: (v) => activeVar != null || variantDrafts.isNotEmpty || (v != null && v.isNotEmpty) ? null : 'Required',
                                    style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                                    decoration: _dlgInputDecor(activeVar == null && variantDrafts.isNotEmpty ? 'Auto (sum of variants)' : '0'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              _dlgLabel('UNIT'),
                              const SizedBox(height: 6),
                              _unitDropdown(unit, (v) => setLocal(() => unit = v)),
                            ])),
                          ],
                        ),
                        const SizedBox(height: 16),
                        // Buying Price + Tax row
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _dlgLabel('BUYING PRICE ($_currencySymbol)'),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: buyingPriceCtrl,
                                    focusNode: buyingFocus,
                                    textInputAction: TextInputAction.next,
                                    onFieldSubmitted: (_) => taxFocus.requestFocus(),
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                                    style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                                    decoration: _dlgInputDecor('0.00'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _dlgLabel('TAX (%)'),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: taxPercentCtrl,
                                    focusNode: taxFocus,
                                    textInputAction: TextInputAction.done,
                                    onFieldSubmitted: (_) => submitProduct(),
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                                    style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
                                    decoration: _dlgInputDecor('0.00'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _dlgLabel('TAGS'),
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceVariant,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                            ...List.generate(tags.length, (i) {
                              const tagColors = [
                                Color(0xFF6366F1), Color(0xFF10B981), Color(0xFFF59E0B),
                                Color(0xFFEF4444), Color(0xFF3B82F6), Color(0xFFEC4899),
                                Color(0xFF8B5CF6), Color(0xFF14B8A6), Color(0xFFF97316),
                              ];
                              final c = tagColors[i % tagColors.length];
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: c.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: c.withValues(alpha: 0.4)),
                                ),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Text(tags[i], style: GoogleFonts.inter(fontSize: 12, color: c, fontWeight: FontWeight.w600)),
                                  const SizedBox(width: 5),
                                  GestureDetector(
                                    onTap: () => setLocal(() => tags.removeAt(i)),
                                    child: Icon(Icons.close_rounded, size: 13, color: c),
                                  ),
                                ]),
                              );
                            }),
                            if (isAddingTag)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceVariant,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: AppColors.primary.withValues(alpha: 0.5)),
                                ),
                                child: SizedBox(
                                  width: 160,
                                  child: TextField(
                                    controller: tagInputCtrl,
                                    focusNode: tagFocusNode,
                                    style: GoogleFonts.inter(fontSize: 12, color: AppColors.textDark),
                                    decoration: InputDecoration(
                                      hintText: 'Type tag…',
                                      hintStyle: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted),
                                      border: InputBorder.none,
                                      isDense: true,
                                      contentPadding: EdgeInsets.zero,
                                    ),
                                    onSubmitted: (v) {
                                      final t = v.trim();
                                      if (t.isNotEmpty && !tags.contains(t)) tags.add(t);
                                      tagInputCtrl.clear();
                                      setLocal(() => isAddingTag = false);
                                    },
                                  ),
                                ),
                              )
                            else
                              GestureDetector(
                                onTap: () { setLocal(() => isAddingTag = true); Future.delayed(const Duration(milliseconds: 50), () => tagFocusNode.requestFocus()); },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceVariant,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    const Icon(Icons.add_rounded, size: 13, color: AppColors.textMuted),
                                    const SizedBox(width: 4),
                                    Text('Add tag', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted, fontWeight: FontWeight.w500)),
                                  ]),
                                ),
                              ),
                          ]),
                        ),
                      ],
                    ),
                  ),
                  ),
                ),
                // Actions
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 28, vertical: 16),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: AppColors.border)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text('Cancel',
                            style: GoogleFonts.inter(
                                fontSize: 13,
                                color: AppColors.textMuted,
                                fontWeight: FontWeight.w500)),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        onPressed: submitProduct,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                          elevation: 0,
                        ),
                        child: Text('Add Product',
                            style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  Future<String?> _pickEmoji(BuildContext ctx, String current) async {
    const emojis = [
      '📦', '💻', '🖥️', '🖱️', '⌨️', '🎧', '🎮', '📷', '💾', '🧠',
      '🔌', '🗂️', '⚡', '📱', '🖨️', '📡', '🔋', '💿', '📺', '🎙️',
      '🕹️', '🔦', '🖊️', '📋', '🗃️', '🧲', '🔧', '🔩', '⚙️', '🛒',
    ];
    return showDialog<String>(
      context: ctx,
      builder: (_) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Text('Pick an Emoji',
                    style: GoogleFonts.manrope(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark)),
              ),
              const Divider(height: 1, color: AppColors.border),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: emojis.map((e) {
                    final selected = e == current;
                    return GestureDetector(
                      onTap: () => Navigator.pop(ctx, e),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.primary.withValues(alpha: 0.12)
                              : AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(8),
                          border: selected
                              ? Border.all(
                                  color: AppColors.primary, width: 1.5)
                              : null,
                        ),
                        child: Center(
                            child: Text(e,
                                style: const TextStyle(fontSize: 22))),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<String?> _showAddCategoryDialog(BuildContext ctx) async {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: ctx,
      builder: (_) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text('New Category', style: GoogleFonts.manrope(
            fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textDark)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
          decoration: InputDecoration(
            hintText: 'e.g. Electronics',
            hintStyle: GoogleFonts.inter(color: AppColors.textMuted, fontSize: 13),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.border)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx),
              child: Text('Cancel', style: GoogleFonts.inter(color: AppColors.textMuted))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary, foregroundColor: Colors.white,
              elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
            child: Text('Add', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  /// Quick "add dealer" prompt for the product form's dealer dropdown. Saves
  /// through the same path as Reports → Dealers so the new dealer shows there
  /// too and syncs to the cloud. Returns the dealer name, or null if cancelled.
  Future<String?> _showQuickAddDealerDialog(BuildContext ctx) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    InputDecoration decor(String hint) => InputDecoration(
          hintText: hint,
          hintStyle: GoogleFonts.inter(color: AppColors.textMuted, fontSize: 13),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppColors.border)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
        );
    final entered = await showDialog<String>(
      context: ctx,
      builder: (dctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text('New Dealer', style: GoogleFonts.manrope(
            fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textDark)),
        content: SizedBox(
          width: 320,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (v) => Navigator.pop(dctx, v.trim()),
              style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
              decoration: decor('Dealer name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
              decoration: decor('Phone (optional)'),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dctx),
              child: Text('Cancel', style: GoogleFonts.inter(color: AppColors.textMuted))),
          ElevatedButton(
            onPressed: () => Navigator.pop(dctx, nameCtrl.text.trim()),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary, foregroundColor: Colors.white,
                elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
            child: Text('Add', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    final name = entered?.trim() ?? '';
    if (name.isEmpty) return null;
    final existing = _reportDealers
        .where((d) => d.name.toLowerCase() == name.toLowerCase())
        .toList();
    if (existing.isEmpty) {
      await _saveDealerAndSync(Dealer(
        id: const Uuid().v4(),
        name: name,
        phone: phoneCtrl.text.trim(),
        createdAt: DateTime.now(),
      ));
      return name;
    }
    return existing.first.name;
  }

  // Hardware keyboard handler — pure-digit sequences go silently to cart
  bool _handleHardwareKey(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted) return false;
    // Noted before any early return below: once a sheet is open this handler
    // bows out early and the scanner's digits go straight into the sheet's
    // own field, but their timing is still what tells a scan from a cashier.
    final typed = event.character;
    if (typed != null && RegExp(r'^\d$').hasMatch(typed)) {
      _lastDigitKeyAt = DateTime.now();
    }
    // Enter confirms whichever sheet is up — handled here, not in the
    // dialog, because focus can still be on the scan box behind it. The one
    // Enter that is refused is the scanner's: it ends every scan with Enter,
    // straight after its digits, and that burst must not close a bill.
    if ((_printBillDialogOpen || _closeBillDialogOpen) &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
      final lastDigit = _lastDigitKeyAt;
      final fromScanner = lastDigit != null &&
          DateTime.now().difference(lastDigit) < _scannerEnterWindow;
      if (!fromScanner) _dialogEnterAction?.call();
      return true;
    }
    final isCmd = HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isControlPressed;
    final noDialogOpen = ModalRoute.of(context)?.isCurrent != false;
    // Cmd/Ctrl+P → Print Barcodes on Inventory, step the payment method on
    // Billing. Printing a bill moved to Cmd/Ctrl+B.
    if (event.logicalKey == LogicalKeyboardKey.keyP && isCmd) {
      if (_selectedTab == 2 && noDialogOpen) {
        _bulkPrintQtys = { for (final p in _products) p.id: p.stock > 0 ? p.stock : 1 };
        _bulkPrintSelected = {};
        _bulkPrinters = ['System Default'];
        _showBulkPrintDialog();
        return true;
      }
      if (_selectedTab == 1 && noDialogOpen) {
        const order = [
          PaymentMethod.cash,
          PaymentMethod.card,
          PaymentMethod.upi,
          PaymentMethod.hybrid,
        ];
        final cart = context.read<CartProvider>();
        final next = order[(order.indexOf(cart.paymentMethod) + 1) %
            order.length];
        // Exactly what tapping a pill does: a split belongs to the bill it
        // was typed for, so leaving Hybrid must not leave stale amounts.
        if (next != PaymentMethod.hybrid) {
          _hybridCashCtrl.clear();
          _hybridUpiCtrl.clear();
        }
        cart.setPaymentMethod(next);
        return true;
      }
      return false;
    }
    // Cmd/Ctrl+B on Billing → Print Bill, the branch that used to sit on
    // Cmd/Ctrl+P. Unchanged otherwise.
    if (event.logicalKey == LogicalKeyboardKey.keyB && isCmd) {
      if (_selectedTab != 1 || !noDialogOpen) return false;
      if (_isPrinting) return true;
      final cart = context.read<CartProvider>();
      if (cart.items.isEmpty) {
        _showToast('Cart is empty', isError: true);
        return true;
      }
      _showPrintBillDialog(cart);
      return true;
    }
    // Cmd/Ctrl+'=' on Billing → the Custom Product row, same as the button
    // and the same as the existing Shift + '+'.
    if (event.logicalKey == LogicalKeyboardKey.equal && isCmd) {
      if (_selectedTab != 1 || !noDialogOpen) return false;
      if (!_addingCustomProduct) _startCustomProduct();
      return true;
    }
    // Cmd/Ctrl+N on Billing → the customer name box, for a bill that needs
    // the customer on it.
    if (event.logicalKey == LogicalKeyboardKey.keyN && isCmd) {
      if (_selectedTab != 1 || !noDialogOpen) return false;
      _customerNameFocus.requestFocus();
      return true;
    }
    // Cmd/Ctrl+D on Billing → open the discount box and put the cursor in
    // it. The box is not built until it is opened, so focusing alone is not
    // enough.
    if (event.logicalKey == LogicalKeyboardKey.keyD && isCmd) {
      if (_selectedTab != 1 || !noDialogOpen) return false;
      _discountToggleKey.currentState?.openInput();
      return true;
    }
    // Cmd/Ctrl+C on Billing → Paid - Close Bill. Real copy still wins whenever
    // text is actually selected, so this never eats a deliberate Cmd+C.
    if (event.logicalKey == LogicalKeyboardKey.keyC && isCmd) {
      if (_selectedTab != 1 || !noDialogOpen) return false;
      final focused = FocusManager.instance.primaryFocus?.context?.widget;
      if (focused is EditableText &&
          !focused.controller.selection.isCollapsed) return false;
      final cart = context.read<CartProvider>();
      if (cart.items.isEmpty) {
        _showToast('Cart is empty', isError: true);
        return true;
      }
      _closeBill(context, cart);
      return true;
    }
    // Option/Alt+X on Billing → print using whatever the Print Bill dialog is
    // already set to do, then close the bill. One keystroke for the usual
    // "print it and take the payment" ending.
    if (event.logicalKey == LogicalKeyboardKey.keyX &&
        HardwareKeyboard.instance.isAltPressed) {
      if (_selectedTab != 1 || !noDialogOpen) return false;
      if (_isPrinting) return true;
      final cart = context.read<CartProvider>();
      if (cart.items.isEmpty) {
        _showToast('Cart is empty', isError: true);
        return true;
      }
      _printThenCloseBill(cart);
      return true;
    }
    // Only on billing tab (tab 1), not inside a dialog
    if (_selectedTab != 1) return false;
    final isDialogOpen = ModalRoute.of(context)?.isCurrent == false;
    if (isDialogOpen) return false;
    // Shift + '+' → open the Custom Product row, same as the button. The scan
    // box holds focus whenever the screen is idle, so allow it from there;
    // inside any other field '+' stays an ordinary typed character.
    if (event.character == '+' || event.logicalKey == LogicalKeyboardKey.add) {
      final pf = FocusManager.instance.primaryFocus;
      final inAnotherField =
          pf?.context?.widget is EditableText && !_searchFocus.hasFocus;
      if (!inAnotherField && !_addingCustomProduct) {
        _startCustomProduct();
        return true;
      }
    }
    // If any text field has focus, don't intercept
    final focus = FocusManager.instance.primaryFocus;
    if (focus?.context?.widget is EditableText) return false;
    if (_customerNameFocus.hasFocus || _customerPhoneFocus.hasFocus ||
        _searchFocus.hasFocus || _addCustomerFocus.hasFocus ||
        _discountFocus.hasFocus || _roundFocus.hasFocus ||
        _customNameFocus.hasFocus ||
        _customPriceFocus.hasFocus ||
        _hybridCashFocus.hasFocus || _hybridUpiFocus.hasFocus) return false;

    final logical = event.logicalKey;

    if (logical == LogicalKeyboardKey.enter ||
        logical == LogicalKeyboardKey.numpadEnter) {
      final buf = _scanBuffer.trim();
      _scanBuffer = '';
      // Only treat as barcode if it's 8+ digits (EAN-8 minimum)
      if (buf.length >= 8 && RegExp(r'^\d+$').hasMatch(buf)) {
        Product? match = _products.cast<Product?>().firstWhere(
          (p) => _barcodeMatches(p!.barcodeNo, buf), orElse: () => null);
        match ??= _products.cast<Product?>().firstWhere(
          (p) => p!.sku == buf, orElse: () => null);
        if (match != null) {
          context.read<CartProvider>().addProduct(match);
          _showToast('${match.name} added to cart');
        } else {
          _showToast('No product for barcode "$buf"', isError: true);
        }
        // Clear search bar in case any digits leaked through
        setState(() { _searchQuery = ''; _searchController.clear(); });
        return true; // consume Enter
      }
      return false;
    }

    final char = event.character;
    if (char != null && RegExp(r'^\d$').hasMatch(char)) {
      // Digit → buffer it and consume so it doesn't appear in search bar
      _scanBuffer += char;
      return true;
    }

    // Non-digit → clear buffer, let keypress reach search bar / other fields
    _scanBuffer = '';
    return false;
  }

  // Matches stored 12-digit EAN-13 against scanner output (12 or 13 digits)
  bool _barcodeMatches(String stored, String scanned) {
    if (stored.isEmpty) return false;
    if (stored == scanned) return true;
    // Scanner sends full 13-digit EAN-13 (stored is the 12-digit input)
    if (scanned.length == 13 && scanned.startsWith(stored)) return true;
    // Scanner configured as UPC-A: strips leading '0' from EAN-13 before sending
    // e.g. stored=000000100009, EAN-13=0000001000092, scanner sends=000001000092
    if (scanned.length == 12) {
      final withLeadingZero = '0$scanned';
      if (withLeadingZero.startsWith(stored)) return true;
    }
    return false;
  }

  Widget _unitDropdown(String value, void Function(String) onChanged) {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppColors.textMuted),
          dropdownColor: Colors.white,
          style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.textDark),
          items: kProductUnits.map((u) => DropdownMenuItem(
            value: u,
            child: Text(u, style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark)),
          )).toList(),
          onChanged: (v) { if (v != null) onChanged(v); },
        ),
      ),
    );
  }

  Widget _dlgLabel(String text) => Text(text,
      style: GoogleFonts.inter(
        fontSize: 10,
        fontWeight: FontWeight.w600,
        color: AppColors.textMuted,
        letterSpacing: 1,
      ));

  /// Digits with at most one decimal point. Rejects a leading '.', a second
  /// one, and every letter, so a price or quantity can only ever hold a number.
  static final List<TextInputFormatter> _kDecimalOnly = [
    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
    TextInputFormatter.withFunction((old, now) {
      final t = now.text;
      if (t.isEmpty) return now;
      if (t.startsWith('.')) return old;
      return '.'.allMatches(t).length > 1 ? old : now;
    }),
  ];

  /// Outline for a field a GST bill still needs filled in. A prompt, not a
  /// block: the batch saves either way.
  static final OutlineInputBorder _dlgNeededBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: Color(0xFFE5484D)),
  );

  Future<void> _confirmRemoveSalesperson(String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(
          'Remove $name?',
          style: GoogleFonts.manrope(fontWeight: FontWeight.w700, fontSize: 15),
        ),
        content: SizedBox(
          width: 280,
          child: Text(
            'They will no longer appear in the salesperson list. Bills '
            'already credited to them are unchanged.',
            style: GoogleFonts.inter(
              fontSize: 12.5,
              height: 1.4,
              color: AppColors.textMuted,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: GoogleFonts.inter(
                fontSize: 12.5,
                color: AppColors.textMuted,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Remove',
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.error,
              ),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    _salespeople = _salespeople.where((x) => x != name).toList();
    await LocalDbService.saveSettings({'salespeople': _salespeople.join('|')});
    // Clear the active pick if it was the one removed, so no bill is credited
    // to a name that no longer exists.
    if (_salesperson == name) {
      _salesperson = '';
      await LocalDbService.saveSettings({'active_salesperson': ''});
    }
    if (mounted) setState(() {});
  }

  /// One name, typed straight from the picker. The new name is selected on
  /// save, since someone adding themselves mid-shift means to start billing
  /// as themselves.
  Future<void> _promptAddSalesperson() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(
          'Add salesperson',
          style: GoogleFonts.manrope(fontWeight: FontWeight.w700, fontSize: 15),
        ),
        content: SizedBox(
          width: 280,
          child: TextField(
            controller: ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            style: GoogleFonts.inter(fontSize: 13),
            decoration: _dlgInputDecor('Name'),
            onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancel',
              style: GoogleFonts.inter(
                fontSize: 12.5,
                color: AppColors.textMuted,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(
              'Add',
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.accentBlue,
              ),
            ),
          ),
        ],
      ),
    );
    // A pipe would split one name into two when the list is read back.
    if (name == null || name.isEmpty || name.contains('|')) return;
    if (!_salespeople.contains(name)) {
      _salespeople = [..._salespeople, name];
      await LocalDbService.saveSettings({
        'salespeople': _salespeople.join('|'),
      });
    }
    _salesperson = name;
    await LocalDbService.saveSettings({'active_salesperson': name});
    if (mounted) setState(() {});
  }

  /// Who the next bill is credited to. Opens UPWARDS, because the control
  /// sits on the bottom bar and a normal menu would fall off the screen.
  Widget _salespersonPicker() {
    final has = _salesperson.isNotEmpty;
    return PopupMenuButton<String>(
      tooltip: 'Salesperson',
      position: PopupMenuPosition.over,
      // Lifts the menu clear of the bar so it opens over the bill, not under
      // the dock.
      offset: const Offset(0, -12),
      constraints: const BoxConstraints(minWidth: 180),
      onSelected: (v) async {
        if (v == _kAddSalesperson) {
          await _promptAddSalesperson();
          return;
        }
        setState(() => _salesperson = v == _kNoSalesperson ? '' : v);
        await LocalDbService.saveSettings({'active_salesperson': _salesperson});
      },
      itemBuilder: (menuCtx) => [
        // "Guest" is the unattributed state: the bill is simply not credited
        // to anyone.
        const PopupMenuItem(value: _kNoSalesperson, child: Text('Guest')),
        ..._salespeople.map(
          (s) => PopupMenuItem(
            value: s,
            child: Row(
              children: [
                Expanded(child: Text(s)),
                // Its own tap target, so pressing the x removes the name
                // rather than selecting it. The menu is closed first:
                // confirming underneath an open popup leaves the dialog
                // behind the menu.
                InkWell(
                  borderRadius: BorderRadius.circular(100),
                  onTap: () async {
                    Navigator.pop(menuCtx);
                    await _confirmRemoveSalesperson(s);
                  },
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      size: 15,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: _kAddSalesperson,
          child: Row(
            children: [
              const Icon(
                Icons.person_add_alt_1_outlined,
                size: 15,
                color: AppColors.accentBlue,
              ),
              const SizedBox(width: 8),
              Text(
                'Add salesperson',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.accentBlue,
                ),
              ),
            ],
          ),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.badge_outlined,
              size: 13,
              color: AppColors.textMuted.withValues(alpha: has ? 0.9 : 0.5),
            ),
            const SizedBox(width: 5),
            // "Sales Person : Sameer >", the name as it was saved.
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'Sales Person : '),
                  TextSpan(
                    text: has ? _salesperson : 'Guest',
                    style: TextStyle(
                      fontWeight: has ? FontWeight.w600 : FontWeight.w300,
                    ),
                  ),
                ],
              ),
              style: GoogleFonts.inter(
                fontSize: 10,
                fontWeight: FontWeight.w400,
                color: AppColors.textMuted.withValues(alpha: has ? 0.95 : 0.6),
                letterSpacing: 0.5,
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 15,
              color: AppColors.textMuted.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 10),
          ],
        ),
      ),
    );
  }

  InputDecoration _dlgInputDecor(String hint) => InputDecoration(
        hintText: hint,
        hintStyle:
            GoogleFonts.inter(color: AppColors.textMuted, fontSize: 13),
        filled: true,
        fillColor: AppColors.surfaceVariant,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.error),
        ),
      );

  static String _monthName(int m) => const [
    '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ][m];

  String _fmtShort(double v) {
    if (v >= 1000000) return '$_currencySymbol${(v / 1000000).toStringAsFixed(1)}M';
    if (v >= 1000)    return '$_currencySymbol${(v / 1000).toStringAsFixed(1)}K';
    return '$_currencySymbol${v.toStringAsFixed(0)}';
  }

  // Indian comma format: 1,00,000.00
  String _fmtComma(double v) {
    // Returns/refunds are negative — keep the sign outside the grouping,
    // otherwise "-500" groups into "-,500".
    final neg = v < 0;
    final parts = v.abs().toStringAsFixed(2).split('.');
    String intPart = parts[0];
    if (intPart.length > 3) {
      final last3 = intPart.substring(intPart.length - 3);
      final rest = intPart.substring(0, intPart.length - 3);
      final grouped = rest.replaceAllMapped(RegExp(r'(\d)(?=(\d{2})+$)'), (m) => '${m[1]},');
      intPart = '$grouped,$last3';
    }
    return '${neg ? '-' : ''}$_currencySymbol$intPart.${parts[1]}';
  }

  Widget _buildBarChart(List<(String, double)> bars) =>
      _PremiumBarChart(bars: bars, currencySymbol: _currencySymbol);

  // ── Dashboard View ───────────────────────────────────────────────────────────

  Widget _buildDashboardView() {
    // Active period data
    final pSales = switch (_dashPeriod) {
      'This Week'  => _dashWeekSales,
      'This Month' => _dashMonthSales,
      'This Year'  => _dashYearSales,
      _            => _dashSales,
    };
    final pTx = switch (_dashPeriod) {
      'This Week'  => _dashWeekTxCount,
      'This Month' => _dashMonthTxCount,
      'This Year'  => _dashYearTxCount,
      _            => _dashTxCount,
    };
    final pItems = switch (_dashPeriod) {
      'This Week'  => _dashWeekItems,
      'This Month' => _dashMonthItems,
      'This Year'  => _dashYearItems,
      _            => _dashItemsSold,
    };
    final pProfit = switch (_dashPeriod) {
      'This Week'  => _dashProfitWeek,
      'This Month' => _dashProfitMonth,
      'This Year'  => _dashProfitYear,
      _            => _dashProfitToday,
    };
    final pBars = switch (_dashPeriod) {
      'This Week'  => _chartBarsWeek,
      'This Month' => _chartBarsMonth,
      'This Year'  => _chartBarsYear,
      _            => _chartBarsToday,
    };
    final _dow = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][DateTime.now().weekday];
    String _pctVs(double current, double prev, String label) {
      if (prev == 0) return 'No data last $label';
      final pct = ((current - prev) / prev * 100).round();
      return '${pct >= 0 ? '+' : ''}$pct% vs last $label';
    }
    final pVsLabel = switch (_dashPeriod) {
      'This Week'  => 'Mon – today',
      'This Month' => '1–${DateTime.now().day} ${_monthName(DateTime.now().month)}',
      'This Year'  => 'Jan–${_monthName(DateTime.now().month)} ${DateTime.now().year}',
      _ => _dashYestSales > 0
          ? '${_dashSales >= _dashYestSales ? '+' : ''}${((_dashSales - _dashYestSales) / _dashYestSales * 100).round()}% vs yesterday'
          : _pctVs(_dashSales, _dashLastWeekSameDaySales, _dow),
    };
    final pTopProducts = switch (_dashPeriod) {
      'This Week'  => _topProductsWeek,
      'This Month' => _topProductsMonth,
      'This Year'  => _topProductsYear,
      _            => _topProductsToday,
    };

    final maxCat = _dashCategories.isEmpty ? 1.0
        : _dashCategories.map((e) => e.$2).reduce((a, b) => a > b ? a : b);

    const periods = ['Today', 'This Week', 'This Month', 'This Year'];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ──
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Dashboard',
                      style: GoogleFonts.manrope(
                          fontSize: 22, fontWeight: FontWeight.w700,
                          color: AppColors.textDark)),
                  Text(_fmtDate(DateTime.now()),
                      style: GoogleFonts.inter(
                          fontSize: 13, fontWeight: FontWeight.w300,
                          color: AppColors.textMuted)),
                ],
              ),
              const Spacer(),
              // Period dropdown
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _dashPeriod,
                    icon: const Icon(Icons.keyboard_arrow_down_rounded,
                        size: 18, color: AppColors.textMuted),
                    style: GoogleFonts.inter(
                        fontSize: 13, fontWeight: FontWeight.w500,
                        color: AppColors.textDark),
                    isDense: true,
                    onChanged: (v) { if (v != null) setState(() => _dashPeriod = v); },
                    items: periods.map((p) => DropdownMenuItem(
                      value: p,
                      child: Text(p),
                    )).toList(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ── Metric cards ──
          Row(children: [
            _metricCard('Total Sales', _fmtComma(pSales),
                Icons.attach_money_rounded, AppColors.accent, pVsLabel,
                currencyIcon: _currencySymbol),
            const SizedBox(width: 16),
            _metricCard('Transactions', '$pTx',
                Icons.receipt_long_rounded, AppColors.accentBlue, '$_dashPeriod'),
            const SizedBox(width: 16),
            _metricCard('Items Sold', '$pItems',
                Icons.shopping_bag_outlined, const Color(0xFF10B981), '$_dashPeriod'),
            const SizedBox(width: 16),
            _metricCard('Profit', _fmtComma(pProfit),
                Icons.trending_up_rounded, const Color(0xFF8B5CF6), '$_dashPeriod',
                currencyIcon: _currencySymbol),
          ]),
          const SizedBox(height: 16),

          // ── Sales Chart ──
          Container(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
            decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Text('Sales Overview',
                      style: GoogleFonts.manrope(
                          fontSize: 15, fontWeight: FontWeight.w700,
                          color: AppColors.textDark)),
                  const Spacer(),
                  Text(_dashPeriod,
                      style: GoogleFonts.inter(
                          fontSize: 12, color: AppColors.textMuted)),
                ]),
                const SizedBox(height: 4),
                Text('${_fmtComma(pSales)} total  •  $pTx transactions',
                    style: GoogleFonts.inter(
                        fontSize: 12, fontWeight: FontWeight.w300,
                        color: AppColors.textMuted)),
                const SizedBox(height: 20),
                _buildBarChart(pBars),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Top Sold Products ──
              Expanded(
                flex: 4,
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Text('Top Products', style: GoogleFonts.manrope(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                        const Spacer(),
                        Text(_dashPeriod, style: GoogleFonts.inter(fontSize: 11, color: AppColors.textMuted)),
                      ]),
                      Text('Best sellers by qty', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w300, color: AppColors.textMuted)),
                      const SizedBox(height: 16),
                      if (pTopProducts.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Center(child: Text('No sales $_dashPeriod',
                              style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted))),
                        )
                      else
                        ...pTopProducts.asMap().entries.map((e) {
                          final rank = e.key + 1;
                          final p = e.value;
                          final medalColor = rank == 1 ? const Color(0xFFFFB800)
                              : rank == 2 ? const Color(0xFF9E9E9E)
                              : rank == 3 ? const Color(0xFFCD7F32)
                              : AppColors.textMuted;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Row(
                              children: [
                                Container(
                                  width: 26, height: 26,
                                  decoration: BoxDecoration(
                                    color: medalColor.withValues(alpha: 0.12),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Center(child: Text('$rank',
                                      style: GoogleFonts.inter(
                                          fontSize: 11, fontWeight: FontWeight.w700,
                                          color: medalColor))),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(p.$1,
                                          style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textDark),
                                          overflow: TextOverflow.ellipsis),
                                      Text('${p.$2} units sold',
                                          style: GoogleFonts.inter(fontSize: 11, color: AppColors.textMuted)),
                                    ],
                                  ),
                                ),
                                Text('$_currencySymbol${_fmtShort(p.$3).replaceAll(_currencySymbol, '')}',
                                    style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                              ],
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 4,
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Sales by Category', style: GoogleFonts.manrope(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                      Text('Revenue breakdown today', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w300, color: AppColors.textMuted)),
                      const SizedBox(height: 20),
                      if (_dashCategories.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Center(child: Text('No sales today yet',
                              style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted))),
                        )
                      else
                        ..._dashCategories.map((c) => Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Text(c.$1, style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textDark)),
                                const Spacer(),
                                Text(_fmtComma(c.$2), style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                              ]),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: c.$2 / maxCat,
                                  minHeight: 6,
                                  backgroundColor: AppColors.surfaceVariant,
                                  valueColor: AlwaysStoppedAnimation<Color>(c.$3),
                                ),
                              ),
                            ],
                          ),
                        )),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 5,
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Text('Recent Transactions', style: GoogleFonts.manrope(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                        const Spacer(),
                        GestureDetector(
                          onTap: () => setState(() { _selectedTab = 3; _reportView = 'Sales'; }),
                          child: Text('View all →', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.accentBlue)),
                        ),
                      ]),
                      Text('Last ${_dashRecentTx.length} bills closed today',
                          style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w300, color: AppColors.textMuted)),
                      const SizedBox(height: 16),
                      if (_dashRecentTx.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Center(child: Text('No transactions today yet',
                              style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted))),
                        )
                      else ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Row(children: [
                            Expanded(flex: 3, child: _dashColHeader('CUSTOMER')),
                            Expanded(flex: 2, child: _dashColHeader('METHOD')),
                            Expanded(flex: 2, child: _dashColHeader('TIME')),
                            Expanded(flex: 1, child: _dashColHeader('ITEMS')),
                            Expanded(flex: 2, child: _dashColHeader('AMOUNT', right: true)),
                          ]),
                        ),
                        const SizedBox(height: 8),
                        const Divider(height: 1, color: AppColors.border),
                        ..._dashRecentTx.map((tx) {
                          final name = (tx.customerName?.isNotEmpty == true) ? tx.customerName! : 'Walk-in';
                          final timeStr = '${tx.createdAt.hour.toString().padLeft(2,'0')}:${tx.createdAt.minute.toString().padLeft(2,'0')}';
                          final method = payLabelFor(tx.paymentMethod);
                          final itemCount = tx.items.fold(0, (s, i) => s + i.quantity);
                          return Column(children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
                              child: Row(children: [
                                Expanded(flex: 3, child: Row(children: [
                                  Container(
                                    width: 28, height: 28,
                                    decoration: const BoxDecoration(color: AppColors.surfaceVariant, shape: BoxShape.circle),
                                    child: Center(child: Text(name[0].toUpperCase(),
                                        style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary))),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(child: Text(name, overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textDark))),
                                ])),
                                Expanded(flex: 2, child: _paymentBadge(method)),
                                Expanded(flex: 2, child: Text(timeStr,
                                    style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w300, color: AppColors.textMuted))),
                                Expanded(flex: 1, child: Text('$itemCount',
                                    style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textDark))),
                                Expanded(flex: 2, child: Text(_fmtComma(tx.total),
                                    textAlign: TextAlign.right,
                                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textDark))),
                              ]),
                            ),
                            const Divider(height: 1, color: AppColors.border),
                          ]);
                        }),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metricCard(String label, String value, IconData icon, Color color, String sub, {String? currencyIcon}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                width: 36, height: 36,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                child: currencyIcon != null
                    ? Center(child: Text(currencyIcon, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: color)))
                    : Icon(icon, size: 18, color: color),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                    color: sub.startsWith('+') ? AppColors.accent.withValues(alpha: 0.08)
                        : sub.startsWith('-') ? const Color(0xFFEF4444).withValues(alpha: 0.08)
                        : AppColors.surfaceVariant,
                    borderRadius: BorderRadius.circular(100)),
                child: Text(sub, style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w500,
                    color: sub.startsWith('+') ? AppColors.accent
                        : sub.startsWith('-') ? const Color(0xFFEF4444)
                        : AppColors.textMuted)),
              ),
            ]),
            const SizedBox(height: 14),
            Text(value, style: GoogleFonts.manrope(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.textDark, letterSpacing: -0.5)),
            const SizedBox(height: 4),
            Text(label, style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.textMuted)),
          ],
        ),
      ),
    );
  }

  Widget _printIconBtn(VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 36, height: 36,
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Icon(Icons.print_rounded, color: Colors.white, size: 16),
    ),
  );

  Future<void> _printSalesTable(List<TransactionRecord> txList, String periodLabel) async {
    if (txList.isEmpty) return;
    final regularData = await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');
    final boldData    = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
    final regular = pw.Font.ttf(regularData);
    final bold    = pw.Font.ttf(boldData);

    final q = _salesSearchQuery.toLowerCase();
    final rows = txList.where((t) {
      if (q.isEmpty) return true;
      return (t.customerName ?? '').toLowerCase().contains(q) ||
          t.items.any((i) => i.productName.toLowerCase().contains(q));
    }).toList();

    final doc = pw.Document();
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (ctx) => [
        pw.Text('Transaction History – $periodLabel',
            style: pw.TextStyle(font: bold, fontSize: 16)),
        pw.SizedBox(height: 12),
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
          columnWidths: {
            0: const pw.FlexColumnWidth(2),
            1: const pw.FlexColumnWidth(2),
            2: const pw.FlexColumnWidth(3),
            3: const pw.FlexColumnWidth(2),
            4: const pw.FlexColumnWidth(2),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColors.grey200),
              children: ['DATE', 'INVOICE', 'CUSTOMER', 'PAYMENT', 'TOTAL']
                  .map((h) => pw.Padding(
                        padding: const pw.EdgeInsets.all(6),
                        child: pw.Text(h, style: pw.TextStyle(font: bold, fontSize: 8)),
                      ))
                  .toList(),
            ),
            ...rows.map((t) => pw.TableRow(children: [
              _pdfCell(t.createdAt.toString().substring(0, 16), regular),
              _pdfCell('#${billNo(t)}', regular),
              _pdfCell(t.customerName ?? '—', regular),
              _pdfCell(t.paymentMethod, regular),
              _pdfCell('$_currencySymbol${t.total.toStringAsFixed(2)}', bold),
            ])),
          ],
        ),
      ],
    ));
    final bytes = await doc.save();
    await Printing.layoutPdf(onLayout: (_) => bytes, name: 'Sales-$periodLabel');
  }

  Future<void> _printCustomersTable(List<Customer> customers) async {
    if (customers.isEmpty) return;
    final regularData = await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');
    final boldData    = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
    final regular = pw.Font.ttf(regularData);
    final bold    = pw.Font.ttf(boldData);

    final q = _customerSearchQuery.toLowerCase();
    final rows = customers.where((c) =>
        q.isEmpty ||
        c.name.toLowerCase().contains(q) ||
        (c.phone ?? '').contains(q)).toList();

    final doc = pw.Document();
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (ctx) => [
        pw.Text('Customer List',
            style: pw.TextStyle(font: bold, fontSize: 16)),
        pw.SizedBox(height: 12),
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
          columnWidths: {
            0: const pw.FixedColumnWidth(30),
            1: const pw.FlexColumnWidth(4),
            2: const pw.FlexColumnWidth(3),
            3: const pw.FlexColumnWidth(3),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColors.grey200),
              children: ['#', 'NAME', 'PHONE', 'ADDED ON']
                  .map((h) => pw.Padding(
                        padding: const pw.EdgeInsets.all(6),
                        child: pw.Text(h, style: pw.TextStyle(font: bold, fontSize: 8)),
                      ))
                  .toList(),
            ),
            ...rows.asMap().entries.map((e) => pw.TableRow(children: [
              _pdfCell('${e.key + 1}', regular),
              _pdfCell(e.value.name, regular),
              _pdfCell(e.value.phone ?? '—', regular),
              _pdfCell(e.value.createdAt.toString().substring(0, 10), regular),
            ])),
          ],
        ),
      ],
    ));
    final bytes = await doc.save();
    await Printing.layoutPdf(onLayout: (_) => bytes, name: 'Customers');
  }

  Future<void> _printInventoryTable(List<Product> products) async {
    if (products.isEmpty) return;
    final regularData = await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');
    final boldData    = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
    final regular = pw.Font.ttf(regularData);
    final bold    = pw.Font.ttf(boldData);

    final doc = pw.Document();
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (ctx) => [
        pw.Text('Product Inventory',
            style: pw.TextStyle(font: bold, fontSize: 16)),
        pw.SizedBox(height: 12),
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
          columnWidths: {
            0: const pw.FixedColumnWidth(24),
            1: const pw.FlexColumnWidth(4),
            2: const pw.FlexColumnWidth(2),
            3: const pw.FlexColumnWidth(2),
            4: const pw.FlexColumnWidth(2),
            5: const pw.FlexColumnWidth(1),
            6: const pw.FlexColumnWidth(2),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColors.grey200),
              children: ['#', 'PRODUCT', 'CATEGORY', 'SKU', 'PRICE', 'STOCK', 'VALUE']
                  .map((h) => pw.Padding(
                        padding: const pw.EdgeInsets.all(6),
                        child: pw.Text(h, style: pw.TextStyle(font: bold, fontSize: 8)),
                      ))
                  .toList(),
            ),
            ...products.asMap().entries.map((e) {
              final p = e.value;
              return pw.TableRow(children: [
                _pdfCell('${e.key + 1}', regular),
                _pdfCell(p.name, regular),
                _pdfCell(p.category, regular),
                _pdfCell(p.sku, regular),
                _pdfCell('$_currencySymbol${p.price.toStringAsFixed(2)}', regular),
                _pdfCell('${p.stock}', regular),
                _pdfCell('$_currencySymbol${(p.price * p.stock).toStringAsFixed(2)}', bold),
              ]);
            }),
          ],
        ),
      ],
    ));
    final bytes = await doc.save();
    await Printing.layoutPdf(onLayout: (_) => bytes, name: 'Inventory');
  }

  pw.Widget _pdfCell(String text, pw.Font font) => pw.Padding(
    padding: const pw.EdgeInsets.all(5),
    child: pw.Text(text, style: pw.TextStyle(font: font, fontSize: 9)),
  );

  Widget _dashColHeader(String text, {bool right = false}) => Text(text,
      textAlign: right ? TextAlign.right : TextAlign.left,
      style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textMuted, letterSpacing: 0.8));

  Widget _paymentBadge(String method) {
    final (color, bg) = switch (method) {
      'Cash'   => (AppColors.accent,    AppColors.accent.withValues(alpha: 0.1)),
      'Card'   => (AppColors.accentBlue, AppColors.accentBlue.withValues(alpha: 0.1)),
      'UPI/QR' => (const Color(0xFF8B5CF6), const Color(0xFF8B5CF6).withValues(alpha: 0.1)),
      _        => (AppColors.textMuted, AppColors.surfaceVariant),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(100)),
      child: Text(method, style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w600, color: color)),
    );
  }

  String _fmtDate(DateTime d) {
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  // ── Utilities View ────────────────────────────────────────────────────────────

  Widget _buildUtilitiesView() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_utilitiesView, style: GoogleFonts.manrope(
              fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.textDark)),
          const SizedBox(height: 4),
          Text('May ${DateTime.now().day}, ${DateTime.now().year}',
              style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted)),
          const SizedBox(height: 24),
          if (_utilitiesView == 'Quotation') _buildQuotationView(),
          // The GST list is as long as the month's bills, so it scrolls
          // within the space the page has rather than running off the
          // bottom. Scrolling the whole page instead would leave this
          // Column unbounded and break the Quotation view above, which
          // an IndexedStack lays out even while it is hidden.
          if (_utilitiesView == 'GST')
            Expanded(
              child: SingleChildScrollView(child: _buildGstView()),
            ),
        ],
      ),
    );
  }

  // ── GST invoice list ─────────────────────────────────────────────────────────
  // Read-only. Lists the bills already loaded for this month that carried tax;
  // bills with no GST are left out. Nothing here recomputes tax — every figure
  // shown is a value stored on the sale.

  // ── GST export helpers ──────────────────────────────────────────────────
  // Ported from the Windows app so both tills write the same files.

  static String _csvCell(String v) => v.contains(RegExp(r'[",\n]'))
      ? '"${v.replaceAll('"', '""')}"'
      : v;

  /// Reads back CSV text written with [_csvCell]: quoted cells may hold
  /// commas, newlines and doubled quotes.
  static List<List<String>> _parseCsv(String text) {
    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var quoted = false;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (quoted) {
        if (ch == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            quoted = false;
          }
        } else {
          cell.write(ch);
        }
      } else if (ch == '"') {
        quoted = true;
      } else if (ch == ',') {
        row.add(cell.toString());
        cell.clear();
      } else if (ch == '\n' || ch == '\r') {
        if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
        row.add(cell.toString());
        cell.clear();
        rows.add(row);
        row = <String>[];
      } else {
        cell.write(ch);
      }
    }
    if (cell.isNotEmpty || row.isNotEmpty) {
      row.add(cell.toString());
      rows.add(row);
    }
    return rows;
  }

  /// A real Excel workbook (.xlsx), one sheet per entry, built with the
  /// archive package (an .xlsx is a ZIP of XML), so no spreadsheet package is
  /// needed. The first row of each sheet is the header: bold and frozen. A
  /// cell that is a plain number is stored as a number so Excel can total it;
  /// anything else (GSTIN, invoice no., date, an HSN code with a leading
  /// zero) stays text exactly as written.
  static List<int> _xlsxBytes(Map<String, List<List<String>>> sheets) {
    String esc(String v) => v
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;');
    String col(int i) {
      var n = i + 1;
      var s = '';
      while (n > 0) {
        final r = (n - 1) % 26;
        s = String.fromCharCode(65 + r) + s;
        n = (n - 1) ~/ 26;
      }
      return s;
    }

    final number = RegExp(r'^-?(0|[1-9]\d*)(\.\d+)?$');
    const head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';
    const main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
    const rel =
        'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
    const pkg = 'http://schemas.openxmlformats.org/package/2006/relationships';
    final names = sheets.keys.toList();
    final zip = Archive();
    void add(String path, String xml) => zip.addFile(
        ArchiveFile.bytes(path, dart_convert.utf8.encode(head + xml)));

    add(
      '[Content_Types].xml',
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
          '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
          '${[for (var i = 0; i < names.length; i++) '<Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
          '</Types>',
    );
    add(
      '_rels/.rels',
      '<Relationships xmlns="$pkg">'
          '<Relationship Id="rId1" Type="$rel/officeDocument" Target="xl/workbook.xml"/>'
          '</Relationships>',
    );
    add(
      'xl/workbook.xml',
      '<workbook xmlns="$main" xmlns:r="$rel"><sheets>'
          '${[for (var i = 0; i < names.length; i++) '<sheet name="${esc(names[i])}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
          '</sheets></workbook>',
    );
    add(
      'xl/_rels/workbook.xml.rels',
      '<Relationships xmlns="$pkg">'
          '${[for (var i = 0; i < names.length; i++) '<Relationship Id="rId${i + 1}" Type="$rel/worksheet" Target="worksheets/sheet${i + 1}.xml"/>'].join()}'
          '<Relationship Id="rId${names.length + 1}" Type="$rel/styles" Target="styles.xml"/>'
          '</Relationships>',
    );
    add(
      'xl/styles.xml',
      '<styleSheet xmlns="$main">'
          '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font>'
          '<font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
          '<fills count="2"><fill><patternFill patternType="none"/></fill>'
          '<fill><patternFill patternType="gray125"/></fill></fills>'
          '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
          '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
          '<cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
          '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/></cellXfs>'
          '</styleSheet>',
    );
    for (var i = 0; i < names.length; i++) {
      final rows = sheets[names[i]]!;
      final width = rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
      final b = StringBuffer()
        ..write('<worksheet xmlns="$main"><sheetViews><sheetView workbookViewId="0">')
        ..write('<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>')
        ..write('</sheetView></sheetViews>');
      if (width > 0) {
        b.write('<cols><col min="1" max="$width" width="18" customWidth="1"/></cols>');
      }
      b.write('<sheetData>');
      for (var r = 0; r < rows.length; r++) {
        b.write('<row r="${r + 1}">');
        for (var c = 0; c < rows[r].length; c++) {
          final v = rows[r][c];
          if (v.isEmpty) continue;
          final ref = '${col(c)}${r + 1}';
          final style = r == 0 ? ' s="1"' : '';
          if (r > 0 && number.hasMatch(v)) {
            b.write('<c r="$ref"$style><v>$v</v></c>');
          } else {
            b.write(
              '<c r="$ref" t="inlineStr"$style><is><t xml:space="preserve">'
              '${esc(v)}</t></is></c>',
            );
          }
        }
        b.write('</row>');
      }
      b.write('</sheetData></worksheet>');
      add('xl/worksheets/sheet${i + 1}.xml', b.toString());
    }
    return ZipEncoder().encodeBytes(zip);
  }

  /// Amounts without trailing zeros (1734.5, 86.73), as in the B2BINV sheet.
  static String _gstNum(double v) {
    final s = v.toStringAsFixed(2);
    final t = s.contains('.')
        ? s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
        : s;
    return t == '-0' ? '0' : t;
  }

  static const _gstCsvMonths = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  static String _gstDate(DateTime t) =>
      '${t.day.toString().padLeft(2, '0')}-${_gstCsvMonths[t.month - 1]}-'
      '${(t.year % 100).toString().padLeft(2, '0')}';

  static String _formatRate(double r) =>
      r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toStringAsFixed(2);

  /// Place of supply is not recorded per bill, so it is taken from the state
  /// code at the start of the store GSTIN.
  String _storePlaceOfSupply() {
    final g = _storeGstin.trim();
    return g.length >= 2 ? g.substring(0, 2) : '';
  }


  /// The period the GST page is showing — the export covers exactly what is
  /// on screen, so the file and the page can never disagree.
  (DateTime, DateTime, String) _gstExportRange() => _gstRangeFor(_gstPeriod);

  /// The month's GST sales, in the B2BINV layout the accountant reads.
  ///
  /// One row per bill: this app bills at a single store-wide rate, so a bill
  /// never splits across slabs the way the Windows per-line rates can. Bills
  /// raised with the GST switch off are left out — they were never GST bills.
  /// Nothing here recomputes tax: every figure is the one stored on the sale.
  String? _gstSalesCsv() {
    final rows = _gstTx
        .where((t) => t.gstBilled && t.taxAmount.abs() >= 0.005)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    if (rows.isEmpty) return null;
    final pos = _storePlaceOfSupply();
    final rate = double.tryParse(_taxRateDisplay) ?? 0;
    final b = StringBuffer();
    b.writeln(
      'GST,NAME,INV_NO,INV_DATE,NET_AMT,POS,RC,APP_TAX,ITYPE,EC,TAX,TAXABLE,'
      'TAX_AMT,IGST,CGST,SGST',
    );
    for (final t in rows) {
      final taxable = t.subtotal - t.discountAmount;
      final tax = t.taxAmount;
      b.writeln(
        ',${_csvCell(t.customerName ?? '')},${_csvCell(billNo(t))},'
        '${_gstDate(t.createdAt)},${_gstNum(t.total)},${_csvCell(pos)},N,,Regular,,'
        '${_formatRate(rate)},${_gstNum(taxable)},${_gstNum(tax)},0,'
        '${_gstNum(tax / 2)},${_gstNum(tax / 2)}',
      );
    }
    return b.toString();
  }

  /// The month's purchases, in the same B2BINV layout as the sales report.
  ///
  /// Built from the dealer purchase ledger, so it matches what Reports →
  /// Dealers shows. A line marked "not in GST report" is left out. The
  /// taxable value is the one typed from the supplier's invoice when there
  /// was one, else derived from the GST-inclusive amount — the same rule the
  /// purchase register on screen uses.
  Future<String?> _gstPurchaseCsv(DateTime from, DateTime to) async {
    final all = _gstPurchases.isNotEmpty
        ? _gstPurchases
        : await LocalDbService.getDealerPurchasesBetween(from, to);
    final rows = all.where((p) => p.inGstReport).toList()
      ..sort((a, b) => a.purchaseDate.compareTo(b.purchaseDate));
    if (rows.isEmpty) return null;
    // This app does not record a dealer's GSTIN, so GST and SUPPLIER_STATE
    // are left blank and the tax is split CGST/SGST. An inter-state purchase
    // has to be moved to IGST by hand until dealers carry a GSTIN.
    final b = StringBuffer();
    b.writeln(
      'GST,NAME,INV_NO,INV_DATE,NET_AMT,RC,APP_TAX,ITYPE,EC,TAX,TAXABLE,'
      'TAX_AMT,IGST,CGST,SGST,SUPPLIER_STATE',
    );
    for (final p in rows) {
      final taxable = p.taxableValue > 0
          ? p.taxableValue
          : p.amount / (1 + p.taxPercent / 100);
      final tax = p.amount - taxable;
      b.writeln(
        ',${_csvCell(p.dealerName)},${_csvCell(p.invoiceNo)},'
        '${_gstDate(p.purchaseDate)},${_gstNum(p.amount)},N,,Regular,,'
        '${_formatRate(p.taxPercent)},${_gstNum(taxable)},${_gstNum(tax)},0,'
        '${_gstNum(tax / 2)},${_gstNum(tax / 2)},',
      );
    }
    return b.toString();
  }

  /// One box of toggles: tick what is wanted, and it all goes into a single
  /// "<Month> GST Report.zip" — the bill PDFs in a folder of their own, and
  /// an Excel file for each report beside them. Mirrors the Windows export so
  /// both tills hand the accountant the same bundle.
  Future<void> _showGstExportDialog() async {
    final options = <(String, IconData, String)>[
      ('zip', Icons.folder_zip_outlined, 'Bill PDFs (ZIP)'),
      ('csv', Icons.table_chart_outlined, 'Sales report'),
      ('purchase', Icons.local_shipping_outlined, 'Purchase report'),
    ];
    final on = {'zip': true, 'csv': true, 'purchase': true};
    final (from, to, periodLabel) = _gstExportRange();
    final baseName = '$periodLabel $_taxLabel Report';

    final go = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(builder: (dialogCtx, setLocal) {
        final count = on.values.where((v) => v).length;
        return Dialog(
          backgroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 2),
                  child: Text('Export $_taxLabel record',
                      style: GoogleFonts.manrope(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textDark)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Text(periodLabel,
                      style: GoogleFonts.inter(
                          fontSize: 12.5, color: AppColors.textMuted)),
                ),
                for (final (key, icon, label) in options)
                  InkWell(
                    onTap: () => setLocal(() => on[key] = !on[key]!),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 8),
                      child: Row(children: [
                        Icon(icon, size: 17, color: AppColors.textMuted),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(label,
                              style: GoogleFonts.inter(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.textDark)),
                        ),
                        Transform.scale(
                          scale: 0.75,
                          child: Switch(
                            value: on[key]!,
                            onChanged: (v) => setLocal(() => on[key] = v),
                            activeTrackColor: AppColors.primary,
                            activeThumbColor: Colors.white,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                      ]),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                  child: Row(children: [
                    const Spacer(),
                    TextButton(
                      onPressed: () => Navigator.pop(dialogCtx, false),
                      child: Text('Cancel',
                          style: GoogleFonts.inter(
                              fontSize: 13, color: AppColors.textMuted)),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: count == 0
                          ? null
                          : () => Navigator.pop(dialogCtx, true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        disabledBackgroundColor: AppColors.border,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 14),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9)),
                      ),
                      child: Text(
                          count == 1 ? 'Export 1 file' : 'Export $count files',
                          style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Colors.white)),
                    ),
                  ]),
                ),
              ],
            ),
          ),
        );
      }),
    );
    if (!mounted || go != true) return;

    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Export $_taxLabel record',
      fileName: '$baseName.zip',
    );
    if (path == null || !mounted) return;

    final bundle = Archive();
    // Each part reports its own "nothing in this period" and adds nothing,
    // so the bundle holds whatever had something to export.
    final missing = <String>[];

    if (on['zip']!) {
      final bills = _gstTx
          .where((t) => t.gstBilled && t.taxAmount.abs() >= 0.005)
          .toList();
      var written = 0;
      for (final t in bills) {
        try {
          final bytes = await ReceiptPrinter.buildPdf(
            t,
            storeName: _storeName, storeAddress: _storeAddress,
            storePhone: _storePhone, storeEmail: _storeEmail,
            storeGstin: _storeGstin, receiptFooter: _receiptFooter,
            taxLabel: _taxLabel, taxRate: _taxRateDisplay,
            currencySymbol: _currencySymbol, paperSize: _paperSize,
            orientation: _printOrientation, layout: _invoiceLayout,
            storeTerms: _storeTerms, logoPath: _logoPath,
            storeUpiId: _storeUpiId,
          );
          // A "/" in an invoice number is a folder separator inside a zip,
          // so INV/26-27/0042 would nest three levels deep.
          final safe = _pathSafe(billNo(t)).replaceAll('/', '-');
          bundle.addFile(
              ArchiveFile.bytes('$periodLabel Bills/$safe.pdf', bytes));
          written++;
        } catch (_) {
          // One unprintable bill must not lose the rest of the bundle.
        }
      }
      if (written == 0) missing.add('bills');
    }
    if (!mounted) return;

    final sheets = <String, String>{};
    if (on['csv']!) {
      final csv = _gstSalesCsv();
      if (csv == null) {
        missing.add('sales report');
      } else {
        sheets['Sales'] = csv;
      }
    }
    if (on['purchase']!) {
      final csv = await _gstPurchaseCsv(from, to);
      if (csv == null) {
        missing.add('purchase report');
      } else {
        sheets['Purchase'] = csv;
      }
    }
    if (!mounted) return;

    for (final e in sheets.entries) {
      bundle.addFile(ArchiveFile.bytes(
        '$periodLabel ${e.key} Report.xlsx',
        _xlsxBytes({e.key: _parseCsv(e.value)}),
      ));
    }
    if (bundle.isEmpty) {
      _showToast('Nothing to export for $periodLabel', isError: true);
      return;
    }
    final withExt = path.toLowerCase().endsWith('.zip') ? path : '$path.zip';
    try {
      await File(withExt).writeAsBytes(ZipEncoder().encodeBytes(bundle));
      if (!mounted) return;
      _showToast(
        missing.isEmpty
            ? 'Saved $withExt'
            : 'Saved $withExt — no ${missing.join(', ')} in this period',
        isError: missing.isNotEmpty,
      );
    } catch (e) {
      if (mounted) _showToast('Could not save: $e', isError: true);
    }
  }

  // ── GST page ────────────────────────────────────────────────────────────
  // Read-only, and laid out to match the Windows app so both tills show the
  // shop the same figures. Nothing here recomputes tax: the taxable value and
  // the tax are the ones stored on the sale, and CGST/SGST are simply half of
  // that tax each. The rate shown is derived back from those two, so a
  // rounded-off bill honestly reads 4.96% rather than a tidy 5%.

  /// The period the GST page is showing, with its label.
  (DateTime, DateTime, String) _gstRangeFor(String period) {
    const full = [
      'January', 'February', 'March', 'April', 'May', 'June', 'July',
      'August', 'September', 'October', 'November', 'December',
    ];
    final now = DateTime.now();
    if (period == 'last') {
      final from = DateTime(now.year, now.month - 1, 1);
      final to = DateTime(now.year, now.month, 0, 23, 59, 59);
      return (from, to, '${full[from.month - 1]} ${from.year}');
    }
    if (period == 'custom' && _gstCustomRange != null) {
      final r = _gstCustomRange!;
      final to = DateTime(r.end.year, r.end.month, r.end.day, 23, 59, 59);
      String d(DateTime t) => '${t.day} ${full[t.month - 1].substring(0, 3)}';
      return (r.start, to, '${d(r.start)} – ${d(r.end)} ${r.end.year}');
    }
    final from = DateTime(now.year, now.month, 1);
    final to = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
    return (from, to, '${full[now.month - 1]} ${now.year} (to date)');
  }

  /// Loads the sales and purchases for the selected period.
  Future<void> _loadGstPeriod() async {
    final (from, to, _) = _gstRangeFor(_gstPeriod);
    if (mounted) setState(() => _gstLoading = true);
    final tx = await LocalDbService.getTransactionsForRange(from, to);
    final purchases = await LocalDbService.getDealerPurchasesBetween(from, to);
    if (!mounted) return;
    setState(() {
      _gstTx = tx;
      _gstPurchases = purchases;
      _gstLoading = false;
    });
  }

  /// The bills that belong in the GST return: raised under GST, and carrying
  /// tax. A return or exchange keeps its sign, so a refund reduces the month.
  List<TransactionRecord> get _gstSalesRows {
    final q = _gstSearch.trim().toLowerCase();
    final rows = _gstTx
        .where((t) => t.gstBilled && t.taxAmount.abs() >= 0.005)
        .where((t) => q.isEmpty
            || billNo(t).toLowerCase().contains(q)
            || (t.customerName ?? '').toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return rows;
  }

  List<DealerPurchase> get _gstPurchaseRows {
    final q = _gstSearch.trim().toLowerCase();
    final rows = _gstPurchases
        .where((p) => p.inGstReport)
        .where((p) => q.isEmpty
            || p.invoiceNo.toLowerCase().contains(q)
            || p.dealerName.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => b.purchaseDate.compareTo(a.purchaseDate));
    return rows;
  }

  /// (taxable, tax) for a sale — both stored on the bill, never recomputed.
  (double, double) _gstSaleParts(TransactionRecord t) =>
      (t.subtotal - t.discountAmount, t.taxAmount);

  /// (taxable, tax) for a purchase: the figure typed from the supplier's
  /// invoice when there was one, else derived from the GST-inclusive amount.
  (double, double) _gstPurchaseParts(DealerPurchase p) {
    final taxable = p.taxableValue > 0
        ? p.taxableValue
        : p.amount / (1 + p.taxPercent / 100);
    return (taxable, p.amount - taxable);
  }

  /// True when a printer's name reads like an 80mm receipt printer, so the
  /// dialog can switch to Thermal on its own. Ported from the Windows app.
  bool _looksThermal(String name) {
    final n = name.toLowerCase();
    return n.contains('thermal') ||
        n.contains('receipt') ||
        n.contains('pos') ||
        n.contains('80mm') ||
        n.contains('58mm') ||
        RegExp(r'\b(pos|rp|tm|xp)[-_ ]?\d').hasMatch(n) ||
        n.contains('80');
  }

  Widget _buildGstView() {
    final isSales = _gstTab == 'sales';
    final (_, _, periodLabel) = _gstRangeFor(_gstPeriod);

    final parts = isSales
        ? [for (final t in _gstSalesRows) _gstSaleParts(t)]
        : [for (final p in _gstPurchaseRows) _gstPurchaseParts(p)];
    final totalTaxable = parts.fold<double>(0, (s, e) => s + e.$1);
    final totalTax = parts.fold<double>(0, (s, e) => s + e.$2);
    final count = parts.length;

    String fmt(double v) => _fmtComma(v);

    Widget card(IconData icon, Color tint, String value, String label) =>
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, size: 18, color: tint),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.manrope(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textDark)),
                    Text(label,
                        style: GoogleFonts.inter(
                            fontSize: 12, color: AppColors.textMuted)),
                  ],
                ),
              ),
            ]),
          ),
        );

    Widget periodBtn(String key, String label, {IconData? icon}) {
      final on = _gstPeriod == key;
      return Padding(
        padding: const EdgeInsets.only(left: 8),
        child: ElevatedButton.icon(
          onPressed: () async {
            if (key == 'custom') {
              final picked = await showDateRangePicker(
                context: context,
                firstDate: DateTime(2020),
                lastDate: DateTime.now(),
                initialDateRange: _gstCustomRange,
              );
              if (picked == null) return;
              _gstCustomRange = picked;
            }
            setState(() => _gstPeriod = key);
            _loadGstPeriod();
          },
          icon: icon == null
              ? const SizedBox.shrink()
              : Icon(icon, size: 14),
          label: Text(label,
              style: GoogleFonts.inter(
                  fontSize: 12.5, fontWeight: FontWeight.w600)),
          style: ElevatedButton.styleFrom(
            backgroundColor: on ? AppColors.primary : Colors.white,
            foregroundColor: on ? Colors.white : AppColors.textDark,
            elevation: 0,
            side: BorderSide(color: on ? AppColors.primary : AppColors.border),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9)),
          ),
        ),
      );
    }

    Widget tabBtn(String key, String label) {
      final on = _gstTab == key;
      return GestureDetector(
        onTap: () => setState(() => _gstTab = key),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 9),
          decoration: BoxDecoration(
            color: on ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: on
                ? const [BoxShadow(color: Color(0x14000000), blurRadius: 6)]
                : null,
          ),
          child: Text(label,
              style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                  color: on ? AppColors.textDark : AppColors.textMuted)),
        ),
      );
    }

    Widget head(String s, int flex, {TextAlign align = TextAlign.left}) =>
        Expanded(
          flex: flex,
          child: Text(s,
              textAlign: align,
              style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: AppColors.textMuted)),
        );

    Widget cell(String s, int flex,
            {TextAlign align = TextAlign.left, bool bold = false}) =>
        Expanded(
          flex: flex,
          child: Text(s,
              textAlign: align,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                  color: AppColors.textDark)),
        );

    String when(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}'
        ' ${TimeOfDay.fromDateTime(d).format(context)}';

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // ── Controls ──
      Row(children: [
        Text('For $periodLabel',
            style: GoogleFonts.inter(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: AppColors.textDark)),
        const Spacer(),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            tabBtn('sales', 'Sales'),
            tabBtn('purchase', 'Purchase'),
          ]),
        ),
        const Spacer(),
        periodBtn('month', 'This Month'),
        periodBtn('last', 'Last Month'),
        periodBtn('custom', 'Custom',
            icon: Icons.calendar_today_outlined),
        const SizedBox(width: 8),
        ElevatedButton.icon(
          onPressed: _showGstExportDialog,
          icon: const Icon(Icons.download_rounded, size: 16),
          label: Text('Export $_taxLabel record',
              style: GoogleFonts.inter(
                  fontSize: 12.5, fontWeight: FontWeight.w700)),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
          ),
        ),
      ]),
      const SizedBox(height: 20),

      // ── Totals ──
      Row(children: [
        card(Icons.currency_rupee_rounded, AppColors.accentBlue,
            fmt(totalTaxable), 'Taxable Value'),
        const SizedBox(width: 16),
        card(Icons.currency_rupee_rounded, AppColors.success, fmt(totalTax),
            '$_taxLabel ${isSales ? 'Collected' : 'Paid'}'),
        const SizedBox(width: 16),
        card(Icons.call_split_rounded, const Color(0xFF8B5CF6),
            fmt(totalTax / 2), 'CGST'),
        const SizedBox(width: 16),
        card(Icons.call_split_rounded, const Color(0xFF8B5CF6),
            fmt(totalTax / 2), 'SGST'),
      ]),
      const SizedBox(height: 18),

      // ── Table ──
      Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(isSales ? 'Invoices' : 'Purchases',
                style: GoogleFonts.manrope(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark)),
            const SizedBox(width: 10),
            Text('$count taxable',
                style: GoogleFonts.inter(
                    fontSize: 12.5, color: AppColors.textMuted)),
            const Spacer(),
            SizedBox(
              width: 300,
              height: 40,
              child: TextField(
                controller: _gstSearchCtrl,
                onChanged: (v) => setState(() => _gstSearch = v),
                style: GoogleFonts.inter(fontSize: 13),
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search, size: 17),
                  hintText: isSales
                      ? 'Search invoice or customer'
                      : 'Search bill or dealer',
                  hintStyle: GoogleFonts.inter(
                      fontSize: 13, color: AppColors.textMuted),
                  filled: true,
                  fillColor: AppColors.surfaceVariant,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            head('DATE', 3),
            head('INVOICE', 3),
            head(isSales ? 'CUSTOMER' : 'DEALER', 3),
            head('RATE', 2, align: TextAlign.right),
            head('TAXABLE', 3, align: TextAlign.right),
            head('CGST', 3, align: TextAlign.right),
            head('SGST', 3, align: TextAlign.right),
            head('TOTAL TAX', 3, align: TextAlign.right),
          ]),
          const SizedBox(height: 6),
          const Divider(height: 1, color: AppColors.border),
          if (_gstLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (count == 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: Column(children: [
                  Icon(Icons.receipt_long_outlined,
                      size: 34,
                      color: AppColors.textMuted.withValues(alpha: 0.5)),
                  const SizedBox(height: 10),
                  Text(
                      isSales
                          ? 'No $_taxLabel invoices in this period'
                          : 'No $_taxLabel purchases in this period',
                      style: GoogleFonts.inter(
                          fontSize: 13, color: AppColors.textMuted)),
                ]),
              ),
            )
          else if (isSales)
            for (final t in _gstSalesRows)
              Builder(builder: (_) {
                final (taxable, tax) = _gstSaleParts(t);
                final rate = taxable.abs() < 0.005 ? 0.0 : tax / taxable * 100;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Row(children: [
                    cell(when(t.createdAt), 3),
                    cell(billNo(t), 3, bold: true),
                    cell(
                        (t.customerName?.isNotEmpty == true)
                            ? t.customerName!
                            : 'Walk In',
                        3),
                    cell('${rate.toStringAsFixed(rate == rate.roundToDouble() ? 0 : 2)}%',
                        2,
                        align: TextAlign.right),
                    cell(fmt(taxable), 3, align: TextAlign.right),
                    cell(fmt(tax / 2), 3, align: TextAlign.right),
                    cell(fmt(tax / 2), 3, align: TextAlign.right),
                    cell(fmt(tax), 3, align: TextAlign.right, bold: true),
                  ]),
                );
              })
          else
            for (final p in _gstPurchaseRows)
              Builder(builder: (_) {
                final (taxable, tax) = _gstPurchaseParts(p);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Row(children: [
                    cell(when(p.purchaseDate), 3),
                    cell(p.invoiceNo.isEmpty ? '—' : p.invoiceNo, 3,
                        bold: true),
                    cell(p.dealerName.isEmpty ? '—' : p.dealerName, 3),
                    cell('${_formatRate(p.taxPercent)}%', 2,
                        align: TextAlign.right),
                    cell(fmt(taxable), 3, align: TextAlign.right),
                    cell(fmt(tax / 2), 3, align: TextAlign.right),
                    cell(fmt(tax / 2), 3, align: TextAlign.right),
                    cell(fmt(tax), 3, align: TextAlign.right, bold: true),
                  ]),
                );
              }),
        ]),
      ),
    ]);
  }


  // and hands it to the existing (approved) print/PDF pipeline as docType
  // 'Quotation'.

  double get _quoteSubtotal =>
      _quoteLines.fold(0.0, (s, l) => s + l.total);

  double get _quoteTaxAmount {
    if (!_quoteApplyTax) return 0;
    final rate = double.tryParse(_taxRateDisplay) ?? 0;
    return _quoteSubtotal * rate / 100;
  }

  List<_QuoteLine> get _validQuoteLines => _quoteLines
      .where((l) => l.name.text.trim().isNotEmpty && l.priceValue > 0)
      .toList();

  TransactionRecord _quoteTx() {
    _quoteNumber ??=
        'QTN-${DateTime.now().millisecondsSinceEpoch.toRadixString(36).toUpperCase()}';
    final items = _validQuoteLines
        .map((l) => TransactionItem(
              productId: '',
              productName: l.name.text.trim(),
              price: l.priceValue,
              quantity: l.qty,
            ))
        .toList();
    return TransactionRecord(
      id: const Uuid().v4(),
      invoiceNumber: _quoteNumber,
      customerName: _quoteCustomerCtrl.text.trim().isEmpty
          ? null
          : _quoteCustomerCtrl.text.trim(),
      customerPhone: _quotePhoneCtrl.text.trim().isEmpty
          ? null
          : _quotePhoneCtrl.text.trim(),
      items: items,
      subtotal: _quoteSubtotal,
      discountAmount: 0,
      taxAmount: _quoteTaxAmount,
      total: _quoteSubtotal + _quoteTaxAmount,
      paymentMethod: 'Quotation',
      createdAt: DateTime.now(),
    );
  }

  Future<Uint8List> _quotePdfBytes() => ReceiptPrinter.buildPdf(
        _quoteTx(),
        storeName: _storeName, storeAddress: _storeAddress,
        storePhone: _storePhone, storeEmail: _storeEmail,
        storeGstin: _storeGstin, receiptFooter: _receiptFooter,
        taxLabel: _taxLabel,
        taxRate: _quoteApplyTax ? _taxRateDisplay : '0',
        currencySymbol: _currencySymbol, paperSize: _paperSize,
        orientation: _printOrientation, layout: _invoiceLayout,
        storeTerms: _storeTerms, logoPath: _logoPath,
        storeUpiId: _storeUpiId, docType: 'Quotation',
      );

  Future<void> _printQuotation() async {
    if (_validQuoteLines.isEmpty) {
      _showToast('Add at least one item with a price', isError: true);
      return;
    }
    await _printRecord(_quoteTx(), docType: 'Quotation', toPrinter: true);
  }

  Future<void> _saveQuotationPdf() async {
    if (_validQuoteLines.isEmpty) {
      _showToast('Add at least one item with a price', isError: true);
      return;
    }
    try {
      final bytes = await _quotePdfBytes();
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Quotation PDF',
        fileName: '${_quoteNumber ?? 'Quotation'}.pdf',
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      if (path == null) return;
      final target = path.toLowerCase().endsWith('.pdf') ? path : '$path.pdf';
      await File(target).writeAsBytes(bytes);
      if (mounted) _showToast('Quotation saved');
    } catch (e) {
      if (mounted) _showToast('Could not save PDF: $e', isError: true);
    }
  }

  Future<void> _shareQuotation() async {
    if (_validQuoteLines.isEmpty) {
      _showToast('Add at least one item with a price', isError: true);
      return;
    }
    try {
      final bytes = await _quotePdfBytes();
      await Printing.sharePdf(
        bytes: bytes,
        filename: '${_quoteNumber ?? 'Quotation'}.pdf',
      );
    } catch (e) {
      if (mounted) _showToast('Could not share: $e', isError: true);
    }
  }

  void _clearQuotation() {
    setState(() {
      for (final l in _quoteLines) {
        l.dispose();
      }
      _quoteLines.clear();
      _quoteCustomerCtrl.clear();
      _quotePhoneCtrl.clear();
      _quoteNumber = null;
    });
  }

  void _addQuoteLineFromProducts() {
    String query = '';
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
        final list = _products
            .where((p) =>
                p.name.toLowerCase().contains(query.toLowerCase()))
            .toList();
        return Dialog(
          backgroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: SizedBox(
            width: 420,
            height: 480,
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  autofocus: true,
                  onChanged: (v) => setLocal(() => query = v),
                  decoration: InputDecoration(
                    hintText: 'Search products...',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                    isDense: true,
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final p = list[i];
                    return ListTile(
                      dense: true,
                      title: Text(p.name,
                          style: GoogleFonts.inter(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                      trailing: Text(
                          '$_currencySymbol${p.price.toStringAsFixed(2)}',
                          style: GoogleFonts.inter(fontSize: 13)),
                      onTap: () {
                        setState(() => _quoteLines.add(_QuoteLine(
                              initialName: p.name,
                              initialPrice: p.price.toStringAsFixed(2),
                            )));
                        Navigator.pop(ctx);
                      },
                    );
                  },
                ),
              ),
            ]),
          ),
        );
      }),
    );
  }

  Widget _quoteLineRow(int i) {
    final l = _quoteLines[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        Expanded(
          flex: 5,
          child: TextField(
            controller: l.name,
            onChanged: (_) => setState(() {}),
            style: GoogleFonts.inter(fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Item name',
              isDense: true,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 120,
          child: TextField(
            controller: l.price,
            onChanged: (_) => setState(() {}),
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            style: GoogleFonts.inter(fontSize: 13),
            decoration: InputDecoration(
              hintText: '0.00',
              prefixText: _currencySymbol,
              isDense: true,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          icon: const Icon(Icons.remove_circle_outline, size: 18),
          color: AppColors.textMuted,
          onPressed: l.qty > 1 ? () => setState(() => l.qty--) : null,
        ),
        SizedBox(
            width: 24,
            child: Center(
                child: Text('${l.qty}',
                    style: GoogleFonts.inter(
                        fontSize: 13, fontWeight: FontWeight.w700)))),
        IconButton(
          icon: const Icon(Icons.add_circle_outline, size: 18),
          color: AppColors.textMuted,
          onPressed: () => setState(() => l.qty++),
        ),
        SizedBox(
          width: 84,
          child: Text(
            '$_currencySymbol${l.total.toStringAsFixed(2)}',
            textAlign: TextAlign.right,
            style:
                GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.close, size: 16),
          color: AppColors.textMuted,
          onPressed: () => setState(() {
            final l = _quoteLines.removeAt(i);
            Future.delayed(const Duration(milliseconds: 400), l.dispose);
          }),
        ),
      ]),
    );
  }

  Widget _quoteActionButton(String label, IconData icon, VoidCallback onTap,
      {bool filled = false}) {
    return SizedBox(
      width: double.infinity,
      child: filled
          ? ElevatedButton.icon(
              onPressed: onTap,
              icon: Icon(icon, size: 16),
              label: Text(label,
                  style: GoogleFonts.inter(
                      fontSize: 13, fontWeight: FontWeight.w600)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            )
          : OutlinedButton.icon(
              onPressed: onTap,
              icon: Icon(icon, size: 16, color: AppColors.textDark),
              label: Text(label,
                  style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textDark)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.border),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
    );
  }

  Widget _buildQuotationView() {
    return Expanded(
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // ── Items editor ──
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _quoteCustomerCtrl,
                        style: GoogleFonts.inter(fontSize: 13),
                        decoration: InputDecoration(
                          hintText: 'Customer name',
                          prefixIcon: const Icon(Icons.person_outline, size: 16),
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 190,
                      child: TextField(
                        controller: _quotePhoneCtrl,
                        style: GoogleFonts.inter(fontSize: 13),
                        decoration: InputDecoration(
                          hintText: 'Phone',
                          prefixIcon: const Icon(Icons.phone_outlined, size: 16),
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 16),
                  Expanded(
                    child: _quoteLines.isEmpty
                        ? Center(
                            child: Text(
                                'No items yet — type one below or pick from your products.',
                                style: GoogleFonts.inter(
                                    fontSize: 13, color: AppColors.textMuted)))
                        : ListView.builder(
                            itemCount: _quoteLines.length,
                            itemBuilder: (_, i) => _quoteLineRow(i),
                          ),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    OutlinedButton.icon(
                      onPressed: () =>
                          setState(() => _quoteLines.add(_QuoteLine())),
                      icon: const Icon(Icons.add, size: 16),
                      label: Text('Add item',
                          style: GoogleFonts.inter(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: _addQuoteLineFromProducts,
                      icon: const Icon(Icons.inventory_2_outlined, size: 16),
                      label: Text('From products',
                          style: GoogleFonts.inter(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                    ),
                  ]),
                ]),
          ),
        ),
        const SizedBox(width: 16),
        // ── Summary + actions ──
        SizedBox(
          width: 300,
          child: Column(children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(children: [
                if (_quoteNumber != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(children: [
                      Text('No.',
                          style: GoogleFonts.inter(
                              fontSize: 12, color: AppColors.textMuted)),
                      const Spacer(),
                      Text(_quoteNumber!,
                          style: GoogleFonts.inter(
                              fontSize: 12, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                Row(children: [
                  Text('Subtotal',
                      style: GoogleFonts.inter(
                          fontSize: 13, color: AppColors.textMuted)),
                  const Spacer(),
                  Text('$_currencySymbol${_quoteSubtotal.toStringAsFixed(2)}',
                      style: GoogleFonts.inter(
                          fontSize: 13, fontWeight: FontWeight.w600)),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  SizedBox(
                    width: 22, height: 22,
                    child: Checkbox(
                      value: _quoteApplyTax,
                      onChanged: (v) =>
                          setState(() => _quoteApplyTax = v ?? true),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text('$_taxLabel ($_taxRateDisplay%)',
                      style: GoogleFonts.inter(
                          fontSize: 13, color: AppColors.textMuted)),
                  const Spacer(),
                  Text('$_currencySymbol${_quoteTaxAmount.toStringAsFixed(2)}',
                      style: GoogleFonts.inter(
                          fontSize: 13, fontWeight: FontWeight.w600)),
                ]),
                const Divider(height: 24, color: AppColors.border),
                Row(children: [
                  Text('Total',
                      style: GoogleFonts.manrope(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                  const Spacer(),
                  Text(
                      '$_currencySymbol${(_quoteSubtotal + _quoteTaxAmount).toStringAsFixed(2)}',
                      style: GoogleFonts.manrope(
                          fontSize: 17, fontWeight: FontWeight.w800)),
                ]),
              ]),
            ),
            const SizedBox(height: 14),
            _quoteActionButton(
                'Print Quotation', Icons.print_outlined, _printQuotation,
                filled: true),
            const SizedBox(height: 8),
            _quoteActionButton(
                'Save as PDF', Icons.picture_as_pdf_outlined, _saveQuotationPdf),
            const SizedBox(height: 8),
            _quoteActionButton(
                'Send / Share', Icons.ios_share_outlined, _shareQuotation),
            const SizedBox(height: 8),
            _quoteActionButton('Clear', Icons.delete_outline, _clearQuotation),
          ]),
        ),
      ]),
    );
  }

  // ── Reports View ─────────────────────────────────────────────────────────────

  Future<void> _loadReportCustomers() async {
    final customers = await LocalDbService.getCustomers();
    if (mounted) setState(() => _reportCustomers = customers);
  }

  Future<void> _loadReportDealers() async {
    final dealers = await LocalDbService.getDealers();
    if (mounted) setState(() => _reportDealers = dealers);
  }

  Widget _buildReportsView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_reportView, style: GoogleFonts.manrope(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                  Text(_fmtDate(DateTime.now()), style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w300, color: AppColors.textMuted)),
                ],
              ),
              const Spacer(),
              if (_reportView == 'Sales' || _reportView == 'GST') ...[
                _reportPeriodBtn('Today'),
                const SizedBox(width: 6),
                _reportPeriodBtn('This Week'),
                const SizedBox(width: 6),
                _reportPeriodBtn('This Month'),
                const SizedBox(width: 8),
                _customPeriodBtn(),
              ],
            ],
          ),
          const SizedBox(height: 24),
          if (_reportView == 'Sales')         _buildSalesReport()
          else if (_reportView == 'Customers') _buildCustomersReport()
          else if (_reportView == 'Dealers')   _buildDealersReport()
          else if (_reportView == 'GST')       _buildGstReport()
          else                                 _buildInventoryReport(),
        ],
      ),
    );
  }

  // ── GST sub-view ───────────────────────────────────────────────────────────

  /// Date range the GST report covers, from the same period buttons the Sales
  /// report uses.
  DateTimeRange _gstRange() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (_reportSalesPeriod) {
      case 'Today':
        return DateTimeRange(start: today, end: now);
      case 'This Week':
        // Mon–today, matching the dashboard.
        return DateTimeRange(
            start: today.subtract(Duration(days: today.weekday - 1)), end: now);
      case 'Custom':
        final c = _customRange;
        if (c != null) {
          return DateTimeRange(
              start: DateTime(c.start.year, c.start.month, c.start.day),
              end: DateTime(c.end.year, c.end.month, c.end.day, 23, 59, 59));
        }
        return DateTimeRange(start: DateTime(now.year, now.month, 1), end: now);
      default:
        return DateTimeRange(start: DateTime(now.year, now.month, 1), end: now);
    }
  }

  /// Input GST claimable on stock bought in the period, grouped by slab.
  ///
  /// The BUYING price a shop enters is GST-inclusive, so the tax is backed out
  /// of the line amount rather than added to it:
  ///   taxable  = amount / (1 + rate/100)
  ///   inputGst = amount - taxable
  /// Nothing here writes to the ledger; it only reads purchases back.
  Widget _buildGstReport() {
    final range = _gstRange();
    return FutureBuilder<List<DealerPurchase>>(
      future: LocalDbService.getDealerPurchasesBetween(range.start, range.end),
      builder: (ctx, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.only(top: 60),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        // Batches switched off in Bulk Add are kept out of the totals.
        final purchases = (snap.data ?? const <DealerPurchase>[])
            .where((p) => p.inGstReport)
            .toList();

        String fmtAmt(double v) {
          final parts = v.toStringAsFixed(2).split('.');
          final intPart = parts[0];
          final buf = StringBuffer();
          for (int i = 0; i < intPart.length; i++) {
            if (i > 0 && (intPart.length - i) % 3 == 0) buf.write(',');
            buf.write(intPart[i]);
          }
          return '$_currencySymbol$buf.${parts[1]}';
        }

        // slab -> (gross, taxable, tax, lines)
        final bySlab = <double, List<double>>{};
        for (final p in purchases) {
          final slot = bySlab.putIfAbsent(p.taxPercent, () => [0, 0, 0, 0]);
          // The supplier's stated taxable value when one was entered; only
          // otherwise is it backed out of the GST-inclusive amount.
          final taxable = p.taxableValue > 0
              ? p.taxableValue
              : p.amount / (1 + p.taxPercent / 100);
          slot[0] += p.amount;
          slot[1] += taxable;
          slot[2] += p.amount - taxable;
          slot[3] += 1;
        }
        final slabs = bySlab.keys.toList()..sort();
        final totalGross = bySlab.values.fold<double>(0, (a, v) => a + v[0]);
        final totalTaxable = bySlab.values.fold<double>(0, (a, v) => a + v[1]);
        final totalTax = bySlab.values.fold<double>(0, (a, v) => a + v[2]);

        Widget cell(String t, {bool head = false, TextAlign align = TextAlign.right, int flex = 2}) =>
            Expanded(
              flex: flex,
              child: Text(t,
                  textAlign: align,
                  style: GoogleFonts.inter(
                      fontSize: head ? 10 : 13,
                      fontWeight: head ? FontWeight.w700 : FontWeight.w500,
                      letterSpacing: head ? 0.8 : 0,
                      color: head ? AppColors.textMuted : AppColors.textDark)),
            );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              _reportSummaryCard('Purchase value', fmtAmt(totalGross),
                  Icons.inventory_2_outlined, AppColors.accentBlue),
              const SizedBox(width: 14),
              _reportSummaryCard('Taxable value', fmtAmt(totalTaxable),
                  Icons.receipt_long_outlined, AppColors.primary),
              const SizedBox(width: 14),
              _reportSummaryCard('Input GST', fmtAmt(totalTax),
                  Icons.percent_rounded, const Color(0xFF1AAD56)),
            ]),
            const SizedBox(height: 24),
            Container(
              decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border)),
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
                  child: Row(children: [
                    cell('GST SLAB', head: true, align: TextAlign.left),
                    cell('LINES', head: true),
                    cell('PURCHASE VALUE', head: true, flex: 3),
                    cell('TAXABLE VALUE', head: true, flex: 3),
                    cell('INPUT GST', head: true, flex: 3),
                  ]),
                ),
                if (slabs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    child: Text('No purchases recorded in this period',
                        style: GoogleFonts.inter(
                            fontSize: 13, color: AppColors.textMuted)),
                  ),
                for (final slab in slabs)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                    decoration: const BoxDecoration(
                        border: Border(top: BorderSide(color: AppColors.border))),
                    child: Row(children: [
                      cell('${slab.toStringAsFixed(slab % 1 == 0 ? 0 : 2)}%',
                          align: TextAlign.left),
                      cell('${bySlab[slab]![3].toInt()}'),
                      cell(fmtAmt(bySlab[slab]![0]), flex: 3),
                      cell(fmtAmt(bySlab[slab]![1]), flex: 3),
                      cell(fmtAmt(bySlab[slab]![2]), flex: 3),
                    ]),
                  ),
              ]),
            ),
            const SizedBox(height: 14),
            Text(
                'Input GST claimable on stock bought from dealers in this period. '
                'Buying prices are treated as GST-inclusive. Purchases recorded '
                'without a dealer do not appear here.',
                style: GoogleFonts.inter(
                    fontSize: 11.5, color: AppColors.textMuted)),
          ],
        );
      },
    );
  }

  // ── Sales sub-view ─────────────────────────────────────────────────────────

  Widget _buildSalesReport() {
    final isCustom = _reportSalesPeriod == 'Custom';
    final isToday = _reportSalesPeriod == 'Today';
    final isWeek  = _reportSalesPeriod == 'This Week';

    final revenue  = isCustom ? _customSales : isToday ? _dashSales      : isWeek ? _dashWeekSales  : _dashMonthSales;
    final txCount  = isCustom ? _customTxCount : isToday ? _dashTxCount    : isWeek ? _dashWeekTxCount : _dashMonthTxCount;
    final items    = isCustom ? _customItems : isToday ? _dashItemsSold  : isWeek ? _dashWeekItems   : _dashMonthItems;
    final profit  = isCustom ? _customProfit : isToday ? _dashProfitToday : isWeek ? _dashProfitWeek  : _dashProfitMonth;
    final txList = isCustom ? _customTx : isToday ? _txListToday : isWeek ? _txListWeek : _txListMonth;
    final periodLabel = isCustom
        ? _customRangeLabel.toLowerCase()
        : isToday ? 'today' : isWeek ? 'this week' : 'this month';

    // Same cost basis the dashboard's profit cards use, so a row and the
    // card above it can never disagree.
    final buyingPrice = {for (final p in _products) p.id: p.buyingPrice};

    // Indian lakh/crore grouping, the same as _fmtComma and the Cash in Hand
    // card — this used to group in threes and read 187,543.88 beside a
    // 1,87,543.88 that meant the same money.
    String fmtAmt(double v) {
      final neg = v < 0;
      final parts = v.abs().toStringAsFixed(2).split('.');
      var intPart = parts[0];
      if (intPart.length > 3) {
        final last3 = intPart.substring(intPart.length - 3);
        final rest = intPart.substring(0, intPart.length - 3);
        final grouped = rest.replaceAllMapped(
            RegExp(r'(\d)(?=(\d{2})+$)'), (m) => '${m[1]},');
        intPart = '$grouped,$last3';
      }
      return '${neg ? '-' : ''}$_currencySymbol$intPart.${parts[1]}';
    }

    String fmtDate(DateTime dt) {
      final now = DateTime.now();
      if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
        final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
        final m = dt.minute.toString().padLeft(2, '0');
        final ampm = dt.hour < 12 ? 'AM' : 'PM';
        return '$h:$m $ampm';
      }
      return '${dt.day.toString().padLeft(2,'0')}/${dt.month.toString().padLeft(2,'0')} ${(dt.hour % 12 == 0 ? 12 : dt.hour % 12)}:${dt.minute.toString().padLeft(2,'0')} ${dt.hour < 12 ? 'AM' : 'PM'}';
    }

    return Column(
      children: [
        Row(children: [
          _reportSummaryCard('Total Sales', fmtAmt(revenue),  Icons.attach_money_rounded,  AppColors.accent,            currencyIcon: _currencySymbol),
          const SizedBox(width: 16),
          _reportSummaryCard('Transactions',  '$txCount',       Icons.receipt_long_rounded,  AppColors.accentBlue),
          const SizedBox(width: 16),
          _reportSummaryCard('Items Sold',    '$items',         Icons.shopping_bag_outlined, const Color(0xFFF59E0B)),
          const SizedBox(width: 16),
          _reportSummaryCard('Profit',          fmtAmt(profit),  Icons.trending_up_rounded,   const Color(0xFF8B5CF6),      currencyIcon: _currencySymbol),
        ]),
        const SizedBox(height: 16),
        _buildCashBankCard(txList),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Transaction History', style: GoogleFonts.manrope(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                  Text('All transactions $periodLabel', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w300, color: AppColors.textMuted)),
                ])),
                const SizedBox(width: 16),
                SizedBox(
                  width: 240,
                  height: 36,
                  child: Container(
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.border)),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                      const SizedBox(width: 10),
                      const Icon(Icons.search_rounded, size: 15, color: AppColors.textMuted),
                      const SizedBox(width: 7),
                      Expanded(
                        child: TextField(
                          onChanged: (v) => setState(() => _salesSearchQuery = v),
                          style: GoogleFonts.inter(fontSize: 12, color: AppColors.textDark),
                          decoration: InputDecoration(
                            hintText: 'Search customer, items...',
                            hintStyle: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted),
                            border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      if (_salesSearchQuery.isNotEmpty)
                        GestureDetector(
                          onTap: () => setState(() => _salesSearchQuery = ''),
                          child: const Padding(
                            padding: EdgeInsets.only(right: 8),
                            child: Icon(Icons.close_rounded, size: 13, color: AppColors.textMuted),
                          ),
                        )
                      else
                        const SizedBox(width: 8),
                    ]),
                  ),
                ),
                const SizedBox(width: 8),
                _printIconBtn(() => _printSalesTable(txList, periodLabel)),
              ]),
              const SizedBox(height: 16),
              if (txList.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: Text('No transactions $periodLabel', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted))),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  child: Row(children: [
                    Expanded(flex: 3, child: _dashColHeader('DATE / TIME')),
                    Expanded(flex: 3, child: _dashColHeader('INVOICE')),
                    Expanded(flex: 4, child: _dashColHeader('CUSTOMER')),
                    Expanded(flex: 2, child: _dashColHeader('ITEMS')),
                    Expanded(flex: 2, child: _dashColHeader('PAYMENT')),
                    Expanded(flex: 3, child: _dashColHeader('PROFIT', right: true)),
                    Expanded(flex: 3, child: _dashColHeader('TAXABLE', right: true)),
                    Expanded(flex: 3, child: _dashColHeader('TOTAL', right: true)),
                  ]),
                ),
                const Divider(height: 1, color: AppColors.border),
                ...(() {
                  final filtered = txList.where((t) {
                    if (_salesSearchQuery.isEmpty) return true;
                    final q = _salesSearchQuery.toLowerCase();
                    final inv = billNo(t);
                    return (t.customerName?.toLowerCase().contains(q) ?? false) ||
                        t.items.any((i) => i.productName.toLowerCase().contains(q)) ||
                        t.paymentMethod.toLowerCase().contains(q) ||
                        inv.toLowerCase().contains(q) ||
                        '#$inv'.toLowerCase().contains(q);
                  }).toList();
                  return filtered.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final t = entry.value;
                    final invoiceNo = '#${billNo(t)}';
                    final isReturnRow = t.paymentMethod.toLowerCase() == 'refund' ||
                        t.paymentMethod.toLowerCase().startsWith('exchange-') ||
                        (t.invoiceNumber ?? '').startsWith('R-');
                    final hasExchangeItems = t.items.any((i) => i.quantity > 0);
                    // Returns carry negative quantities; show how many pieces
                    // moved rather than a confusing net of -1 or 0.
                    final itemCount = isReturnRow
                        ? t.items.fold(0, (s, i) => s + i.quantity.abs())
                        : t.items.fold(0, (s, i) => s + i.quantity);
                    // A bill rung up without a customer is a walk-in, which
                    // reads better in the list than a bare dash.
                    final customer = (t.customerName?.isNotEmpty == true)
                        ? t.customerName!
                        : 'WALK IN';
                    final payLabel = isReturnRow
                        ? (hasExchangeItems ? 'Exchange' : 'Refund')
                        : payLabelFor(t.paymentMethod);
                    return Column(children: [
                      InkWell(
                        onTap: () => _showTransactionDetail(t),
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
                          child: Row(children: [
                            Expanded(flex: 3, child: Text(fmtDate(t.createdAt), style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted))),
                            Expanded(
                                flex: 3,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(invoiceNo,
                                        style: GoogleFonts.inter(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.primary)),
                                    const SizedBox(height: 3),
                                    Wrap(
                                      spacing: 4,
                                      runSpacing: 3,
                                      children: [
                                        for (final badge
                                            in _billBadges(txList, t))
                                          _badgeChip(badge.$1, badge.$2),
                                      ],
                                    ),
                                  ],
                                )),
                            Expanded(flex: 4, child: Text(customer, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.textDark), overflow: TextOverflow.ellipsis)),
                            Expanded(flex: 2, child: Text('$itemCount item${itemCount == 1 ? '' : 's'}', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted))),
                            Expanded(flex: 2, child: Text(payLabel, style: GoogleFonts.inter(fontSize: 12, color: AppColors.textDark))),
                            Builder(builder: (_) {
                              final cogs = t.items.fold<double>(
                                  0,
                                  (sum, i) =>
                                      sum +
                                      (buyingPrice[i.productId] ?? 0) *
                                          i.quantity);
                              final rowProfit = t.total - cogs;
                              return Expanded(
                                flex: 3,
                                child: Text(
                                    '${rowProfit < 0 ? '-' : ''}${_fmtComma(rowProfit.abs())}',
                                    textAlign: TextAlign.right,
                                    style: GoogleFonts.inter(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: rowProfit < 0
                                            ? const Color(0xFFE5484D)
                                            : AppColors.success)),
                              );
                            }),
                            Expanded(
                                flex: 3,
                                child: Text(
                                    _fmtComma(t.subtotal - t.discountAmount),
                                    textAlign: TextAlign.right,
                                    style: GoogleFonts.inter(
                                        fontSize: 12.5,
                                        color: AppColors.textDark))),
                            Expanded(flex: 3, child: Text(_fmtComma(t.total), textAlign: TextAlign.right, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textDark))),
                          ]),
                        ),
                      ),
                      const Divider(height: 1, color: AppColors.border),
                    ]);
                  });
                })(),
              ],
            ],
          ),
        ),
      ],
    );
  }

  void _showTransactionDetail(TransactionRecord t) {
    final payLabel = payLabelFor(t.paymentMethod);
    final dt = t.createdAt;
    final dateStr = '${dt.day.toString().padLeft(2,'0')} ${['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][dt.month-1]} ${dt.year}';
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final timeStr = '$h:${dt.minute.toString().padLeft(2,'0')} ${dt.hour < 12 ? 'AM' : 'PM'}';
    final invoiceNo = '#${billNo(t)}';

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Header ──────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(invoiceNo, style: GoogleFonts.manrope(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.textDark)),
                    const SizedBox(height: 4),
                    Text('$dateStr · $timeStr', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted)),
                  ])),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: const Color(0xFFEEF2FF), borderRadius: BorderRadius.circular(20)),
                    child: Text(payLabel, style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primary)),
                  ),
                ]),
              ),
              // ── Customer row ─────────────────────────────────────────────
              if (t.customerName?.isNotEmpty == true)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                  child: Row(children: [
                    Container(width: 32, height: 32, decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(8)),
                      child: const Icon(Icons.person_outline_rounded, size: 16, color: AppColors.textMuted)),
                    const SizedBox(width: 10),
                    Text(t.customerName!, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textDark)),
                    if (t.customerPhone?.isNotEmpty == true) ...[
                      const SizedBox(width: 8),
                      Text(t.customerPhone!, style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted)),
                    ],
                  ]),
                ),
              const SizedBox(height: 20),
              const Divider(height: 1, color: AppColors.border),
              // ── Items ────────────────────────────────────────────────────
              Flexible(
                child: SingleChildScrollView(
                  child: Column(children: [
                    // Column headers
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                      child: Row(children: [
                        Expanded(flex: 5, child: Text('Item', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textMuted))),
                        SizedBox(width: 40, child: Text('Qty', textAlign: TextAlign.center, style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textMuted))),
                        SizedBox(width: 100, child: Text('Price', textAlign: TextAlign.right, style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textMuted))),
                        SizedBox(width: 110, child: Text('Amount', textAlign: TextAlign.right, style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textMuted))),
                      ]),
                    ),
                    const Divider(height: 1, color: AppColors.border),
                    ...t.items.map((item) => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      child: Row(children: [
                        Expanded(flex: 5, child: Text(item.productName, maxLines: 2, overflow: TextOverflow.ellipsis, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.textDark))),
                        SizedBox(width: 40, child: Text('×${item.quantity}', textAlign: TextAlign.center, style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted))),
                        SizedBox(
                            width: 100,
                            child: Text(_fmtComma(item.price),
                                textAlign: TextAlign.right,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                    fontSize: 12, color: AppColors.textMuted))),
                        SizedBox(
                            width: 110,
                            child: Text(_fmtComma(item.total),
                                textAlign: TextAlign.right,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textDark))),
                      ]),
                    )),
                  ]),
                ),
              ),
              // ── Totals ───────────────────────────────────────────────────
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
                child: Column(children: [
                  _txDetailRow('Subtotal', '$_currencySymbol${t.subtotal.toStringAsFixed(2)}'),
                  if (t.discountAmount > 0) _txDetailRow('Discount', '-$_currencySymbol${t.discountAmount.toStringAsFixed(2)}', valueColor: Colors.green),
                  if (t.taxAmount > 0) _txDetailRow('Tax ($_taxLabel)', '$_currencySymbol${t.taxAmount.toStringAsFixed(2)}'),
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(child: Text('Total', style: GoogleFonts.manrope(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.textDark))),
                    Text('$_currencySymbol${t.total.toStringAsFixed(2)}', style: GoogleFonts.manrope(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.primary)),
                  ]),
                ]),
              ),
              // ── Actions ──────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                child: Row(children: [
                  IconButton(
                    onPressed: () async {
                      final confirm = await showDialog<bool>(
                        context: ctx,
                        builder: (c2) => AlertDialog(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          title: Text('Delete Transaction?', style: GoogleFonts.manrope(fontWeight: FontWeight.w700, fontSize: 16)),
                          content: Text('This will permanently remove this transaction.', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted)),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(c2, false), child: Text('Cancel', style: GoogleFonts.inter(color: AppColors.textMuted))),
                            ElevatedButton(
                              onPressed: () => Navigator.pop(c2, true),
                              style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                              child: Text('Delete', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ),
                      );
                      if (confirm == true && ctx.mounted) {
                        Navigator.pop(ctx);
                        await _deleteTransaction(t.id);
                      }
                    },
                    icon: const Icon(Icons.delete_outline_rounded, color: Colors.red, size: 22),
                    tooltip: 'Delete',
                    style: IconButton.styleFrom(padding: const EdgeInsets.all(10)),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 13), side: const BorderSide(color: AppColors.border), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                      child: Text('Close', style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.textMuted)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () { Navigator.pop(ctx); _printRecord(t); },
                      icon: const Icon(Icons.print_outlined, size: 15),
                      label: Text('Print', style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600)),
                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 13), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                    ),
                  ),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteTransaction(String id) async {
    await LocalDbService.deleteTransaction(id);
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId != null) {
        await Supabase.instance.client
            .from('transactions')
            .delete()
            .eq('id', id)
            .eq('user_id', userId);
      }
    } catch (_) {}
    _loadDashboardData();
  }

  // ── Customer detail popup ─────────────────────────────────────────────────

  void _showCustomerDetail(Customer c) async {
    final txs = await LocalDbService.getTransactionsByCustomer(c.name, c.phone);
    final creditBalance = c.phone?.isNotEmpty == true
        ? await LocalDbService.getCustomerCredit(c.phone!)
        : c.creditBalance;
    if (!mounted) return;
    final totalSpent = txs.fold<double>(0, (s, t) => s + t.total);

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Header ────────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 42, height: 42,
                    decoration: BoxDecoration(color: const Color(0xFFEEF2FF), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.person_rounded, size: 22, color: AppColors.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.name, style: GoogleFonts.manrope(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textDark)),
                    const SizedBox(height: 2),
                    Text(
                      c.phone?.isNotEmpty == true ? c.phone! : 'No phone',
                      style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted),
                    ),
                  ])),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(_fmtComma(totalSpent),
                        style: GoogleFonts.manrope(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.primary)),
                    const SizedBox(height: 2),
                    Text('lifetime spent', style: GoogleFonts.inter(fontSize: 11, color: AppColors.textMuted)),
                  ]),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Row(children: [
                  _custStatChip(Icons.receipt_long_outlined, '${txs.length} orders'),
                  const SizedBox(width: 8),
                  _custStatChip(Icons.calendar_today_outlined, 'Since ${_fmtDate(c.createdAt)}'),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: creditBalance > 0 ? const Color(0xFFFFF3E0) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.account_balance_wallet_outlined, size: 12,
                          color: creditBalance > 0 ? const Color(0xFFE65100) : AppColors.textMuted),
                      const SizedBox(width: 5),
                      Text('Due ${_fmtComma(creditBalance)}',
                          style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600,
                              color: creditBalance > 0 ? const Color(0xFFE65100) : AppColors.textMuted)),
                    ]),
                  ),
                ]),
              ),
              const Divider(height: 1, color: AppColors.border),
              // ── Transaction list ──────────────────────────────────────────
              if (txs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: Text('No transactions found', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted))),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: SingleChildScrollView(
                    child: Column(
                      children: txs.map((t) {
                        final dt = t.createdAt;
                        const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
                        final dateStr = '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
                        final timeStr = '${dt.hour.toString().padLeft(2,'0')}:${dt.minute.toString().padLeft(2,'0')}';
                        final payLabel = t.paymentMethod == 'cash' ? 'Cash'
                            : t.paymentMethod == 'card' ? 'Card'
                            : t.paymentMethod == 'upi'  ? 'UPI'
                            : t.paymentMethod.toUpperCase();
                        return Column(children: [
                          InkWell(
                            onTap: () => _showTransactionDetail(t),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                              child: Row(children: [
                                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('$dateStr · $timeStr',
                                      style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted)),
                                  const SizedBox(height: 3),
                                  Text(
                                    t.items.map((i) => i.productName).join(', '),
                                    style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textDark),
                                    maxLines: 1, overflow: TextOverflow.ellipsis,
                                  ),
                                ])),
                                const SizedBox(width: 12),
                                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                  Text(_fmtComma(t.total),
                                      style: GoogleFonts.manrope(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                                  const SizedBox(height: 2),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(color: const Color(0xFFEEF2FF), borderRadius: BorderRadius.circular(20)),
                                    child: Text(payLabel, style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.primary)),
                                  ),
                                ]),
                                const SizedBox(width: 6),
                                const Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.textMuted),
                              ]),
                            ),
                          ),
                          const Divider(height: 1, color: AppColors.border),
                        ]);
                      }).toList(),
                    ),
                  ),
                ),
              // ── Actions ───────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                child: Row(children: [
                  IconButton(
                    onPressed: () async {
                      final confirm = await showDialog<bool>(
                        context: ctx,
                        builder: (c2) => AlertDialog(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          title: Text('Delete Customer?', style: GoogleFonts.manrope(fontWeight: FontWeight.w700, fontSize: 16)),
                          content: Text('This will permanently remove ${c.name} and all their data.', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted)),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(c2, false), child: Text('Cancel', style: GoogleFonts.inter(color: AppColors.textMuted))),
                            ElevatedButton(
                              onPressed: () => Navigator.pop(c2, true),
                              style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                              child: Text('Delete', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ),
                      );
                      if (confirm == true && ctx.mounted) {
                        Navigator.pop(ctx);
                        await _deleteCustomer(c);
                      }
                    },
                    icon: const Icon(Icons.delete_outline_rounded, color: Colors.red, size: 22),
                    tooltip: 'Delete customer',
                    style: IconButton.styleFrom(padding: const EdgeInsets.all(10)),
                  ),
                  const Spacer(),
                  OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 13),
                        side: const BorderSide(color: AppColors.border),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                    child: Text('Close', style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.textMuted)),
                  ),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _custStatChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 12, color: AppColors.textMuted),
        const SizedBox(width: 5),
        Text(label, style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.textMuted)),
      ]),
    );
  }

  Future<void> _deleteCustomer(Customer c) async {
    await LocalDbService.deleteCustomer(c.id);
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId != null) {
        await Supabase.instance.client
            .from('customers')
            .delete()
            .eq('id', c.id)
            .eq('user_id', userId);
      }
    } catch (_) {}
    _loadReportCustomers();
  }

  // ── Dealers: add / detail / persistence ────────────────────────────────────

  /// Records stock bought in on Add Product as a permanent ledger line and adds
  /// it to that dealer's Total Purchased. Treated as paid in full, so the
  /// payable balance is left alone. No-op when the supplier isn't a saved
  /// dealer (e.g. a name typed before the dropdown existed) or nothing was
  /// actually bought in.
  Future<void> _recordProductPurchase(Product product,
      {String invoiceNo = '',
      bool inGstReport = true,
      double taxableValue = 0}) async {
    final name = product.supplier.trim();
    if (name.isEmpty || product.stock <= 0) return;
    final matches = _reportDealers
        .where((d) => d.name.toLowerCase() == name.toLowerCase())
        .toList();
    if (matches.isEmpty) return;
    final dealer = matches.first;
    final amount = product.buyingPrice * product.stock;
    final when = product.purchaseDate ?? DateTime.now();
    // Variants get a line each, sharing the product id. The history groups on
    // that id, so the purchase reads as one product that opens up into the
    // variants actually bought.
    final lines = product.variants.isEmpty
        ? [(product.name, product.stock)]
        : [
            for (final v in product.variants)
              if (v.stock > 0) ('${product.name} · ${v.name}', v.stock)
          ];
    for (final (label, qty) in lines) {
      await LocalDbService.insertDealerPurchase(DealerPurchase(
        id: const Uuid().v4(),
        dealerId: dealer.id,
        dealerName: dealer.name,
        productId: product.id,
        productName: label,
        qty: qty,
        unitCost: product.buyingPrice,
        amount: product.buyingPrice * qty,
        source: 'product',
        invoiceNo: invoiceNo,
        taxPercent: product.taxPercent,
        inGstReport: inGstReport,
        // One line per variant, so the product's share is split again by qty.
        taxableValue: product.stock > 0
            ? taxableValue * (qty / product.stock)
            : taxableValue,
        purchaseDate: when,
        createdAt: DateTime.now(),
      ));
    }
    // paidNow == amount, so balance_payable moves by zero.
    await LocalDbService.recordDealerPurchase(dealer.id, amount, amount);
    await _loadReportDealers();
  }

  Future<void> _saveDealerAndSync(Dealer d) async {
    await LocalDbService.saveDealer(d);
    ConnectivityService.instance.syncNow();
    await _loadReportDealers();
  }

  Future<void> _deleteDealer(Dealer d) async {
    await LocalDbService.deleteDealer(d.id);
    // Drop the dealer's ledger too, or its history outlives it and keeps syncing.
    await LocalDbService.deleteDealerPurchasesFor(d.id);
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId != null) {
        await Supabase.instance.client
            .from('dealers')
            .delete()
            .eq('id', d.id)
            .eq('user_id', userId);
        await Supabase.instance.client
            .from('dealer_purchases')
            .delete()
            .eq('dealer_id', d.id)
            .eq('user_id', userId);
      }
    } catch (_) {}
    await _loadReportDealers();
  }

  Widget _dealerDialogField(String label, TextEditingController ctrl,
      {String hint = '', TextInputType? keyboard}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: GoogleFonts.inter(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.textMuted, letterSpacing: 0.5)),
      const SizedBox(height: 6),
      TextField(
        controller: ctrl,
        keyboardType: keyboard,
        inputFormatters: keyboard == const TextInputType.numberWithOptions(decimal: true)
            ? [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))]
            : null,
        style: GoogleFonts.inter(fontSize: 13, color: AppColors.textDark),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted),
          filled: true,
          fillColor: AppColors.surface,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: AppColors.border)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: AppColors.border)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: AppColors.primary, width: 1.5)),
        ),
      ),
    ]);
  }

  void _showAddDealerDialog() {
    final nameCtrl = TextEditingController();
    final companyCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final openingCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: SizedBox(
          width: 420,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  width: 34, height: 34,
                  decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(9)),
                  child: Icon(Icons.local_shipping_outlined, size: 18, color: AppColors.primary),
                ),
                const SizedBox(width: 12),
                Text('Add Dealer', style: GoogleFonts.manrope(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textDark)),
                const Spacer(),
                GestureDetector(
                  onTap: () => Navigator.pop(ctx),
                  child: const Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
                ),
              ]),
              const SizedBox(height: 20),
              _dealerDialogField('DEALER NAME', nameCtrl, hint: 'e.g. Metro Gadgetz'),
              const SizedBox(height: 14),
              _dealerDialogField('COMPANY (optional)', companyCtrl, hint: 'Distributor / firm name'),
              const SizedBox(height: 14),
              _dealerDialogField('PHONE (optional)', phoneCtrl, hint: 'Contact number', keyboard: TextInputType.phone),
              const SizedBox(height: 14),
              _dealerDialogField('OPENING BALANCE PAYABLE (optional)', openingCtrl,
                  hint: 'Amount you already owe', keyboard: const TextInputType.numberWithOptions(decimal: true)),
              const SizedBox(height: 22),
              Row(children: [
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text('Cancel', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textMuted)),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () async {
                    final name = nameCtrl.text.trim();
                    if (name.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Enter a dealer name', style: GoogleFonts.inter(color: Colors.white)), backgroundColor: AppColors.error, behavior: SnackBarBehavior.floating),
                      );
                      return;
                    }
                    final opening = double.tryParse(openingCtrl.text) ?? 0;
                    Navigator.pop(ctx);
                    await _saveDealerAndSync(Dealer(
                      id: const Uuid().v4(),
                      name: name,
                      company: companyCtrl.text.trim(),
                      phone: phoneCtrl.text.trim(),
                      balancePayable: opening,
                      createdAt: DateTime.now(),
                    ));
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  ),
                  child: Text('Add Dealer', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700)),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  void _showDealerDetail(Dealer d) {
    // Held outside the builder so expanding a row doesn't re-query the ledger.
    final historyFuture = LocalDbService.getDealerPurchases(d.id);
    final expanded = <String>{};
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: SizedBox(
          width: 480,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  width: 44, height: 44,
                  decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                  alignment: Alignment.center,
                  child: Text(d.name.isNotEmpty ? d.name[0].toUpperCase() : '?',
                      style: GoogleFonts.manrope(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.primary)),
                ),
                const SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.name, style: GoogleFonts.manrope(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textDark)),
                  if (d.company?.isNotEmpty == true || d.phone?.isNotEmpty == true)
                    Text([d.company, d.phone].where((e) => e?.isNotEmpty == true).join(' · '),
                        style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted)),
                ])),
                GestureDetector(
                  onTap: () => Navigator.pop(ctx),
                  child: const Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
                ),
              ]),
              const SizedBox(height: 20),
              FutureBuilder<List<DealerPurchase>>(
                future: historyFuture,
                builder: (_, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const SizedBox(height: 120, child: Center(
                      child: SizedBox(width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2)),
                    ));
                  }
                  final items = snap.data ?? const <DealerPurchase>[];
                  final totalUnits = items.fold<int>(0, (s, p) => s + p.qty);
                  // One entry per product, holding its variant lines. Rows
                  // without a product id (older manual entries) stand alone.
                  final groups = <String, List<DealerPurchase>>{};
                  for (final p in items) {
                    groups.putIfAbsent(
                        p.productId.isEmpty ? p.id : p.productId, () => []).add(p);
                  }
                  final keys = groups.keys.toList();
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: _dealerStatBox('Total Purchased',
                          _fmtComma(d.totalPurchased), AppColors.textDark, AppColors.surface)),
                      const SizedBox(width: 12),
                      Expanded(child: _dealerStatBox('Total Stock',
                          '$totalUnits', AppColors.textDark, AppColors.surface)),
                    ]),
                    const SizedBox(height: 20),
                    Text('PURCHASE HISTORY', style: GoogleFonts.inter(
                        fontSize: 10, fontWeight: FontWeight.w600,
                        color: AppColors.textMuted, letterSpacing: 1)),
                    const SizedBox(height: 8),
                    if (items.isNotEmpty) ...[
                      Row(children: [
                        Expanded(child: Text('ITEM', style: _dealerColHead())),
                        SizedBox(width: 52, child: Text('QTY',
                            textAlign: TextAlign.center, style: _dealerColHead())),
                        SizedBox(width: 92, child: Text('TOTAL',
                            textAlign: TextAlign.right, style: _dealerColHead())),
                      ]),
                      const SizedBox(height: 4),
                      const Divider(height: 1, color: AppColors.border),
                    ],
                    if (items.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text('No purchases recorded yet',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted)),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 300),
                        child: ListView.separated(
                          shrinkWrap: true,
                          // Keep the scrollbar off the TOTAL column.
                          padding: const EdgeInsets.only(right: 12),
                          itemCount: keys.length,
                          separatorBuilder: (_, _) =>
                              const Divider(height: 1, color: AppColors.border),
                          itemBuilder: (_, i) {
                            final rows = groups[keys[i]]!;
                            final first = rows.first;
                            final qty = rows.fold<int>(0, (s, p) => s + p.qty);
                            final amt = rows.fold<double>(0, (s, p) => s + p.amount);
                            // The shared base name; variant suffixes differ.
                            final title = rows.length > 1
                                ? first.productName.split(' · ').first
                                : (first.productName.isEmpty ? 'Purchase' : first.productName);
                            final open = expanded.contains(keys[i]);
                            // Purchases recorded before variant lines existed
                            // still open: fall back to the product's variants
                            // as they stand in inventory.
                            final prod = _products
                                .where((p) => p.id == first.productId)
                                .toList();
                            final invVariants = rows.length > 1 || prod.isEmpty
                                ? const <ProductVariant>[]
                                : prod.first.variants;
                            final sub = [
                              _fmtDate(first.purchaseDate),
                              '${_fmtComma(first.unitCost)} each',
                              if (rows.length > 1) '${rows.length} variants',
                              if (first.source == 'manual') 'manual entry',
                            ].join(' · ');
                            return Column(children: [
                              InkWell(
                                onTap: () => setLocal(() => open
                                    ? expanded.remove(keys[i])
                                    : expanded.add(keys[i])),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 9),
                                  child: Row(children: [
                                    SizedBox(
                                      width: 16,
                                      child: Icon(
                                          open
                                              ? Icons.keyboard_arrow_down_rounded
                                              : Icons.keyboard_arrow_right_rounded,
                                          size: 16, color: AppColors.textMuted),
                                    ),
                                    Expanded(child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.inter(fontSize: 12.5,
                                                fontWeight: FontWeight.w600, color: AppColors.textDark)),
                                        const SizedBox(height: 2),
                                        Text(sub, style: GoogleFonts.inter(
                                            fontSize: 10.5, color: AppColors.textMuted)),
                                      ],
                                    )),
                                    SizedBox(width: 52, child: Text('$qty',
                                        textAlign: TextAlign.center,
                                        style: GoogleFonts.inter(fontSize: 12.5,
                                            fontWeight: FontWeight.w600, color: AppColors.textDark))),
                                    SizedBox(width: 92, child: Text(_fmtComma(amt),
                                        textAlign: TextAlign.right,
                                        style: GoogleFonts.manrope(fontSize: 13,
                                            fontWeight: FontWeight.w700, color: AppColors.textDark))),
                                  ]),
                                ),
                              ),
                              if (open)
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(left: 16, bottom: 10),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      _dealerDetailLine('Purchased on', _fmtDate(first.purchaseDate)),
                                      _dealerDetailLine('Unit cost', _fmtComma(first.unitCost)),
                                      _dealerDetailLine('Quantity', '$qty'),
                                      _dealerDetailLine('Total', _fmtComma(amt)),
                                      // The variants actually bought, when the
                                      // purchase recorded them line by line.
                                      if (rows.length > 1) ...[
                                        const SizedBox(height: 8),
                                        Text('VARIANTS PURCHASED', style: _dealerColHead()),
                                        const SizedBox(height: 4),
                                        for (final v in rows)
                                          Padding(
                                            padding: const EdgeInsets.only(top: 6),
                                            child: Row(children: [
                                              Expanded(child: Text(
                                                  v.productName.contains(' · ')
                                                      ? v.productName.split(' · ').last
                                                      : v.productName,
                                                  maxLines: 1, overflow: TextOverflow.ellipsis,
                                                  style: GoogleFonts.inter(fontSize: 11.5,
                                                      fontWeight: FontWeight.w500, color: AppColors.textDark))),
                                              SizedBox(width: 52, child: Text('${v.qty}',
                                                  textAlign: TextAlign.center,
                                                  style: GoogleFonts.inter(fontSize: 11.5, color: AppColors.textDark))),
                                              SizedBox(width: 80, child: Text(_fmtComma(v.amount),
                                                  textAlign: TextAlign.right,
                                                  style: GoogleFonts.inter(fontSize: 11.5,
                                                      fontWeight: FontWeight.w600, color: AppColors.textDark))),
                                            ]),
                                          ),
                                      ] else if (invVariants.isNotEmpty) ...[
                                        const SizedBox(height: 10),
                                        Text('VARIANTS', style: _dealerColHead()),
                                        const SizedBox(height: 6),
                                        // No per-variant figures were saved for
                                        // this purchase, so show the names only
                                        // rather than zeros that look like data.
                                        Wrap(spacing: 6, runSpacing: 6, children: [
                                          for (final v in invVariants)
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                  horizontal: 8, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                borderRadius: BorderRadius.circular(6),
                                                border: Border.all(color: AppColors.border),
                                              ),
                                              child: Text(
                                                  v.price > 0
                                                      ? '${v.name} · ${_fmtComma(v.price)}'
                                                      : v.name,
                                                  style: GoogleFonts.inter(fontSize: 10.5,
                                                      fontWeight: FontWeight.w500,
                                                      color: AppColors.textDark)),
                                            ),
                                        ]),
                                        const SizedBox(height: 6),
                                        Text('Not itemised on this purchase.',
                                            style: GoogleFonts.inter(fontSize: 9.5,
                                                color: AppColors.textMuted)),
                                      ],
                                    ],
                                  ),
                                ),
                            ]);
                          },
                        ),
                      ),
                  ]);
                },
              ),
              const SizedBox(height: 14),
              Center(child: TextButton.icon(
                onPressed: () async {
                  Navigator.pop(ctx);
                  await _deleteDealer(d);
                },
                icon: const Icon(Icons.delete_outline_rounded, size: 15, color: Color(0xFFFF3B30)),
                label: Text('Delete Dealer', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFFFF3B30))),
              )),
            ]),
          ),
        ),
      )),
    );
  }

  Widget _dealerDetailLine(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(label, style: GoogleFonts.inter(fontSize: 11, color: AppColors.textMuted)),
      Text(value, style: GoogleFonts.inter(
          fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.textDark)),
    ]),
  );

  TextStyle _dealerColHead() => GoogleFonts.inter(
      fontSize: 9, fontWeight: FontWeight.w700,
      color: AppColors.textMuted, letterSpacing: 0.8);

  Widget _dealerStatBox(String label, String value, Color valueColor, Color bg) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: GoogleFonts.inter(fontSize: 11, color: AppColors.textMuted)),
      const SizedBox(height: 4),
      Text(value, style: GoogleFonts.manrope(fontSize: 18, fontWeight: FontWeight.w800, color: valueColor, letterSpacing: -0.5)),
    ]),
  );

  void _showDealerPurchaseDialog(Dealer d) {
    final amountCtrl = TextEditingController();
    final paidCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: SizedBox(
          width: 380,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Record Purchase', style: GoogleFonts.manrope(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textDark)),
              const SizedBox(height: 4),
              Text('from ${d.name}', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted)),
              const SizedBox(height: 20),
              _dealerDialogField('PURCHASE AMOUNT', amountCtrl, hint: '0.00', keyboard: const TextInputType.numberWithOptions(decimal: true)),
              const SizedBox(height: 14),
              _dealerDialogField('PAID NOW (optional)', paidCtrl, hint: '0.00 — leave blank if fully on credit', keyboard: const TextInputType.numberWithOptions(decimal: true)),
              const SizedBox(height: 22),
              Row(children: [
                const Spacer(),
                TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancel', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textMuted))),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () async {
                    final amount = double.tryParse(amountCtrl.text) ?? 0;
                    if (amount <= 0) return;
                    final paid = (double.tryParse(paidCtrl.text) ?? 0).clamp(0, amount).toDouble();
                    Navigator.pop(ctx);
                    await LocalDbService.recordDealerPurchase(d.id, amount, paid);
                    // Manual entries share the same ledger as Add Product ones
                    // so the dealer's history is one continuous timeline.
                    await LocalDbService.insertDealerPurchase(DealerPurchase(
                      id: const Uuid().v4(),
                      dealerId: d.id,
                      dealerName: d.name,
                      amount: amount,
                      source: 'manual',
                      purchaseDate: DateTime.now(),
                      createdAt: DateTime.now(),
                    ));
                    ConnectivityService.instance.syncNow();
                    await _loadReportDealers();
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)), padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
                  child: Text('Save', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700)),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  void _showDealerPaymentDialog(Dealer d) {
    final amountCtrl = TextEditingController(text: d.balancePayable.toStringAsFixed(2));
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: SizedBox(
          width: 380,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Pay Dealer', style: GoogleFonts.manrope(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textDark)),
              const SizedBox(height: 4),
              Text('${d.name} · you owe ${_fmtComma(d.balancePayable)}', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted)),
              const SizedBox(height: 20),
              _dealerDialogField('PAYMENT AMOUNT', amountCtrl, hint: '0.00', keyboard: const TextInputType.numberWithOptions(decimal: true)),
              const SizedBox(height: 22),
              Row(children: [
                const Spacer(),
                TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancel', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textMuted))),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () async {
                    final amount = double.tryParse(amountCtrl.text) ?? 0;
                    if (amount <= 0) return;
                    Navigator.pop(ctx);
                    await LocalDbService.recordDealerPayment(d.id, amount);
                    ConnectivityService.instance.syncNow();
                    await _loadReportDealers();
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF34C759), foregroundColor: Colors.white, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)), padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
                  child: Text('Confirm Payment', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700)),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  // ── Owner / Staff access ──────────────────────────────────────────────────

  void _lockOwnerMode() {
    setState(() {
      _isOwnerMode = false;
      if (_selectedTab == 0 || _selectedTab == 3 || _selectedTab == 4) _selectedTab = 1;
    });
  }

  void _showOwnerPasscodeDialog() {
    if (_ownerPasscode.isEmpty) {
      _showSetPasscodeDialog(isFirstTime: true);
      return;
    }
    final enteredDigits = ValueNotifier<String>('');
    final keyboardFocus = FocusNode();
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => ValueListenableBuilder<String>(
        valueListenable: enteredDigits,
        builder: (ctx, entered, _) {
          if (entered.length == 4) {
            Future.microtask(() {
              if (entered == _ownerPasscode) {
                Navigator.pop(ctx);
                setState(() => _isOwnerMode = true);
              } else {
                enteredDigits.value = '';
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Incorrect passcode'), duration: Duration(seconds: 1)),
                );
              }
            });
          }
          return _buildPasscodeDialog('Owner Access', 'Enter 4-digit passcode', enteredDigits, ctx, keyboardFocus);
        },
      ),
    ).then((_) => keyboardFocus.dispose());
  }

  void _showSetPasscodeDialog({bool isFirstTime = false, VoidCallback? onSet}) {
    final firstDigits  = ValueNotifier<String>('');
    final secondDigits = ValueNotifier<String>('');
    final keyboardFocus = FocusNode();
    bool confirming = false;
    showDialog(
      context: context,
      barrierDismissible: !isFirstTime,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final current = confirming ? secondDigits : firstDigits;
          return ValueListenableBuilder<String>(
            valueListenable: current,
            builder: (ctx, entered, _) {
              if (entered.length == 4 && !confirming) {
                Future.microtask(() => setDialogState(() => confirming = true));
              }
              if (entered.length == 4 && confirming) {
                Future.microtask(() {
                  if (firstDigits.value == secondDigits.value) {
                    _saveNewPasscode(firstDigits.value);
                    Navigator.pop(ctx);
                    if (onSet != null) {
                      onSet();
                    } else if (isFirstTime) {
                      setState(() => _isOwnerMode = true);
                    }
                  } else {
                    secondDigits.value = '';
                    firstDigits.value  = '';
                    setDialogState(() => confirming = false);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Passcodes did not match, try again'), duration: Duration(seconds: 2)),
                    );
                  }
                });
              }
              return _buildPasscodeDialog(
                confirming ? 'Confirm Passcode' : 'Set Owner Passcode',
                confirming ? 'Re-enter the same 4 digits' : 'Choose a 4-digit owner passcode',
                current, ctx, keyboardFocus,
              );
            },
          );
        },
      ),
    ).then((_) => keyboardFocus.dispose());
  }

  Future<void> _saveNewPasscode(String code) async {
    setState(() => _ownerPasscode = code);
    await LocalDbService.saveSettings({'owner_passcode': code});
    ConnectivityService.instance.syncNow();
  }

  Widget _buildPasscodeDialog(String title, String subtitle, ValueNotifier<String> digits, BuildContext ctx, FocusNode keyboardFocus) {
    // Focus (not KeyboardListener): KeyboardListener only *observes* keys and
    // never marks them handled, so macOS treated every passcode keystroke as
    // unhandled input and played the system alert beep.
    return Focus(
      focusNode: keyboardFocus,
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.handled;
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.backspace || key == LogicalKeyboardKey.delete) {
          if (digits.value.isNotEmpty) {
            digits.value = digits.value.substring(0, digits.value.length - 1);
          }
        } else if (key == LogicalKeyboardKey.escape) {
          Navigator.pop(ctx);
        } else {
          final ch = event.character;
          if (ch != null && ch.length == 1 && '0123456789'.contains(ch) && digits.value.length < 4) {
            digits.value = digits.value + ch;
          }
        }
        return KeyEventResult.handled;
      },
      child: Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: Colors.white,
      child: SizedBox(
        width: 320,
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56, height: 56,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.lock_outline_rounded, color: AppColors.primary, size: 28),
              ),
              const SizedBox(height: 16),
              Text(title, style: GoogleFonts.manrope(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textDark)),
              const SizedBox(height: 6),
              Text(subtitle, style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted), textAlign: TextAlign.center),
              const SizedBox(height: 28),
              // 4 dot indicators
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(4, (i) {
                  final filled = i < digits.value.length;
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    width: 14, height: 14,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: filled ? AppColors.primary : Colors.transparent,
                      border: Border.all(color: filled ? AppColors.primary : const Color(0xFFCCCCCC), width: 2),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.keyboard_outlined, size: 15, color: AppColors.textMuted),
                  const SizedBox(width: 6),
                  Text('Type your passcode',
                      style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted)),
                ],
              ),
              const SizedBox(height: 20),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('Cancel', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted)),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _txDetailRow(String label, String value, {Color? valueColor}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(children: [
      Expanded(child: Text(label, style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted))),
      Text(value, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500, color: valueColor ?? AppColors.textDark)),
    ]),
  );

  // ── Customers sub-view ─────────────────────────────────────────────────────

  Widget _buildCustomersReport() {
    final total = _reportCustomers.length;
    final withPhone = _reportCustomers.where((c) => c.phone != null && c.phone!.isNotEmpty).length;
    final now = DateTime.now();
    final newThisMonth = _reportCustomers.where((c) =>
        c.createdAt.year == now.year && c.createdAt.month == now.month).length;
    final totalCredit = _reportCustomers.fold<double>(0, (s, c) => s + c.creditBalance);

    return Column(
      children: [
        Row(children: [
          _reportSummaryCard('Total Customers',  '$total',        Icons.people_alt_outlined,     AppColors.accentBlue),
          const SizedBox(width: 16),
          _reportSummaryCard('With Phone',       '$withPhone',    Icons.phone_outlined,          AppColors.accent),
          const SizedBox(width: 16),
          _reportSummaryCard('New This Month',   '$newThisMonth', Icons.person_add_alt_1_outlined, const Color(0xFF8B5CF6)),
          if (totalCredit > 0) ...[
            const SizedBox(width: 16),
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _showCreditOnly = !_showCreditOnly),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _showCreditOnly ? const Color(0xFFE65100) : AppColors.border, width: _showCreditOnly ? 2 : 1),
                  ),
                  child: Row(children: [
                    Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(color: const Color(0xFFE65100).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.account_balance_wallet_outlined, size: 20, color: Color(0xFFE65100)),
                    ),
                    const SizedBox(width: 14),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_fmtComma(totalCredit), style: GoogleFonts.manrope(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textDark, letterSpacing: -0.5)),
                      Text('Total Credit Due', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w400, color: AppColors.textMuted)),
                    ]),
                  ]),
                ),
              ),
            ),
          ],
        ]),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('All Customers', style: GoogleFonts.manrope(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                  Text(_showCreditOnly ? 'Showing credit due customers' : '${_reportCustomers.length} records',
                      style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w300,
                          color: _showCreditOnly ? const Color(0xFFE65100) : AppColors.textMuted)),
                  if (_showCreditOnly) ...[
                    const SizedBox(width: 6),
                    GestureDetector(
                      onTap: () => setState(() => _showCreditOnly = false),
                      child: const Icon(Icons.close_rounded, size: 14, color: Color(0xFFE65100)),
                    ),
                  ],
                ])),
                const SizedBox(width: 16),
                SizedBox(
                  width: 240,
                  height: 36,
                  child: Container(
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.border)),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                      const SizedBox(width: 10),
                      const Icon(Icons.search_rounded, size: 15, color: AppColors.textMuted),
                      const SizedBox(width: 7),
                      Expanded(
                        child: TextField(
                          onChanged: (v) => setState(() => _customerSearchQuery = v),
                          style: GoogleFonts.inter(fontSize: 12, color: AppColors.textDark),
                          decoration: InputDecoration(
                            hintText: 'Search name or phone...',
                            hintStyle: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted),
                            border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      if (_customerSearchQuery.isNotEmpty)
                        GestureDetector(
                          onTap: () => setState(() => _customerSearchQuery = ''),
                          child: const Padding(
                            padding: EdgeInsets.only(right: 8),
                            child: Icon(Icons.close_rounded, size: 13, color: AppColors.textMuted),
                          ),
                        )
                      else
                        const SizedBox(width: 8),
                    ]),
                  ),
                ),
                const SizedBox(width: 8),
                _printIconBtn(() => _printCustomersTable(_reportCustomers)),
              ]),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                child: Row(children: [
                  Expanded(flex: 1, child: _dashColHeader('#')),
                  Expanded(flex: 4, child: _dashColHeader('NAME')),
                  Expanded(flex: 3, child: _dashColHeader('PHONE')),
                  Expanded(flex: 3, child: _dashColHeader('CREDIT DUE')),
                  Expanded(flex: 3, child: _dashColHeader('ADDED ON', right: true)),
                ]),
              ),
              const Divider(height: 1, color: AppColors.border),
              if (_reportCustomers.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                    child: Text('No customers yet', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted)),
                  ),
                )
              else
                ...(() {
                  var filtered = _showCreditOnly
                      ? _reportCustomers.where((c) => c.creditBalance > 0).toList()
                      : _reportCustomers;
                  if (_customerSearchQuery.isNotEmpty) {
                    final q = _customerSearchQuery.toLowerCase();
                    filtered = filtered.where((c) =>
                        c.name.toLowerCase().contains(q) ||
                        (c.phone?.toLowerCase().contains(q) ?? false)).toList();
                  }
                  if (filtered.isEmpty) return [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Center(child: Text('No results for "$_customerSearchQuery"', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted))),
                    )
                  ];
                  return filtered.asMap().entries.map((entry) {
                  final i = entry.key;
                  final c = entry.value;
                  return Column(children: [
                    InkWell(
                      onTap: () => _showCustomerDetail(c),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
                        child: Row(children: [
                          Expanded(flex: 1, child: Text('${i + 1}', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted))),
                          Expanded(flex: 4, child: Text(c.name, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textDark))),
                          Expanded(flex: 3, child: Text(
                            c.phone?.isNotEmpty == true ? c.phone! : '—',
                            style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted),
                          )),
                          Expanded(flex: 3, child: c.creditBalance > 0
                            ? Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFF3E0),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(_fmtComma(c.creditBalance),
                                    style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFFE65100))),
                              )
                            : Text('—', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted))),
                          Expanded(flex: 3, child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                            Text(
                              _fmtDate(c.createdAt),
                              textAlign: TextAlign.right,
                              style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted),
                            ),
                            const SizedBox(width: 6),
                            const Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.textMuted),
                          ])),
                        ]),
                      ),
                    ),
                    const Divider(height: 1, color: AppColors.border),
                  ]);
                }).toList();
                })(),
            ],
          ),
        ),
      ],
    );
  }

  // ── Dealers sub-view (suppliers) ────────────────────────────────────────────

  Widget _buildDealersReport() {
    final total = _reportDealers.length;
    final totalPurchased = _reportDealers.fold<double>(0, (s, d) => s + d.totalPurchased);
    final totalPayable = _reportDealers.fold<double>(0, (s, d) => s + d.balancePayable);

    return Column(
      children: [
        Row(children: [
          _reportSummaryCard('Total Dealers',    '$total',                  Icons.local_shipping_outlined, AppColors.accentBlue),
          const SizedBox(width: 16),
          _reportSummaryCard('Total Purchased',  _fmtComma(totalPurchased), Icons.shopping_bag_outlined,   AppColors.accent),
          if (totalPayable > 0) ...[
            const SizedBox(width: 16),
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _showPayableOnly = !_showPayableOnly),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _showPayableOnly ? const Color(0xFFE65100) : AppColors.border, width: _showPayableOnly ? 2 : 1),
                  ),
                  child: Row(children: [
                    Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(color: const Color(0xFFE65100).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.account_balance_wallet_outlined, size: 20, color: Color(0xFFE65100)),
                    ),
                    const SizedBox(width: 14),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_fmtComma(totalPayable), style: GoogleFonts.manrope(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textDark, letterSpacing: -0.5)),
                      Text('You Owe (Payable)', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w400, color: AppColors.textMuted)),
                    ]),
                  ]),
                ),
              ),
            ),
          ] else
            const Expanded(child: SizedBox()),
        ]),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('All Dealers', style: GoogleFonts.manrope(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                  Row(children: [
                    Text(_showPayableOnly ? 'Showing dealers you owe' : '${_reportDealers.length} records',
                        style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w300,
                            color: _showPayableOnly ? const Color(0xFFE65100) : AppColors.textMuted)),
                    if (_showPayableOnly) ...[
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: () => setState(() => _showPayableOnly = false),
                        child: const Icon(Icons.close_rounded, size: 14, color: Color(0xFFE65100)),
                      ),
                    ],
                  ]),
                ])),
                const SizedBox(width: 16),
                SizedBox(
                  width: 240,
                  height: 36,
                  child: Container(
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.border)),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                      const SizedBox(width: 10),
                      const Icon(Icons.search_rounded, size: 15, color: AppColors.textMuted),
                      const SizedBox(width: 7),
                      Expanded(
                        child: TextField(
                          onChanged: (v) => setState(() => _dealerSearchQuery = v),
                          style: GoogleFonts.inter(fontSize: 12, color: AppColors.textDark),
                          decoration: InputDecoration(
                            hintText: 'Search name or company...',
                            hintStyle: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted),
                            border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      if (_dealerSearchQuery.isNotEmpty)
                        GestureDetector(
                          onTap: () => setState(() => _dealerSearchQuery = ''),
                          child: const Padding(
                            padding: EdgeInsets.only(right: 8),
                            child: Icon(Icons.close_rounded, size: 13, color: AppColors.textMuted),
                          ),
                        )
                      else
                        const SizedBox(width: 8),
                    ]),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _showAddDealerDialog,
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(10)),
                    child: Row(children: [
                      const Icon(Icons.add_rounded, size: 16, color: Colors.white),
                      const SizedBox(width: 5),
                      Text('Add Dealer', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)),
                    ]),
                  ),
                ),
              ]),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                child: Row(children: [
                  Expanded(flex: 1, child: _dashColHeader('#')),
                  Expanded(flex: 4, child: _dashColHeader('DEALER')),
                  Expanded(flex: 3, child: _dashColHeader('PURCHASED')),
                  Expanded(flex: 3, child: _dashColHeader('YOU OWE')),
                  Expanded(flex: 2, child: _dashColHeader('', right: true)),
                ]),
              ),
              const Divider(height: 1, color: AppColors.border),
              if (_reportDealers.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                    child: Column(children: [
                      Text('No dealers yet', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted)),
                      const SizedBox(height: 6),
                      Text('Add suppliers you buy stock from', style: GoogleFonts.inter(fontSize: 11, color: AppColors.textMuted)),
                    ]),
                  ),
                )
              else
                ...(() {
                  var filtered = _showPayableOnly
                      ? _reportDealers.where((d) => d.balancePayable > 0).toList()
                      : _reportDealers;
                  if (_dealerSearchQuery.isNotEmpty) {
                    final q = _dealerSearchQuery.toLowerCase();
                    filtered = filtered.where((d) =>
                        d.name.toLowerCase().contains(q) ||
                        (d.company?.toLowerCase().contains(q) ?? false) ||
                        (d.phone?.toLowerCase().contains(q) ?? false)).toList();
                  }
                  if (filtered.isEmpty) return [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Center(child: Text('No results for "$_dealerSearchQuery"', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted))),
                    )
                  ];
                  return filtered.asMap().entries.map((entry) {
                    final i = entry.key;
                    final d = entry.value;
                    return Column(children: [
                      InkWell(
                        onTap: () => _showDealerDetail(d),
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
                          child: Row(children: [
                            Expanded(flex: 1, child: Text('${i + 1}', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted))),
                            Expanded(flex: 4, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(d.name, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textDark)),
                              if (d.company?.isNotEmpty == true)
                                Text(d.company!, style: GoogleFonts.inter(fontSize: 11, color: AppColors.textMuted)),
                            ])),
                            Expanded(flex: 3, child: Text(_fmtComma(d.totalPurchased), style: GoogleFonts.inter(fontSize: 12, color: AppColors.textDark))),
                            Expanded(flex: 3, child: d.balancePayable > 0
                              ? Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: const Color(0xFFFFF3E0), borderRadius: BorderRadius.circular(20)),
                                  child: Text(_fmtComma(d.balancePayable),
                                      style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFFE65100))),
                                )
                              : Text('—', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted))),
                            Expanded(flex: 2, child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                              const Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.textMuted),
                            ])),
                          ]),
                        ),
                      ),
                      const Divider(height: 1, color: AppColors.border),
                    ]);
                  }).toList();
                })(),
            ],
          ),
        ),
      ],
    );
  }

  // ── Inventory sub-view ─────────────────────────────────────────────────────

  Widget _buildInventoryReport() {
    final totalProducts = _products.length;
    final totalStock = _products.fold<int>(0, (sum, p) => sum + p.stock);
    final totalValue = _products.fold<double>(0, (sum, p) => sum + p.price * p.stock);
    final lowStock = _products.where((p) => p.stock > 0 && p.stock <= 5).length;
    final outOfStock = _products.where((p) => p.stock == 0).length;

    return Column(
      children: [
        Row(children: [
          _reportSummaryCard('Total Products',  '$totalProducts',                     Icons.inventory_2_outlined,    AppColors.accentBlue),
          const SizedBox(width: 16),
          _reportSummaryCard('Total Stock',     '$totalStock units',                  Icons.layers_outlined,         AppColors.accent),
          const SizedBox(width: 16),
          _reportSummaryCard('Stock Value',     '$_currencySymbol${totalValue.toStringAsFixed(2)}', Icons.attach_money_rounded, const Color(0xFF059669), currencyIcon: _currencySymbol),
          const SizedBox(width: 16),
          _reportSummaryCard('Low / Out',       '$lowStock / $outOfStock',            Icons.warning_amber_rounded,   const Color(0xFFF59E0B)),
        ]),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Product Inventory', style: GoogleFonts.manrope(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textDark)),
                  Text('${_products.length} items', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w300, color: AppColors.textMuted)),
                ])),
                _printIconBtn(() => _printInventoryTable(_products)),
              ]),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                child: Row(children: [
                  Expanded(flex: 1, child: _dashColHeader('#')),
                  Expanded(flex: 4, child: _dashColHeader('PRODUCT')),
                  Expanded(flex: 2, child: _dashColHeader('CATEGORY')),
                  Expanded(flex: 2, child: _dashColHeader('SKU')),
                  Expanded(flex: 2, child: _dashColHeader('PRICE')),
                  Expanded(flex: 1, child: _dashColHeader('STOCK')),
                  Expanded(flex: 2, child: _dashColHeader('VALUE', right: true)),
                ]),
              ),
              const Divider(height: 1, color: AppColors.border),
              if (_products.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                    child: Text('No products yet', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted)),
                  ),
                )
              else
                ..._products.asMap().entries.map((entry) {
                  final i = entry.key;
                  final p = entry.value;
                  final stockColor = p.stock == 0
                      ? AppColors.error
                      : p.stock <= 5
                          ? const Color(0xFFF59E0B)
                          : AppColors.accent;
                  return Column(children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
                      child: Row(children: [
                        Expanded(flex: 1, child: Text('${i + 1}', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textMuted))),
                        Expanded(flex: 4, child: Row(children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: SizedBox(
                              width: 22, height: 22,
                              child: p.emoji.startsWith('/')
                                  ? Image.file(File(p.emoji), fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => _SmallInitialsBox(name: p.name))
                                  : _SmallInitialsBox(name: p.name),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(child: Text(p.name, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textDark), overflow: TextOverflow.ellipsis)),
                        ])),
                        Expanded(flex: 2, child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(100)),
                          child: Text(p.category, style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w500, color: AppColors.textMuted), overflow: TextOverflow.ellipsis),
                        )),
                        Expanded(flex: 2, child: Text(p.sku, style: GoogleFonts.inter(fontSize: 11, color: AppColors.textMuted))),
                        Expanded(flex: 2, child: Text('$_currencySymbol${p.price.toStringAsFixed(2)}', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textDark))),
                        Expanded(flex: 1, child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(color: stockColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
                          child: Text('${p.stock}', textAlign: TextAlign.center, style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: stockColor)),
                        )),
                        Expanded(flex: 2, child: Text(
                          '$_currencySymbol${(p.price * p.stock).toStringAsFixed(2)}',
                          textAlign: TextAlign.right,
                          style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textDark),
                        )),
                      ]),
                    ),
                    const Divider(height: 1, color: AppColors.border),
                  ]);
                }),
            ],
          ),
        ),
      ],
    );
  }

  // ── Account sub-view ───────────────────────────────────────────────────────


  /// "Custom" chip: opens a chooser for a single day, a month, a year, or a
  /// free date range, then loads that window's sales.
  Widget _customPeriodBtn() {
    final active = _reportSalesPeriod == 'Custom';
    return GestureDetector(
      onTap: _pickCustomPeriod,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.primary : AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: active ? AppColors.primary : AppColors.border),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.event_outlined,
              size: 13,
              color: active ? Colors.white : AppColors.textMuted),
          const SizedBox(width: 6),
          Text(active ? _customRangeLabel : 'Custom',
              style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: active ? Colors.white : AppColors.textMuted)),
        ]),
      ),
    );
  }

  /// Calendar picker for the Custom period: pick a whole year, any month of
  /// that year, or open the day calendar for a single date or a range.
  Future<void> _pickCustomPeriod() async {
    final now = DateTime.now();
    var year = _customRange?.start.year ?? now.year;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
        return Dialog(
          backgroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: SizedBox(
            width: 380,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                // ── year navigation ──
                Row(children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left, size: 20),
                    onPressed: year > 2020
                        ? () => setLocal(() => year--)
                        : null,
                  ),
                  Expanded(
                    child: Center(
                      child: Text('$year',
                          style: GoogleFonts.manrope(
                              fontSize: 20, fontWeight: FontWeight.w800)),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right, size: 20),
                    onPressed: year < now.year
                        ? () => setLocal(() => year++)
                        : null,
                  ),
                ]),
                const SizedBox(height: 6),
                // ── months of that year ──
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (var m = 1; m <= 12; m++)
                      Builder(builder: (_) {
                        final future = year == now.year && m > now.month;
                        final selected = _reportSalesPeriod == 'Custom' &&
                            _customRange != null &&
                            _customRange!.start.year == year &&
                            _customRange!.start.month == m &&
                            _customRange!.start.day == 1 &&
                            _customRange!.end.month == m;
                        return SizedBox(
                          width: 78,
                          child: OutlinedButton(
                            onPressed: future
                                ? null
                                : () {
                                    final start = DateTime(year, m, 1);
                                    final end = DateTime(year, m + 1, 0);
                                    Navigator.pop(ctx);
                                    _loadCustomPeriod(
                                        DateTimeRange(start: start, end: end),
                                        '${months[m - 1]} $year');
                                  },
                            style: OutlinedButton.styleFrom(
                              backgroundColor: selected
                                  ? AppColors.primary
                                  : Colors.white,
                              foregroundColor: selected
                                  ? Colors.white
                                  : AppColors.textDark,
                              side: BorderSide(
                                  color: selected
                                      ? AppColors.primary
                                      : AppColors.border),
                              padding:
                                  const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(9)),
                            ),
                            child: Text(months[m - 1],
                                style: GoogleFonts.inter(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700)),
                          ),
                        );
                      }),
                  ],
                ),
                const SizedBox(height: 16),
                // ── whole year ──
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      final start = DateTime(year, 1, 1);
                      final end = year == now.year
                          ? now
                          : DateTime(year, 12, 31);
                      Navigator.pop(ctx);
                      _loadCustomPeriod(
                          DateTimeRange(start: start, end: end), '$year');
                    },
                    icon: const Icon(Icons.calendar_today_outlined, size: 15),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    label: Text('Whole year $year',
                        style: GoogleFonts.inter(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(height: 8),
                // ── specific date / range: the day calendar ──
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final d = await showDatePicker(
                          context: ctx,
                          initialDate: now,
                          firstDate: DateTime(2020),
                          lastDate: now,
                          helpText: 'Select a day',
                        );
                        if (d == null) return;
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadCustomPeriod(
                            DateTimeRange(start: d, end: d), _fmtDate(d));
                      },
                      icon: const Icon(Icons.today_outlined, size: 15),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      label: Text('A day',
                          style: GoogleFonts.inter(
                              fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final r = await showDateRangePicker(
                          context: ctx,
                          firstDate: DateTime(2020),
                          lastDate: now,
                          helpText: 'Select a date range',
                        );
                        if (r == null) return;
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadCustomPeriod(r,
                            '${_fmtDate(r.start)} - ${_fmtDate(r.end)}');
                      },
                      icon: const Icon(Icons.date_range_outlined, size: 15),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      label: Text('Date range',
                          style: GoogleFonts.inter(
                              fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ]),
              ]),
            ),
          ),
        );
      }),
    );
  }

  /// Loads sales for [range] and switches the report to the Custom period.
  Future<void> _loadCustomPeriod(DateTimeRange range, String label) async {
    final txs =
        await LocalDbService.getTransactionsForRange(range.start, range.end);
    final products = await LocalDbService.getProducts();
    final buying = {for (final p in products) p.id: p.buyingPrice};

    bool isReturnDoc(TransactionRecord t) =>
        t.paymentMethod.toLowerCase() == 'refund' ||
        t.paymentMethod.toLowerCase().startsWith('exchange-') ||
        (t.invoiceNumber ?? '').startsWith('R-');

    double sales = 0, profit = 0;
    int items = 0;
    for (final t in txs) {
      sales += t.total;
      for (final i in t.items) {
        items += i.quantity;
        profit += (i.price - (buying[i.productId] ?? 0)) * i.quantity;
      }
    }
    if (!mounted) return;
    setState(() {
      _customRange = range;
      _customRangeLabel = label;
      _customTx = txs;
      _customSales = sales;
      _customProfit = profit;
      _customItems = items;
      _customTxCount = txs.where((t) => !isReturnDoc(t)).length;
      _reportSalesPeriod = 'Custom';
    });
  }

  Widget _reportPeriodBtn(String label) {
    final active = _reportSalesPeriod == label;
    return GestureDetector(
      onTap: () => setState(() => _reportSalesPeriod = label),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.primary : AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? AppColors.primary : AppColors.border),
        ),
        child: Text(label, style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: active ? Colors.white : AppColors.textMuted)),
      ),
    );
  }

  Widget _reportSummaryCard(String label, String value, IconData icon, Color color, {String? currencyIcon}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
        child: Row(children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
            child: currencyIcon != null
                ? Center(child: Text(currencyIcon, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: color)))
                : Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: GoogleFonts.manrope(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textDark, letterSpacing: -0.5)),
              Text(label, style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w400, color: AppColors.textMuted)),
            ],
          ),
        ]),
      ),
    );
  }
}

// ── Product Card ─────────────────────────────────────────────────────────────

String _productInitials(String name) {
  final words = name.trim().split(RegExp(r'\s+'));
  if (words.isEmpty) return '?';
  if (words.length == 1) return words[0].substring(0, words[0].length.clamp(1, 2)).toUpperCase();
  return '${words[0][0]}${words[1][0]}'.toUpperCase();
}

Color _initialsColor(String name) => const Color(0xFFF1F5F9);

Color _initialsFgColor(Color bg) => const Color(0xFF1E293B);

// Hover shadow wrapper for search bar
class _HoverShadowBox extends StatefulWidget {
  final Widget child;
  final double borderRadius;
  const _HoverShadowBox({required this.child, this.borderRadius = 14});
  @override
  State<_HoverShadowBox> createState() => _HoverShadowBoxState();
}
class _HoverShadowBoxState extends State<_HoverShadowBox> {
  bool _hovered = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          boxShadow: _hovered
              ? [BoxShadow(color: AppColors.primary.withValues(alpha: 0.12), blurRadius: 16, spreadRadius: 0, offset: const Offset(0, 4))]
              : [],
        ),
        child: widget.child,
      ),
    );
  }
}

// Hover-aware nav tab
class _NavHoverTab extends StatefulWidget {
  final bool selected;
  final VoidCallback onTap;
  final String label;
  const _NavHoverTab({required this.selected, required this.onTap, required this.label});
  @override
  State<_NavHoverTab> createState() => _NavHoverTabState();
}
class _NavHoverTabState extends State<_NavHoverTab> {
  bool _hovered = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: widget.selected
                ? AppColors.accentBlue.withValues(alpha: 0.1)
                : _hovered
                    ? Colors.black.withValues(alpha: 0.05)
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(100),
          ),
          child: Text(widget.label,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500,
                color: widget.selected
                    ? AppColors.accentBlue
                    : _hovered
                        ? AppColors.textDark
                        : AppColors.textMuted.withValues(alpha: 0.7),
              )),
        ),
      ),
    );
  }
}

// Hover-aware category chip
class _CategoryChip extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _CategoryChip({required this.label, required this.selected, required this.onTap});
  @override
  State<_CategoryChip> createState() => _CategoryChipState();
}
class _CategoryChipState extends State<_CategoryChip> {
  bool _hovered = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
          decoration: BoxDecoration(
            color: widget.selected
                ? AppColors.primary
                : _hovered
                    ? const Color(0xFFEEF2FF)
                    : Colors.white,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color: widget.selected ? AppColors.primary : AppColors.border,
            ),
          ),
          child: Text(widget.label.toUpperCase(),
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500,
                letterSpacing: 0.8,
                color: widget.selected
                    ? Colors.white
                    : _hovered
                        ? AppColors.textDark
                        : AppColors.textMuted,
              )),
        ),
      ),
    );
  }
}

/// One editable quotation line: name + unit price + quantity.
class _QuoteLine {
  final TextEditingController name;
  final TextEditingController price;
  int qty;

  /// Set when the line came from the product picker (used by the
  /// Return/Exchange flow so stock adjusts on the right product/variant).
  String? productId;
  String? variantIdRef;

  _QuoteLine({String initialName = '', String initialPrice = '', this.qty = 1})
      : name = TextEditingController(text: initialName),
        price = TextEditingController(text: initialPrice);

  double get priceValue => double.tryParse(price.text.trim()) ?? 0;
  double get total => priceValue * qty;

  void dispose() {
    name.dispose();
    price.dispose();
  }
}

// Hover-aware dropdown nav tab (Reports / Utilities)
class _DropdownNavHover extends StatefulWidget {
  final bool selected;
  final String label;
  const _DropdownNavHover({required this.selected, required this.label});
  @override
  State<_DropdownNavHover> createState() => _DropdownNavHoverState();
}
class _DropdownNavHoverState extends State<_DropdownNavHover> {
  bool _hovered = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: widget.selected
              ? AppColors.accentBlue.withValues(alpha: 0.1)
              : _hovered
                  ? Colors.black.withValues(alpha: 0.05)
                  : Colors.transparent,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(widget.label,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500,
                color: widget.selected
                    ? AppColors.accentBlue
                    : _hovered
                        ? AppColors.textDark
                        : AppColors.textMuted.withValues(alpha: 0.7),
              )),
          const SizedBox(width: 4),
          Icon(Icons.keyboard_arrow_down_rounded,
              size: 14,
              color: widget.selected
                  ? AppColors.accentBlue
                  : _hovered
                      ? AppColors.textDark
                      : AppColors.textMuted.withValues(alpha: 0.7)),
        ]),
      ),
    );
  }
}

class _ProductInitialsBox extends StatelessWidget {
  final String name;
  final double radius;
  const _ProductInitialsBox({required this.name, this.radius = 15});

  @override
  Widget build(BuildContext context) {
    final bg = _initialsColor(name);
    final fg = _initialsFgColor(bg);
    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
        border: const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Center(
        child: Text(
          name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : '?',
          style: GoogleFonts.inter(
            fontSize: 52,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1E293B).withValues(alpha: 0.12),
            height: 1,
          ),
        ),
      ),
    );
  }
}

// Small (22×22) initials used in inventory list rows.
class _SmallInitialsBox extends StatelessWidget {
  final String name;
  const _SmallInitialsBox({required this.name});

  @override
  Widget build(BuildContext context) {
    final bg = _initialsColor(name);
    final fg = _initialsFgColor(bg);
    return Container(
      color: bg,
      child: Center(
        child: Text(
          _productInitials(name),
          style: GoogleFonts.inter(fontSize: 9, fontWeight: FontWeight.w700, color: fg),
        ),
      ),
    );
  }
}

// Medium (44×44) initials used in the product management grid.
class _MediumInitialsBox extends StatelessWidget {
  final String name;
  final double radius;
  const _MediumInitialsBox({required this.name, this.radius = 10});

  @override
  Widget build(BuildContext context) {
    final bg = _initialsColor(name);
    final fg = _initialsFgColor(bg);
    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Center(
        child: Text(
          _productInitials(name),
          style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700, color: fg),
        ),
      ),
    );
  }
}

class _ProductCard extends StatefulWidget {
  final Product product;
  final VoidCallback onTap;
  final String currencySymbol;
  final bool variantsExpanded;
  final VoidCallback? onVariantArrowTap;
  const _ProductCard({
    required this.product,
    required this.onTap,
    required this.currencySymbol,
    this.variantsExpanded = false,
    this.onVariantArrowTap,
  });
  @override
  State<_ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<_ProductCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final variants = widget.product.variants;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _hovered ? AppColors.accentBlue : AppColors.border),
            boxShadow: _hovered
                ? [BoxShadow(color: AppColors.primary.withValues(alpha: 0.12), blurRadius: 12, offset: const Offset(0, 4))]
                : [BoxShadow(color: AppColors.cardShadow, blurRadius: 4, offset: const Offset(0, 2))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Emoji / image area
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: widget.product.emoji.startsWith('/')
                          ? ClipRRect(
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
                              child: Image.file(File(widget.product.emoji),
                                  width: double.infinity, height: double.infinity, fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => _ProductInitialsBox(name: widget.product.name, radius: 15)))
                          : _ProductInitialsBox(name: widget.product.name, radius: 15),
                    ),
                    Consumer<CartProvider>(
                      builder: (_, cart, __) {
                        final hasVariants = variants.isNotEmpty;
                        final totalStock = hasVariants ? variants.fold<int>(0, (s, v) => s + v.stock) : widget.product.stock;
                        final inCart = cart.quantityInCart(widget.product.id);
                        final remaining = (totalStock - inCart).clamp(0, totalStock);
                        final outOfStock = remaining == 0;
                        return Stack(children: [
                          Positioned(
                            top: 10, right: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(color: outOfStock ? AppColors.error : AppColors.primary, borderRadius: BorderRadius.circular(4)),
                              child: Text(outOfStock ? 'OUT OF STOCK' : 'STOCK: ${remaining.toString().padLeft(2, '0')}',
                                  style: GoogleFonts.inter(fontSize: 9, color: Colors.white, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                            ),
                          ),
                          // Add / tune button on hover
                          Positioned(
                            bottom: 10, right: 10,
                            child: AnimatedOpacity(
                              duration: const Duration(milliseconds: 200),
                              opacity: _hovered ? 1.0 : 0.0,
                              child: Container(
                                width: 36, height: 36,
                                decoration: BoxDecoration(
                                  color: outOfStock ? AppColors.textMuted : AppColors.accentBlue,
                                  shape: BoxShape.circle,
                                  boxShadow: outOfStock ? [] : [BoxShadow(color: AppColors.accentBlue.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 2))],
                                ),
                                child: Icon(hasVariants ? Icons.tune_rounded : Icons.add, color: Colors.white, size: 20),
                              ),
                            ),
                          ),
                          // Variant name chips
                          if (hasVariants)
                            Positioned(
                              left: 8, bottom: 8, right: 52,
                              child: Wrap(spacing: 3, runSpacing: 3, children: [
                                ...variants.take(3).map((v) {
                                  final vInCart = cart.quantityInCartForVariant(widget.product.id, v.id);
                                  final vOut = (v.stock - vInCart) <= 0;
                                  return Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                    decoration: BoxDecoration(color: vOut ? AppColors.error : AppColors.success, borderRadius: BorderRadius.circular(4)),
                                    child: Text(v.name.isEmpty ? 'Variant' : v.name, style: GoogleFonts.inter(fontSize: 8, color: Colors.white, fontWeight: FontWeight.w700)),
                                  );
                                }),
                                if (variants.length > 3)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                    decoration: BoxDecoration(color: AppColors.textMuted, borderRadius: BorderRadius.circular(4)),
                                    child: Text('+${variants.length - 3}', style: GoogleFonts.inter(fontSize: 8, color: Colors.white, fontWeight: FontWeight.w700)),
                                  ),
                              ]),
                            ),
                          // Slide arrow to expand/collapse variant cards
                          if (hasVariants)
                            Positioned(
                              right: 6, top: 0, bottom: 0,
                              child: Center(
                                child: GestureDetector(
                                  onTap: widget.onVariantArrowTap,
                                  child: Container(
                                    width: 24, height: 24,
                                    decoration: BoxDecoration(
                                      color: widget.variantsExpanded ? AppColors.primary : Colors.white,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: AppColors.border),
                                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 4, offset: const Offset(0, 1))],
                                    ),
                                    child: AnimatedRotation(
                                      turns: widget.variantsExpanded ? 0.5 : 0,
                                      duration: const Duration(milliseconds: 200),
                                      child: Icon(Icons.chevron_right_rounded, size: 18, color: widget.variantsExpanded ? Colors.white : AppColors.primary),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ]);
                      },
                    ),
                  ],
                ),
              ),
              // Info area
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.product.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.manrope(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary, letterSpacing: 0.1)),
                    const SizedBox(height: 2),
                    Text('SKU: ${widget.product.sku}'.toUpperCase(),
                        style: GoogleFonts.inter(fontSize: 9, fontWeight: FontWeight.w300, color: AppColors.textMuted.withValues(alpha: 0.7), letterSpacing: 0.8)),
                    const SizedBox(height: 8),
                    // Base price, or a price range when variants differ.
                    Text(() {
                      if (variants.isEmpty) return fmtMoney(widget.currencySymbol, widget.product.price);
                      final prices = variants.map((v) => v.price).toList()..sort();
                      return prices.first == prices.last
                          ? fmtMoney(widget.currencySymbol, prices.first)
                          : '${fmtMoney(widget.currencySymbol, prices.first, decimals: 0)}–${fmtMoney('', prices.last, decimals: 0)}';
                    }(), style: GoogleFonts.manrope(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.primary, letterSpacing: -0.5)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Variant Card (slides out beside its product in the grid) ────────────────

class _VariantCard extends StatefulWidget {
  final Product product;
  final ProductVariant variant;
  final String currencySymbol;
  const _VariantCard({
    required this.product,
    required this.variant,
    required this.currencySymbol,
  });
  @override
  State<_VariantCard> createState() => _VariantCardState();
}

class _VariantCardState extends State<_VariantCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final inCart = cart.quantityInCartForVariant(widget.product.id, widget.variant.id);
    final remaining = (widget.variant.stock - inCart).clamp(0, widget.variant.stock);
    final outOfStock = remaining == 0;
    final label = widget.variant.name.isEmpty ? 'Variant' : widget.variant.name;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(opacity: t, child: Transform.translate(offset: Offset(28 * (1 - t), 0), child: child)),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          // Tap always adds (matches non-variant product cards, which aren't
          // stock-gated); the OUT OF STOCK badge stays as a visual warning.
          onTap: () => context.read<CartProvider>().addProduct(widget.product, variant: widget.variant),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _hovered ? AppColors.accentBlue : AppColors.border),
              boxShadow: _hovered
                  ? [BoxShadow(color: AppColors.primary.withValues(alpha: 0.12), blurRadius: 12, offset: const Offset(0, 4))]
                  : [BoxShadow(color: AppColors.cardShadow, blurRadius: 4, offset: const Offset(0, 2))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Stack(children: [
                    Positioned.fill(
                      child: widget.product.emoji.startsWith('/')
                          ? ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
                              child: Image.file(File(widget.product.emoji), width: double.infinity, height: double.infinity, fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => _ProductInitialsBox(name: label, radius: 15)))
                          : _ProductInitialsBox(name: label, radius: 15),
                    ),
                    Positioned(top: 10, right: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(color: outOfStock ? AppColors.error : AppColors.primary, borderRadius: BorderRadius.circular(4)),
                        child: Text(outOfStock ? 'OUT OF STOCK' : 'STOCK: ${remaining.toString().padLeft(2, '0')}',
                            style: GoogleFonts.inter(fontSize: 9, color: Colors.white, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                      ),
                    ),
                    Positioned(top: 10, left: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(color: const Color(0xFF6366F1), borderRadius: BorderRadius.circular(4)),
                        child: Text('VARIANT', style: GoogleFonts.inter(fontSize: 8, color: Colors.white, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                      ),
                    ),
                    Positioned(bottom: 10, right: 10,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: _hovered ? 1.0 : 0.0,
                        child: Container(
                          width: 36, height: 36,
                          decoration: BoxDecoration(
                            color: outOfStock ? AppColors.textMuted : AppColors.accentBlue, shape: BoxShape.circle,
                            boxShadow: outOfStock ? [] : [BoxShadow(color: AppColors.accentBlue.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 2))],
                          ),
                          child: const Icon(Icons.add, color: Colors.white, size: 20),
                        ),
                      ),
                    ),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.manrope(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary, letterSpacing: 0.1)),
                      const SizedBox(height: 2),
                      Text(widget.product.name.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(fontSize: 9, fontWeight: FontWeight.w300, color: AppColors.textMuted.withValues(alpha: 0.7), letterSpacing: 0.8)),
                      const SizedBox(height: 8),
                      Text(fmtMoney(widget.currencySymbol, widget.variant.price),
                          style: GoogleFonts.manrope(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.primary, letterSpacing: -0.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Cart Row ─────────────────────────────────────────────────────────────────

class _CartRow extends StatefulWidget {
  final CartItem item;
  final CartProvider cart;
  final String currencySymbol;
  const _CartRow({super.key, required this.item, required this.cart, required this.currencySymbol});
  @override
  State<_CartRow> createState() => _CartRowState();
}

class _CartRowState extends State<_CartRow> {
  bool _editing = false;
  late TextEditingController _qtyCtrl;
  final _qtyFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _qtyCtrl = TextEditingController(text: '${widget.item.quantity}');
    _qtyFocus.addListener(() {
      if (!_qtyFocus.hasFocus && _editing) _commitEdit();
    });
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _qtyFocus.dispose();
    super.dispose();
  }

  void _commitEdit() {
    final v = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
    if (v > 0) {
      widget.cart.setQuantity(widget.item.lineId, v, stock: widget.item.availableStock);
    } else {
      widget.cart.removeItem(widget.item.lineId);
    }
    if (mounted) setState(() => _editing = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_editing) _qtyCtrl.text = '${widget.item.quantity}';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    widget.item.variant != null
                        ? '${widget.item.product.name} · ${widget.item.variant!.name}'
                        : widget.item.product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.primary)),
                const SizedBox(height: 2),
                Text('SKU: ${widget.item.displaySku}'.toUpperCase(),
                    style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w300,
                        color: AppColors.textMuted.withValues(alpha: 0.6), letterSpacing: 0.5)),
              ],
            ),
          ),
          // Qty controls
          Container(
            width: 90,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: AppColors.surfaceVariant,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _editing ? AppColors.primary : AppColors.border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _qtyBtn(Icons.remove, () => widget.cart.decrement(widget.item.lineId)),
                GestureDetector(
                  onTap: () {
                    setState(() => _editing = true);
                    _qtyCtrl.text = '${widget.item.quantity}';
                    _qtyCtrl.selection = TextSelection(baseOffset: 0, extentOffset: _qtyCtrl.text.length);
                    Future.microtask(() => _qtyFocus.requestFocus());
                  },
                  child: SizedBox(
                    width: 32,
                    child: _editing
                        ? TextField(
                            controller: _qtyCtrl,
                            focusNode: _qtyFocus,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _commitEdit(),
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary),
                            decoration: const InputDecoration(border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero),
                          )
                        : Text('${widget.item.quantity}',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary)),
                  ),
                ),
                _qtyBtn(Icons.add, () => widget.cart.increment(widget.item.lineId, stock: widget.item.availableStock)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 82,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(fmtMoney(widget.currencySymbol, widget.item.total),
                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary)),
                Text('${fmtMoney(widget.currencySymbol, widget.item.unitPrice)}/${widget.item.product.unit}',
                    style: GoogleFonts.inter(fontSize: 9, color: AppColors.textMuted.withValues(alpha: 0.6), fontWeight: FontWeight.w300)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => widget.cart.removeItem(widget.item.lineId),
            child: Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted.withValues(alpha: 0.5)),
          ),
        ],
      ),
    );
  }

  Widget _qtyBtn(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
        child: Icon(icon, size: 14, color: AppColors.primary),
      ),
    );
  }
}

// ── Discount Toggle ──────────────────────────────────────────────────────────

class _DiscountToggle extends StatefulWidget {
  final CartProvider cart;
  final String currencySymbol;
  final FocusNode focusNode;
  /// The cart card's own money formatter, so the figure here is grouped the
  /// same way as every other line in the summary.
  final String Function(double) fmt;
  const _DiscountToggle({super.key, required this.cart, required this.currencySymbol, required this.focusNode, required this.fmt});
  @override
  State<_DiscountToggle> createState() => _DiscountToggleState();
}

class _DiscountToggleState extends State<_DiscountToggle> {
  final _ctrl = TextEditingController();
  DiscountType _type = DiscountType.percent;
  bool _showInput = false;

  @override
  void initState() {
    super.initState();
    // With no APPLY button, clicking away has to commit what was typed,
    // otherwise the figure would silently revert to the old discount.
    widget.focusNode.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (!widget.focusNode.hasFocus && _showInput) _apply();
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChange);
    _ctrl.dispose();
    super.dispose();
  }

  /// Cmd/Ctrl+D: opens the discount input, and flips between % and the
  /// currency once it is already open. Never toggles shut — the shortcut
  /// that opened the box should not be the one that hides it.
  void openInput() {
    setState(() {
      if (!_showInput) {
        _showInput = true;
      } else {
        _type = _type == DiscountType.percent
            ? DiscountType.fixed
            : DiscountType.percent;
      }
    });
    Future.microtask(() => widget.focusNode.requestFocus());
  }

  void _onTypeBtn(DiscountType type) {
    setState(() {
      if (_type == type && _showInput) {
        _showInput = false;
        widget.focusNode.unfocus();
      } else {
        _type = type;
        _showInput = true;
      }
    });
    if (_showInput) {
      Future.microtask(() => widget.focusNode.requestFocus());
    }
  }

  void _apply() {
    final v = double.tryParse(_ctrl.text) ?? 0;
    widget.cart.applyDiscount(v, _type);
    if (mounted) setState(() => _showInput = false);
  }

  @override
  Widget build(BuildContext context) {
    final unit =
        _type == DiscountType.percent ? '%' : widget.currencySymbol;
    final figureStyle = GoogleFonts.inter(
        fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.success);
    return Row(
      children: [
        // No fixed-width label column here: the pencil and the pills sit
        // right against the word rather than at a shared tab stop.
        Text('DISCOUNT',
            style: GoogleFonts.inter(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: AppColors.textMuted,
                letterSpacing: 1.5)),
        const SizedBox(width: 4),
        // Closed it is a pencil, like ROUND OFF below. Clicking it swaps in
        // the %/currency pills and turns the figure on the right into the
        // box you type the discount into — the Windows build's pattern.
        if (_showInput)
          // In the field's own tap group, so clicking a pill does not count
          // as a tap outside the box. On macOS a tap outside drops the focus
          // on pointer DOWN, which committed the discount and closed the
          // input — taking these pills out of the tree before the click
          // finished, so the currency one could never be chosen by mouse.
          TapRegion(
            groupId: EditableText,
            child: Container(
              height: 28,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _typeBtn('%', DiscountType.percent),
                  _typeBtn(widget.currencySymbol, DiscountType.fixed),
                ],
              ),
            ),
          )
        else
          SizedBox(
            width: 28,
            height: 28,
            child: IconButton(
              tooltip: 'Set a discount',
              onPressed:
                  widget.cart.items.isEmpty ? null : () => _onTypeBtn(_type),
              icon: const Icon(Icons.edit_outlined, size: 14),
              color: AppColors.textMuted,
              style: IconButton.styleFrom(
                  minimumSize: const Size(24, 24), padding: EdgeInsets.zero),
            ),
          ),
        const SizedBox(width: 8),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: _showInput
                // The minus rides with the figure: the field grows to fit
                // what is typed, so '-' always sits against the number
                // instead of being pinned to the far left of the row.
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('-', style: figureStyle),
                      ConstrainedBox(
                        constraints:
                            const BoxConstraints(minWidth: 18, maxWidth: 120),
                        child: IntrinsicWidth(
                          child: SizedBox(
                            height: 28,
                            child: TextField(
                              controller: _ctrl,
                              focusNode: widget.focusNode,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                    RegExp(r'[0-9.]'))
                              ],
                              textAlign: TextAlign.right,
                              textAlignVertical: TextAlignVertical.center,
                              onSubmitted: (_) => _apply(),
                              style: figureStyle,
                              decoration: InputDecoration(
                                isDense: true,
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding: EdgeInsets.zero,
                                hintText: '0',
                                hintStyle: GoogleFonts.inter(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textMuted
                                        .withValues(alpha: 0.5)),
                                suffixText: unit,
                                suffixStyle: figureStyle,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.cart.items.isEmpty
                        ? null
                        : () => _onTypeBtn(_type),
                    child: Text('-${widget.fmt(widget.cart.discountAmount)}',
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: figureStyle),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _typeBtn(String label, DiscountType type) {
    final selected = _type == type;
    return GestureDetector(
      onTap: () => _onTypeBtn(type),
      child: Container(
        width: 26,
        height: 22,
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          boxShadow: selected
              ? [
                  BoxShadow(
                      color: AppColors.primary
                          .withValues(alpha: 0.1),
                      blurRadius: 2)
                ]
              : null,
          border: selected
              ? Border.all(
                  color: AppColors.border.withValues(alpha: 0.5))
              : null,
        ),
        child: Center(
            child: Text(label,
                style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? AppColors.primary
                        : AppColors.textMuted
                            .withValues(alpha: 0.6)))),
      ),
    );
  }
}

// ── Premium Bar Chart ─────────────────────────────────────────────────────────

class _PremiumBarChart extends StatefulWidget {
  final List<(String, double)> bars;
  final String currencySymbol;
  const _PremiumBarChart({required this.bars, required this.currencySymbol});
  @override
  State<_PremiumBarChart> createState() => _PremiumBarChartState();
}

class _PremiumBarChartState extends State<_PremiumBarChart> {
  int? _hovered;
  static const _barH = 120.0;
  static const _tipH = 28.0;
  static const _lblH = 20.0;
  static const _yW   = 44.0;

  String _fmt(double v) {
    final s = widget.currencySymbol;
    if (v >= 10000000) return '$s${(v / 10000000).toStringAsFixed(1)}Cr';
    if (v >= 100000)   return '$s${(v / 100000).toStringAsFixed(1)}L';
    if (v >= 1000)     return '$s${(v / 1000).toStringAsFixed(1)}K';
    return '$s${v.toStringAsFixed(0)}';
  }

  String _fmtFull(double v) {
    final s = widget.currencySymbol;
    final parts = v.toStringAsFixed(2).split('.');
    final intPart = parts[0].replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
    return '$s$intPart.${parts[1]}';
  }

  @override
  Widget build(BuildContext context) {
    final bars = widget.bars;
    if (bars.isEmpty) {
      return SizedBox(
        height: _tipH + _barH + _lblH,
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.bar_chart_rounded, size: 36, color: AppColors.border),
            const SizedBox(height: 8),
            Text('No data for this period',
                style: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted)),
          ]),
        ),
      );
    }

    final maxVal = bars.fold(0.0, (m, b) => b.$2 > m ? b.$2 : m);
    final yTicks = List.generate(5, (i) => maxVal * (4 - i) / 4);

    return SizedBox(
      height: _tipH + _barH + _lblH,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Y-axis labels
          SizedBox(
            width: _yW,
            child: Stack(
              children: yTicks.asMap().entries.map((e) {
                return Positioned(
                  top: _tipH + (e.key / 4) * _barH - 8,
                  right: 6,
                  child: Text(
                    e.key == 4 ? '0' : _fmt(e.value),
                    style: GoogleFonts.inter(fontSize: 8.5, color: AppColors.textMuted),
                    textAlign: TextAlign.right,
                  ),
                );
              }).toList(),
            ),
          ),
          // Chart area
          Expanded(
            child: Stack(
              children: [
                // Horizontal grid lines
                ...yTicks.asMap().entries.map((e) => Positioned(
                  top: _tipH + (e.key / 4) * _barH,
                  left: 0, right: 0,
                  height: e.key == 4 ? 1.5 : 1,
                  child: Container(
                    color: e.key == 4
                        ? const Color(0xFFDDDDDD)
                        : const Color(0xFFF2F2F2),
                  ),
                )),
                // Bars + labels
                Positioned.fill(
                  child: Row(
                    children: bars.asMap().entries.map((e) {
                      final idx   = e.key;
                      final label = e.value.$1;
                      final val   = e.value.$2;
                      final pct   = maxVal > 0 ? val / maxVal : 0.0;
                      final isHov = _hovered == idx;
                      final anyH  = _hovered != null;

                      return Expanded(
                        child: MouseRegion(
                          cursor: val > 0 ? SystemMouseCursors.click : MouseCursor.defer,
                          onEnter: (_) => setState(() => _hovered = idx),
                          onExit:  (_) => setState(() => _hovered = null),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              // Tooltip (fixed height slot, fades in/out)
                              SizedBox(
                                height: _tipH,
                                child: AnimatedOpacity(
                                  opacity: isHov && val > 0 ? 1.0 : 0.0,
                                  duration: const Duration(milliseconds: 140),
                                  child: Center(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: AppColors.primary,
                                        borderRadius: BorderRadius.circular(6),
                                        boxShadow: [
                                          BoxShadow(
                                            color: AppColors.primary.withValues(alpha: 0.35),
                                            blurRadius: 8,
                                            offset: const Offset(0, 3),
                                          ),
                                        ],
                                      ),
                                      child: Text(
                                        _fmtFull(val),
                                        style: GoogleFonts.inter(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              // Bar body
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 5),
                                child: AnimatedContainer(
                                  duration: Duration(milliseconds: 300 + idx * 35),
                                  curve: Curves.easeOut,
                                  height: val > 0
                                      ? (_barH * pct).clamp(3.0, _barH)
                                      : 1.5,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: val > 0
                                          ? [
                                              isHov
                                                  ? const Color(0xFF1E3A8A)
                                                  : AppColors.primary.withValues(
                                                      alpha: anyH ? 0.28 : 1.0),
                                              isHov
                                                  ? const Color(0xFF60A5FA)
                                                  : AppColors.primary.withValues(
                                                      alpha: anyH ? 0.10 : 0.42),
                                            ]
                                          : [const Color(0xFFEEEEEE), const Color(0xFFEEEEEE)],
                                    ),
                                    borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(6)),
                                  ),
                                ),
                              ),
                              // X label
                              SizedBox(
                                height: _lblH,
                                child: Center(
                                  child: Text(
                                    label,
                                    style: GoogleFonts.inter(
                                      fontSize: 9,
                                      fontWeight: isHov ? FontWeight.w700 : FontWeight.w400,
                                      color: isHov ? AppColors.primary : AppColors.textMuted,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InventoryCatChip extends StatefulWidget {
  final String label;
  final bool selected;
  final bool editable;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  const _InventoryCatChip({required this.label, required this.selected, required this.editable, required this.onTap, required this.onEdit});

  @override
  State<_InventoryCatChip> createState() => _InventoryCatChipState();
}

class _InventoryCatChipState extends State<_InventoryCatChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: widget.selected ? AppColors.textDark : Colors.white,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(color: widget.selected ? AppColors.textDark : AppColors.border),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(widget.label.toUpperCase(), style: GoogleFonts.inter(
                fontSize: 12, fontWeight: FontWeight.w700,
                color: widget.selected ? Colors.white : AppColors.textDark,
                letterSpacing: 0.3)),
            if (widget.editable && _hovered) ...[
              const SizedBox(width: 6),
              GestureDetector(
                onTap: widget.onEdit,
                child: Icon(Icons.edit_rounded, size: 11,
                    color: widget.selected ? Colors.white60 : AppColors.textMuted),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}



class _BarcodePainter extends CustomPainter {
  final String data;
  _BarcodePainter(this.data);

  @override
  void paint(Canvas canvas, Size size) {
    try {
      final barcode = bc.Barcode.ean13();
      final elements = barcode.make(data, width: size.width, height: size.height, drawText: false);
      final paint = Paint()..color = Colors.black;
      for (final el in elements) {
        if (el is bc.BarcodeBar && el.black) {
          canvas.drawRect(Rect.fromLTWH(el.left, el.top, el.width, el.height), paint);
        }
      }
    } catch (_) {
      // Fallback for non-EAN data: draw placeholder bars
      final paint = Paint()..color = Colors.black;
      for (int i = 0; i < 30; i++) {
        if (i % 2 == 0) canvas.drawRect(Rect.fromLTWH(i * size.width / 30, 0, size.width / 60, size.height), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_BarcodePainter old) => old.data != data;
}

/// Editable draft of a product variant, backing the variants editor UI.
/// One printable barcode label: a product, or a single variant of one.
class _BarcodeTarget {
  final String key; // product id, or 'productId::variantId'
  final String name;
  final String sku;
  final String barcodeValue;
  final int stock;
  final double price;
  const _BarcodeTarget({
    required this.key,
    required this.name,
    required this.sku,
    required this.barcodeValue,
    required this.stock,
    required this.price,
  });
}

/// One line of the Bulk Add Products grid. Owns its controllers; the dialog
/// disposes them when it closes.
class _BulkAddRow {
  final TextEditingController name = TextEditingController();
  final TextEditingController variant = TextEditingController();
  final TextEditingController sku = TextEditingController();
  final TextEditingController hsn = TextEditingController();
  final TextEditingController price = TextEditingController();
  final TextEditingController stock = TextEditingController();
  final TextEditingController buying = TextEditingController();
  final List<_VariantDraft> extraVariants = [];
  String category;
  double gst;

  _BulkAddRow({this.category = '', this.gst = 5});

  /// Stock this row will actually create: the sum of its variants when it has
  /// any (the VARIANT cell takes the row's own stock), else the stock cell.
  int get totalStock {
    final base = int.tryParse(stock.text.trim()) ?? 0;
    if (variant.text.trim().isEmpty && extraVariants.isEmpty) return base;
    var sum = variant.text.trim().isEmpty ? 0 : base;
    for (final v in extraVariants) {
      sum += int.tryParse(v.stock.text.trim()) ?? 0;
    }
    return sum;
  }

  /// True when nothing has been typed into the row, so an untouched draft is
  /// not kept alive for no reason.
  bool get isEmpty =>
      name.text.trim().isEmpty &&
      variant.text.trim().isEmpty &&
      sku.text.trim().isEmpty &&
      hsn.text.trim().isEmpty &&
      price.text.trim().isEmpty &&
      stock.text.trim().isEmpty &&
      buying.text.trim().isEmpty &&
      extraVariants.isEmpty;

  void dispose() {
    name.dispose();
    variant.dispose();
    sku.dispose();
    hsn.dispose();
    price.dispose();
    stock.dispose();
    buying.dispose();
  }
}

class _VariantDraft {
  final String id;
  final TextEditingController name;
  final TextEditingController price;
  final TextEditingController stock;
  final TextEditingController sku;
  final String barcodeNo;

  _VariantDraft({
    this.id = '',
    String name = '',
    String price = '',
    String stock = '',
    String sku = '',
    this.barcodeNo = '',
  })  : name = TextEditingController(text: name),
        price = TextEditingController(text: price),
        stock = TextEditingController(text: stock),
        sku = TextEditingController(text: sku);

  static _VariantDraft fromVariant(ProductVariant v) => _VariantDraft(
        id: v.id,
        name: v.name,
        price: v.price > 0 ? v.price.toStringAsFixed(2) : '',
        stock: '${v.stock}',
        sku: v.sku,
        barcodeNo: v.barcodeNo,
      );
}

/// One printable line lifted out of an ESC/POS stream, with the styling that
/// was in force when it was emitted.
class _RcptLine {
  final String text;
  final int align; // 0 left, 1 center, 2 right
  final bool bold;
  final bool big;
  const _RcptLine(this.text, this.align, this.bold, this.big);
}
