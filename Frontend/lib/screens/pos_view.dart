import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../state/app_prefs_state.dart';
import '../state/auth_state.dart';
import '../state/cafe_state.dart';
import '../theme.dart';
import '../ui.dart';
import 'products_view.dart';
import 'receipt_dialog.dart';
import 'reservations_view.dart';

/// نافذة عرض وإدارة حجوزات الطاولات من شاشة الكاشير
Future<void> openReservationsDialog(BuildContext context) {
  final c = context.colors;
  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980, maxHeight: 720),
        child: Scaffold(
          backgroundColor: c.surface,
          appBar: AppBar(
            automaticallyImplyLeading: false,
            title: Text(context.tr('الحجوزات', 'Reservations')),
            actions: [
              IconButton(
                tooltip: context.tr('إغلاق', 'Close'),
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.pop(ctx),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: const Padding(
            padding: EdgeInsets.all(16),
            child: ReservationsView(),
          ),
        ),
      ),
    ),
  );
}

/// نافذة إدارة منتجات المنيو (إضافة / تعديل / حذف) للأدمن فقط
Future<void> openMenuManagerDialog(BuildContext context) {
  final c = context.colors;
  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080, maxHeight: 760),
        child: Scaffold(
          backgroundColor: c.surface,
          appBar: AppBar(
            automaticallyImplyLeading: false,
            title: Text(context.tr('إدارة منتجات المنيو (إضافة / تعديل / حذف)', 'Manage Menu Products')),
            actions: [
              IconButton(
                tooltip: context.tr('إغلاق', 'Close'),
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.pop(ctx),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: const Padding(
            padding: EdgeInsets.all(16),
            child: ProductsView(),
          ),
        ),
      ),
    ),
  );
}

class PosView extends StatelessWidget {
  const PosView({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 820;
        if (wide) {
          return const Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 8, child: _ProductsPanel(shrink: false)),
              SizedBox(width: 20),
              Expanded(flex: 4, child: SingleChildScrollView(child: _OrderPanel())),
            ],
          );
        }
        return const SingleChildScrollView(
          child: Column(
            children: [
              _ProductsPanel(shrink: true),
              SizedBox(height: 16),
              _OrderPanel(),
            ],
          ),
        );
      },
    );
  }
}

class _ProductsPanel extends StatefulWidget {
  final bool shrink;
  const _ProductsPanel({required this.shrink});
  @override
  State<_ProductsPanel> createState() => _ProductsPanelState();
}

class _ProductsPanelState extends State<_ProductsPanel> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _clear(CafeState s) {
    _c.clear();
    s.setSearch('');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.watch<CafeState>();
    final isAdmin = context.watch<AuthState>().isAdmin;
    final list = s.filtered;

    Widget grid;
    if (s.productsError && s.products.isEmpty) {
      grid = Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Text(
            context.tr(
              'عذراً، فشل تحميل المنتجات. تأكد من تشغيل السيرفر وتسجيل الدخول.',
              'Failed to load products. Make sure the server is running.',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(color: c.error, fontWeight: FontWeight.bold),
          ),
        ),
      );
    } else if (list.isEmpty) {
      grid = Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Text(
            context.tr('لا توجد مشروبات مطابقة للبحث أو القسم.', 'No items match the search or category.'),
            style: TextStyle(color: c.onSurfaceVariant),
          ),
        ),
      );
    } else {
      grid = GridView.builder(
        shrinkWrap: widget.shrink,
        physics: widget.shrink ? const NeverScrollableScrollPhysics() : null,
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 230,
          mainAxisExtent: 196,
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
        ),
        itemCount: list.length,
        itemBuilder: (_, i) => _ProductCard(list[i]),
      );
    }

    return Column(
      mainAxisSize: widget.shrink ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final e in {'all': context.tr('الكل', 'All'), ...categoryLabels}.entries)
                  _CatButton(
                    label: e.value,
                    active: s.category == e.key,
                    onTap: () => s.setCategory(e.key),
                  ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 240,
                  child: TextField(
                    controller: _c,
                    onChanged: s.setSearch,
                    onSubmitted: (_) {
                      if (list.length == 1) {
                        final err = s.addToCart(list.first);
                        if (err != null) snack(context, err, error: true);
                        _clear(s);
                      }
                    },
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded, size: 18, color: c.onSurfaceVariant),
                      hintText: context.tr('ابحث عن مشروب...', 'Search drinks...'),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide(color: c.outlineVariant)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide(color: c.outlineVariant)),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide(color: c.primary, width: 1.5)),
                      suffixIcon: _c.text.isEmpty
                          ? null
                          : IconButton(icon: const Icon(Icons.close, size: 16), onPressed: () => _clear(s)),
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => openReservationsDialog(context),
                  icon: Icon(Icons.event_available_rounded, size: 16, color: c.success),
                  label: Text(context.tr('الحجوزات', 'Reservations')),
                ),
                if (isAdmin)
                  OutlinedButton.icon(
                    onPressed: () => openMenuManagerDialog(context),
                    icon: Icon(Icons.tune_rounded, size: 16, color: c.primary),
                    label: Text(context.tr('إدارة المنيو', 'Menu')),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        widget.shrink ? grid : Expanded(child: grid),
      ],
    );
  }
}

class _CatButton extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _CatButton({required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final inactiveBg = context.isDarkTheme ? c.surfaceContainer : c.surfaceContainerLowest;
    return Material(
      color: active ? c.primary : inactiveBg,
      shape: StadiumBorder(side: BorderSide(color: active ? c.primary : c.outlineVariant)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w600,
              fontSize: 12,
              color: active ? c.onPrimary : c.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductCard extends StatefulWidget {
  final Product p;
  const _ProductCard(this.p);

  @override
  State<_ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<_ProductCard> {
  bool _hover = false;

  Widget _fallbackImage(AppColors c, bool isDark) => Container(
        height: 112,
        width: double.infinity,
        decoration: BoxDecoration(
          color: isDark ? c.surfaceContainerHigh : c.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(Icons.local_cafe_rounded, color: c.primary, size: 34),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = context.isDarkTheme;
    final p = widget.p;
    final out = p.stock <= 0;
    final cardBg = isDark ? c.surfaceContainer : c.surfaceContainerLowest;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          final err = context.read<CafeState>().addToCart(p);
          if (err != null) snack(context, err, error: true);
        },
        child: Opacity(
          opacity: out ? 0.58 : 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              border: Border.all(color: _hover ? c.primary : c.outlineVariant, width: _hover ? 1.4 : 1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        p.imageUrl.isNotEmpty
                            ? Image.network(
                                p.imageUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => _fallbackImage(c, isDark),
                              )
                            : _fallbackImage(c, isDark),
                        if (out)
                          Container(
                            color: Colors.black.withValues(alpha: 0.65),
                            alignment: Alignment.center,
                            child: Text(
                              context.tr('نفذ من المخزن', 'Out of stock'),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          color: c.onSurface,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${num2(p.price)} ${context.tr('ج.م', 'EGP')}',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        color: c.secondary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  out ? context.tr('نفذ', 'Empty') : '${context.tr('المخزن:', 'Stock:')} ${p.stock}',
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    color: out ? c.error : c.onSurfaceVariant,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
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

class _OrderPanel extends StatefulWidget {
  const _OrderPanel();
  @override
  State<_OrderPanel> createState() => _OrderPanelState();
}

class _OrderPanelState extends State<_OrderPanel> {
  String _table = 'طاولة 1';
  String _pay = 'كاش';
  final _cash = TextEditingController();
  final _discountCtrl = TextEditingController();

  @override
  void dispose() {
    _cash.dispose();
    _discountCtrl.dispose();
    super.dispose();
  }

  Future<void> _openReceipt() async {
    final s = context.read<CafeState>();
    if (s.cart.isEmpty) {
      return snack(context, context.tr('لا توجد منتجات في السلة لعرض الفاتورة!', 'Cart is empty!'), error: true);
    }
    if (s.shift == null) {
      snack(context, context.tr('يجب بدء الشيفت أولاً قبل تسجيل أي فاتورة', 'Start a shift before creating an invoice'), error: true);
      return showShiftDialog(context);
    }
    final unavailableMessage = context.tr('لا توجد طاولات متاحة الآن', 'No tables are available right now');
    final becameBusyMessage = context.tr('الطاولة التي اخترتها مشغولة الآن. اختر طاولة أخرى.', 'That table is now busy. Choose another table.');
    await s.loadTableStatus();
    if (!mounted) return;
    if (_table != CafeState.deliveryTable && !s.tableOptions.contains(_table)) {
      final nextTable = s.tables.entries.where((entry) => entry.value != 'busy').map((entry) => entry.key).firstOrNull;
      if (nextTable == null) {
        return snack(context, unavailableMessage, error: true);
      }
      setState(() => _table = nextTable);
      snack(context, becameBusyMessage, error: true);
      return;
    }
    final selectedTable = _table;
    final saved = await showReceiptDialog(context, table: selectedTable, payment: _pay);
    if (saved == true && mounted) {
      _cash.clear();
      _discountCtrl.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = context.isDarkTheme;
    final s = context.watch<CafeState>();
    final change = (double.tryParse(_cash.text) ?? 0) - s.total;
    final nextOrderNo = ((s.shift?.orderCounter ?? 0) + 1).toString().padLeft(2, '0');
    final subBg = isDark ? c.surfaceContainerHigh : c.surfaceContainerLow;

    Widget totalRow(String a, String b, {bool big = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(
              a,
              style: TextStyle(
                fontFamily: big ? 'Cairo' : 'Tajawal',
                fontWeight: big ? FontWeight.w700 : FontWeight.w500,
                fontSize: big ? 16 : 14,
                color: big ? c.onSurface : c.onSurfaceVariant,
              ),
            ),
            Text(
              b,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: big ? FontWeight.w700 : FontWeight.w600,
                fontSize: big ? 20 : 14,
                color: big ? c.primary : c.onSurface,
              ),
            ),
          ]),
        );

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.outlineVariant))),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(Icons.receipt_outlined, size: 20, color: c.primary),
                    const SizedBox(width: 8),
                    Text(
                      context.tr('الطلب الحالي', 'Current Order'),
                      style: TextStyle(fontFamily: 'Cairo', color: c.onSurface, fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: c.primaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '#$nextOrderNo',
                    style: TextStyle(fontFamily: 'Source Code Pro', fontSize: 13, fontWeight: FontWeight.w600, color: c.onPrimaryContainer),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Table selector
          Text(context.tr('الطاولة / نوع الطلب', 'Table / Order Type'), style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w600, color: c.onSurfaceVariant)),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            value: s.tableOptions.contains(_table) ? _table : (s.tableOptions.isNotEmpty ? s.tableOptions.first : null),
            items: [for (final t in s.tableOptions) DropdownMenuItem(value: t, child: Text(t))],
            onTap: () => s.loadTableStatus(),
            onChanged: (v) {
              if (v != null) setState(() => _table = v);
            },
          ),
          const SizedBox(height: 12),

          // Cart items
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              border: Border.symmetric(horizontal: BorderSide(color: c.outlineVariant)),
            ),
            child: s.cart.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        context.tr('لا توجد منتجات مضافة', 'No items added yet'),
                        style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
                      ),
                    ),
                  )
                : Column(
                    children: [
                      for (final item in s.cart) _CartRow(key: ValueKey(item.id), item: item),
                    ],
                  ),
          ),
          const SizedBox(height: 12),

          // Payment method segmented pill selector
          Text(context.tr('طريقة الدفع', 'Payment Method'), style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w600, color: c.onSurfaceVariant)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: isDark ? c.surfaceContainerLow : c.surfaceContainer,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: c.outlineVariant),
            ),
            child: Row(
              children: [
                for (final method in const [
                  ('كاش', 'Cash'),
                  ('فيزا', 'Card'),
                  ('محفظة إلكترونية', 'Wallet'),
                ])
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => setState(() => _pay = method.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        decoration: BoxDecoration(
                          color: _pay == method.$1 ? c.primary : Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          context.tr(method.$1, method.$2),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _pay == method.$1 ? c.onPrimary : c.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Discount & tax
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: subBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _discountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (v) => s.setDiscount(double.tryParse(v) ?? 0.0),
                        decoration: InputDecoration(
                          labelText: context.tr('الخصم', 'Discount'),
                          hintText: s.discountIsPercent ? '10' : '20',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ToggleButtons(
                      isSelected: [s.discountIsPercent, !s.discountIsPercent],
                      onPressed: (idx) => s.setDiscount(
                        double.tryParse(_discountCtrl.text) ?? 0.0,
                        isPercent: idx == 0,
                      ),
                      borderRadius: BorderRadius.circular(8),
                      selectedColor: c.onPrimary,
                      fillColor: c.primary,
                      color: c.onSurface,
                      borderColor: c.outlineVariant,
                      selectedBorderColor: c.primary,
                      constraints: const BoxConstraints(minHeight: 38, minWidth: 42),
                      children: [
                        const Text('%', style: TextStyle(fontWeight: FontWeight.bold)),
                        Text(context.tr('ج.م', 'EGP'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Switch(
                          value: s.taxEnabled,
                          onChanged: (val) => s.setTax(enabled: val),
                        ),
                        Text(context.tr('الضريبة', 'Tax'), style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w600, fontSize: 13, color: c.onSurface)),
                      ],
                    ),
                    if (s.taxEnabled)
                      DropdownButton<double>(
                        value: const [0.05, 0.10, 0.14].contains(s.taxRate) ? s.taxRate : 0.10,
                        underline: const SizedBox.shrink(),
                        dropdownColor: c.surfaceContainer,
                        items: const [
                          DropdownMenuItem(value: 0.05, child: Text('5%', style: TextStyle(fontWeight: FontWeight.bold))),
                          DropdownMenuItem(value: 0.10, child: Text('10%', style: TextStyle(fontWeight: FontWeight.bold))),
                          DropdownMenuItem(value: 0.14, child: Text('14%', style: TextStyle(fontWeight: FontWeight.bold))),
                        ],
                        onChanged: (v) {
                          if (v != null) s.setTax(rate: v);
                        },
                      )
                    else
                      Text(context.tr('معفاة (0%)', 'Exempt (0%)'), style: TextStyle(color: c.onSurfaceVariant, fontSize: 12, fontWeight: FontWeight.w600)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          totalRow(context.tr('المجموع الفرعي', 'Subtotal'), money(s.subtotal)),
          if (s.discountAmount > 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('${context.tr('الخصم', 'Discount')} (${s.discountIsPercent ? '${num2(s.discountValue)}%' : context.tr('مبلغ', 'Fixed')})', style: TextStyle(color: c.success, fontWeight: FontWeight.w600)),
                Text('- ${money(s.discountAmount)}', style: TextStyle(color: c.success, fontWeight: FontWeight.bold)),
              ]),
            ),
          totalRow('${context.tr('الضريبة', 'Tax')} (${s.taxEnabled ? '${(s.taxRate * 100).round()}%' : '0%'})', money(s.tax)),
          Divider(color: c.outlineVariant, height: 20),
          totalRow(context.tr('الإجمالي النهائي', 'Grand Total'), money(s.total), big: true),
          const SizedBox(height: 10),

          TextField(
            controller: _cash,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: context.tr('المبلغ المدفوع', 'Paid amount')),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(context.tr('الباقي', 'Change'), style: TextStyle(color: c.onSurfaceVariant)),
              Text(
                change >= 0 ? money(change) : context.tr('المبلغ غير كافٍ', 'Insufficient amount'),
                style: TextStyle(fontWeight: FontWeight.bold, color: change >= 0 ? c.success : c.error),
              ),
            ]),
          ),
          SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: _openReceipt,
              icon: const Icon(Icons.print_rounded, size: 18),
              label: Text(context.tr('تأكيد الدفع والطباعة', 'Confirm & Print')),
            ),
          ),
        ],
      ),
    );
  }
}

class _CartRow extends StatelessWidget {
  final OrderItem item;
  const _CartRow({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = context.isDarkTheme;
    final s = context.read<CafeState>();
    void change(int d) {
      final err = s.changeQty(item, d);
      if (err != null) snack(context, err, error: true);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark ? c.surfaceContainerHigh : c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.name, style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w600, fontSize: 14, color: c.onSurface)),
              Text('${num2(item.price)} ${context.tr('ج.م', 'EGP')} × ${item.qty}', style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
            ]),
          ),
          _QtyBtn(Icons.remove_rounded, () => change(-1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text('${item.qty}', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700, color: c.onSurface)),
          ),
          _QtyBtn(Icons.add_rounded, () => change(1)),
        ]),
        const SizedBox(height: 6),
        TextFormField(
          initialValue: item.note,
          onChanged: (v) => item.note = v,
          style: TextStyle(fontSize: 12, color: c.onSurface),
          decoration: InputDecoration(
            isDense: true,
            hintText: context.tr('ملاحظة (مثال: سادة / مظبوط)', 'Note (e.g. extra hot)'),
            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          ),
        ),
      ]),
    );
  }
}

class _QtyBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _QtyBtn(this.icon, this.onTap);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: c.surfaceContainer,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: c.outlineVariant),
        ),
        child: Icon(icon, size: 16, color: c.primary),
      ),
    );
  }
}
