import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models.dart';
import '../services/api.dart';
import '../state/app_prefs_state.dart';
import '../state/auth_state.dart';
import '../state/cafe_state.dart';
import '../theme.dart';
import '../ui.dart';

/// شاشة قائمة المنتجات والأسعار (المنيو) - لتعديل اسم المنتج وسعره وتصنيفه
class ProductsView extends StatefulWidget {
  const ProductsView({super.key});

  @override
  State<ProductsView> createState() => _ProductsViewState();
}

class _ProductsViewState extends State<ProductsView> {
  final _nameCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _costCtrl = TextEditingController();
  final _imgCtrl = TextEditingController();
  String _selectedCat = 'hot_drinks';
  String _activeFilter = 'all';
  bool _uploadingAddImg = false;

  Future<void> _pickAndUploadImage({
    required TextEditingController targetCtrl,
    required ValueChanged<bool> setUploading,
    void Function(String msg, bool isError)? onStatus,
    VoidCallback? onUpdated,
  }) async {
    void report(String msg, {bool error = false}) {
      if (onStatus != null) {
        onStatus(msg, error);
      } else if (mounted) {
        snack(context, msg, error: error);
      }
    }

    final res = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    if (res == null || res.files.isEmpty) return;

    final file = res.files.first;
    final bytes = file.bytes;
    if (bytes == null) {
      report('تعذر قراءة ملف الصورة المختار', error: true);
      return;
    }

    if (bytes.length > 20 * 1024 * 1024) {
      final mb = (bytes.length / (1024 * 1024)).toStringAsFixed(2);
      report('حجم الصورة ($mb ميجا) كبير جداً (الحد الأقصى 20 ميجابايت)!', error: true);
      return;
    }

    setUploading(true);
    try {
      final url = await Api.instance.uploadImage(bytes, file.name);
      targetCtrl.text = url;
      if (mounted) setState(() {});
      onUpdated?.call();
      report('تم رفع الصورة بنجاح!');
    } on ApiException catch (e) {
      report(e.message, error: true);
    } catch (_) {
      report('حدث خطأ أثناء رفع الصورة', error: true);
    } finally {
      setUploading(false);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _priceCtrl.dispose();
    _costCtrl.dispose();
    _imgCtrl.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final name = _nameCtrl.text.trim();
    final price = _priceCtrl.text.trim();
    final cost = _costCtrl.text.trim();
    final img = _imgCtrl.text.trim();

    if (name.isEmpty || price.isEmpty) {
      return snack(context, 'يرجى إدخال اسم المنتج وسعر البيع', error: true);
    }

    final p = double.tryParse(price);
    if (p == null || p < 0) {
      return snack(context, 'يرجى إدخال سعر بيع صحيح للمنتج', error: true);
    }

    final c = double.tryParse(cost) ?? 0.0;

    final ok = await guarded(
      context,
      () => context.read<CafeState>().addProduct(name, price, _selectedCat, '100', costPrice: c.toString(), imageUrl: img),
      success: 'تمت إضافة المنتج للمنيو بنجاح!',
    );

    if (ok) {
      _nameCtrl.clear();
      _priceCtrl.clear();
      _costCtrl.clear();
      _imgCtrl.clear();
    }
  }

  Future<void> _editProduct(Product p) async {
    final colors = context.colors;
    final nameCtrl = TextEditingController(text: p.name);
    final priceCtrl = TextEditingController(text: num2(p.price));
    final costCtrl = TextEditingController(text: num2(p.costPrice));
    final imgCtrl = TextEditingController(text: p.imageUrl);
    String cat = p.category;
    bool uploadingEditImg = false;
    String? uploadStatusMsg;
    bool uploadStatusError = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) {
          final curPrice = double.tryParse(priceCtrl.text.trim()) ?? 0.0;
          final curCost = double.tryParse(costCtrl.text.trim()) ?? 0.0;
          final curProfit = curPrice - curCost;
          final curMargin = curPrice > 0 ? (curProfit / curPrice * 100) : 0.0;

          return AlertDialog(
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: colors.surfaceContainerHigh, borderRadius: BorderRadius.circular(10)),
                  child: Icon(Icons.edit_note_rounded, color: colors.primary, size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('تعديل المنتج والأسعار', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: colors.onSurface)),
                      Text('كود المنتج: #${p.id}', style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('اسم المنتج بالمنيو', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: colors.onSurface)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        hintText: 'أدخل اسم المنتج...',
                        prefixIcon: Icon(Icons.restaurant_menu_rounded, color: colors.primary),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('سعر البيع (للزبون)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: colors.onSurface)),
                              const SizedBox(height: 6),
                              TextField(
                                controller: priceCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                onChanged: (_) => setDState(() {}),
                                decoration: InputDecoration(
                                  hintText: 'سعر البيع...',
                                  prefixIcon: Icon(Icons.attach_money_rounded, color: colors.primary),
                                  suffixText: 'ج.م',
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('سعر المخزن (التكلفة)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: colors.warning)),
                              const SizedBox(height: 6),
                              TextField(
                                controller: costCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                onChanged: (_) => setDState(() {}),
                                decoration: InputDecoration(
                                  hintText: 'سعر التكلفة...',
                                  prefixIcon: Icon(Icons.inventory_2_outlined, color: colors.warning),
                                  suffixText: 'ج.م',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: curProfit >= 0 ? colors.successContainer : (context.isDarkTheme ? const Color(0xFF421015) : const Color(0xFFFEE2E2)),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(curProfit >= 0 ? Icons.trending_up : Icons.trending_down, color: curProfit >= 0 ? colors.success : colors.error, size: 18),
                              const SizedBox(width: 6),
                              Text('هامش الربح المتوقع:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: curProfit >= 0 ? colors.onSuccessContainer : colors.error)),
                            ],
                          ),
                          Text(
                            '${curProfit >= 0 ? '+' : ''}${curProfit.toStringAsFixed(2)} ج.م (${curMargin.toStringAsFixed(0)}%)',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: curProfit >= 0 ? colors.onSuccessContainer : colors.error),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text('قسم المنيو / التصنيف', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: colors.onSurface)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      value: categoryLabels.containsKey(cat) ? cat : categoryLabels.keys.first,
                      items: categoryLabels.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                      onChanged: (v) => setDState(() => cat = v ?? cat),
                      decoration: InputDecoration(prefixIcon: Icon(Icons.category_rounded, color: colors.primary)),
                    ),
                    const SizedBox(height: 14),
                    Text('صورة المنتج', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: colors.onSurface)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (imgCtrl.text.trim().isNotEmpty) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(imgCtrl.text.trim(), width: 46, height: 46, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: TextField(
                            controller: imgCtrl,
                            onChanged: (_) => setDState(() {}),
                            decoration: InputDecoration(
                              hintText: 'https://...',
                              prefixIcon: Icon(Icons.image_outlined, color: colors.primary),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: uploadingEditImg
                              ? null
                              : () => _pickAndUploadImage(
                                    targetCtrl: imgCtrl,
                                    setUploading: (v) {
                                      if (ctx.mounted) setDState(() => uploadingEditImg = v);
                                    },
                                    onStatus: (msg, isErr) {
                                      if (ctx.mounted) {
                                        setDState(() {
                                          uploadStatusMsg = msg;
                                          uploadStatusError = isErr;
                                        });
                                      }
                                    },
                                    onUpdated: () {
                                      if (ctx.mounted) setDState(() {});
                                    },
                                  ),
                          icon: uploadingEditImg
                              ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: colors.onPrimary))
                              : const Icon(Icons.cloud_upload_outlined, size: 18),
                          label: Text(uploadingEditImg ? 'جاري الرفع...' : 'رفع صورة'),
                        ),
                      ],
                    ),
                    if (uploadStatusMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(uploadStatusMsg!, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: uploadStatusError ? colors.error : colors.success)),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
              ElevatedButton(onPressed: uploadingEditImg ? null : () => Navigator.pop(ctx, true), child: const Text('حفظ التعديلات')),
            ],
          );
        },
      ),
    );

    if (confirmed == true && mounted) {
      final newName = nameCtrl.text.trim();
      final newPrice = double.tryParse(priceCtrl.text.trim());
      final newCost = double.tryParse(costCtrl.text.trim()) ?? 0.0;
      final newImg = imgCtrl.text.trim();

      if (newName.isEmpty) return snack(context, 'اسم المنتج لا يمكن أن يكون فارغاً', error: true);
      if (newPrice == null || newPrice < 0) return snack(context, 'سعر البيع غير صحيح', error: true);

      final state = context.read<CafeState>();
      await guarded(
        context,
        () => state.updateProduct(p.id, name: newName, price: newPrice, costPrice: newCost, category: cat, imageUrl: newImg),
        success: 'تم تعديل بيانات وصورة المنتج بنجاح!',
      );
    }

    nameCtrl.dispose();
    priceCtrl.dispose();
    costCtrl.dispose();
    imgCtrl.dispose();
  }

  Future<void> _delete(Product p) async {
    if (!await confirmDialog(context, 'هل تريد حذف الصنف "${p.name}" نهائياً من المنيو؟') || !mounted) return;
    await guarded(context, () => context.read<CafeState>().deleteProduct(p.id), success: 'تم حذف المنتج');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.watch<CafeState>();
    final admin = context.watch<AuthState>().isAdmin;

    final list = s.products.where((p) {
      if (_activeFilter != 'all' && p.category != _activeFilter) return false;
      return p.matches(s.warehouseQuery);
    }).toList();

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Panel(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.restaurant_menu_rounded, color: c.primary, size: 22),
                        const SizedBox(width: 8),
                        Text(
                          context.tr('شاشة المنتجات (المنيو وتعديل الأسعار)', 'Menu Products & Pricing'),
                          style: TextStyle(fontFamily: 'Cairo', color: c.onSurface, fontSize: 18, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    IconButton(
                      tooltip: context.tr('تحديث المنيو', 'Refresh'),
                      icon: Icon(Icons.refresh_rounded, color: c.primary),
                      onPressed: () => context.read<CafeState>().loadProducts(),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  context.tr(
                    'التحكم الكامل في أسماء وأسعار منتجات الكافيه. أي تعديل يتم حفظه وتطبيقه فوراً على شاشة الكاشير.',
                    'Manage drink names, pricing, and images. Changes sync immediately to POS.',
                  ),
                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 12.5),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    _kpiChip(c, context.tr('إجمالي المشروبات', 'Total Drinks'), '${s.products.length}', Icons.local_cafe_outlined, c.primary),
                    _kpiChip(c, context.tr('أقسام المشروبات', 'Categories'), '${categoryLabels.length}', Icons.category_outlined, c.info),
                    _kpiChip(c, context.tr('المعروض حالياً', 'Visible'), '${list.length}', Icons.filter_alt_outlined, c.success),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (admin) ...[
            Panel(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('إضافة مشروب جديد للمنيو', 'Add New Menu Item'),
                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700, fontSize: 15, color: c.onSurface),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 210,
                        child: TextField(
                          controller: _nameCtrl,
                          decoration: const InputDecoration(
                            hintText: 'اسم المشروب (مثال: لاتيه كراميل)',
                            isDense: true,
                            prefixIcon: Icon(Icons.local_cafe_outlined, size: 18),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 130,
                        child: TextField(
                          controller: _priceCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(hintText: 'سعر البيع', isDense: true, suffixText: 'ج.م'),
                        ),
                      ),
                      SizedBox(
                        width: 130,
                        child: TextField(
                          controller: _costCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(hintText: 'سعر المخزن', isDense: true, suffixText: 'ج.م'),
                        ),
                      ),
                      SizedBox(
                        width: 180,
                        child: DropdownButtonFormField<String>(
                          value: _selectedCat,
                          isExpanded: true,
                          decoration: const InputDecoration(isDense: true),
                          items: categoryLabels.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                          onChanged: (v) => setState(() => _selectedCat = v ?? _selectedCat),
                        ),
                      ),
                      SizedBox(
                        width: 190,
                        child: TextField(
                          controller: _imgCtrl,
                          decoration: const InputDecoration(
                            hintText: 'رابط الصورة (URL)',
                            isDense: true,
                            prefixIcon: Icon(Icons.image_outlined, size: 18),
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _uploadingAddImg
                            ? null
                            : () => _pickAndUploadImage(
                                  targetCtrl: _imgCtrl,
                                  setUploading: (v) {
                                    if (mounted) setState(() => _uploadingAddImg = v);
                                  },
                                ),
                        icon: _uploadingAddImg
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.cloud_upload_outlined, size: 18),
                        label: Text(_uploadingAddImg ? 'جاري الرفع...' : 'رفع صورة'),
                      ),
                      if (_imgCtrl.text.trim().isNotEmpty)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(_imgCtrl.text.trim(), width: 42, height: 42, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                        ),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.add_shopping_cart_rounded, size: 17),
                        onPressed: _add,
                        label: Text(context.tr('إضافة للمنيو', 'Add Item')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  onChanged: s.setWarehouseSearch,
                  decoration: InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded, color: c.primary),
                    hintText: context.tr('ابحث في المشروبات بالاسم أو القسم...', 'Search drinks by name or category...'),
                  ),
                ),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _catFilterChip('${context.tr('الكل', 'All')} (${s.products.length})', 'all'),
                      for (final e in categoryLabels.entries) ...[
                        const SizedBox(width: 8),
                        _catFilterChip('${e.value} (${s.products.where((p) => p.category == e.key).length})', e.key),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(30),
                    child: Center(
                      child: Text(
                        context.tr('لا توجد مشروبات مطابقة في هذا القسم', 'No matching products'),
                        style: TextStyle(color: c.onSurfaceVariant, fontWeight: FontWeight.bold),
                      ),
                    ),
                  )
                else
                  for (final p in list)
                    _ProductCard(
                      product: p,
                      admin: admin,
                      onEdit: () => _editProduct(p),
                      onDelete: () => _delete(p),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _catFilterChip(String label, String catKey) {
    final c = context.colors;
    final active = _activeFilter == catKey;
    return InkWell(
      onTap: () => setState(() => _activeFilter = catKey),
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: active ? c.primary : (context.isDarkTheme ? c.surfaceContainerHigh : c.surfaceContainerLow),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: active ? c.primary : c.outlineVariant),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            color: active ? c.onPrimary : c.onSurface,
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  Widget _kpiChip(AppColors c, String title, String val, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(val, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 14)),
              Text(title, style: TextStyle(color: c.onSurfaceVariant, fontSize: 11, fontWeight: FontWeight.w600)),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final Product product;
  final bool admin;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ProductCard({
    required this.product,
    required this.admin,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = context.isDarkTheme;
    final p = product;
    final rowBg = isDark ? c.surfaceContainerHigh : c.surfaceContainerLow;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: rowBg,
        border: Border.all(color: c.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(color: c.surfaceContainer, border: Border.all(color: c.outlineVariant)),
                  child: p.imageUrl.isNotEmpty
                      ? Image.network(p.imageUrl, width: 48, height: 48, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Icon(Icons.local_cafe_rounded, color: c.primary, size: 22))
                      : Icon(Icons.local_cafe_rounded, color: c.primary, size: 22),
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(p.name, style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700, fontSize: 15, color: c.onSurface)),
                      const SizedBox(width: 8),
                      Text('#${p.id}', style: TextStyle(fontFamily: 'Source Code Pro', color: c.onSurfaceVariant, fontSize: 11, fontWeight: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(catLabel(p.category), style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _priceTag('سعر البيع', '${num2(p.price)} ج.م', c.primary, c.surfaceContainer),
              _priceTag('سعر المخزن', '${num2(p.costPrice)} ج.م', c.warning, c.surfaceContainer),
              _priceTag('صافي الربح', '${p.profit >= 0 ? '+' : ''}${num2(p.profit)} ج.م', p.profit >= 0 ? c.success : c.error, c.surfaceContainer),
              if (admin) ...[
                OutlinedButton.icon(
                  icon: const Icon(Icons.edit_rounded, size: 15),
                  label: const Text('تعديل الأسعار'),
                  onPressed: onEdit,
                ),
                IconButton(
                  tooltip: 'حذف المنتج',
                  icon: Icon(Icons.delete_outline_rounded, color: c.error, size: 20),
                  onPressed: onDelete,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _priceTag(String title, String value, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Column(
        children: [
          Text(title, style: TextStyle(fontSize: 10, color: fg, fontWeight: FontWeight.w600)),
          Text(value, style: TextStyle(fontFamily: 'Source Code Pro', fontSize: 12, color: fg, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
